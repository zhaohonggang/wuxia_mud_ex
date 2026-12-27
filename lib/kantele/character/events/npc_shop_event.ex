defmodule Kantele.Character.NpcShopEvent do
  @moduledoc """
  NPC 侧商店应答（A10/N2）

  收到房间转发的 `shop/list` / `shop/buy` 后，商人核对自家 goods
  并把结果作为事件回给玩家进程，由玩家侧 ShopEvent 渲染与扣钱。

  未指名的 `buy` 会被房间广播给房间内所有 NPC，故报价里带回房间生成的
  `request_id`：玩家侧靠它保证「一次 buy 只成交一次」（同房间两个卖同样
  货的商人不会各扣一次钱）。无 goods 的 NPC 对 `list`/`buy` 都保持沉默。
  """

  use Kalevala.Character.Event

  alias Kantele.Character.Combat
  alias Kantele.Npc.Dealer
  alias Kantele.World.Items
  alias Kantele.World.SingletonItems

  def list(conn, %{data: %{reply_to: reply_to}}) do
    goods = conn.character.meta.goods || []

    case goods do
      [] ->
        conn

      goods ->
        catalog =
          goods
          |> Enum.map(fn item_id -> {item_id, item_info(item_id)} end)
          |> Enum.reject(fn {_id, info} -> is_nil(info) end)
          |> Enum.into(%{}, fn {_id, info} -> {info.id, info} end)

        # 货单走纯层 dealer.c do_list：聚合 {short, unit, price, count}（目录大量供应）
        rows = Dealer.build_list([], catalog)

        reply(reply_to, "shop/list-result", %{
          vendor: conn.character.name,
          items: rows
        })

        conn
    end
  end

  def buy(conn, %{data: %{reply_to: reply_to, item_name: item_name} = data}) do
    goods = conn.character.meta.goods || []
    item_name = item_name || ""

    matched =
      Enum.find(goods, fn item_id ->
        info = item_info(item_id)
        info != nil && Kantele.World.Item.matches?(%{name: info.name}, item_name)
      end)

    case matched && item_info(matched) do
      nil ->
        # 无货 NPC 必须保持沉默：房间把 `buy` 广播给房间内**所有**非玩家角色
        # （房间侧看不到谁有货，见 Room.ShopRequestEvent），若不设这道门，
        # 路过的每个 NPC 都会回一句「这里不卖X」，玩家买一样东西会被刷屏。
        # 与 list/2 的 `[] -> conn` 对称（那边本来就不回）。
        if goods == [] do
          conn
        else
          reply(reply_to, "shop/buy-result", %{
            vendor: conn.character.name,
            unavailable: true,
            item_name: item_name,
            buyer_id: Map.get(data, :buyer_id),
            buyer_name: Map.get(data, :buyer_name),
            request_id: Map.get(data, :request_id)
          })

          conn
        end

      info ->
        item_map = %{
          name: info.name,
          id: info.id,
          unit: info.unit,
          value: info.value,
          file: info.id,
          amount: 1
        }

        # 计价走纯层 dealer.c do_buy（成本价因子 10 / 目录覆盖 / 店东折扣），
        # 单价随 event 串联（玩家侧再按 quantity 乘总价）
        case Dealer.do_buy(item_map, 1, %{}) do
          {:ok, unit_price} ->
            reply(reply_to, "shop/buy-result", %{
              vendor: conn.character.name,
              unavailable: false,
              item_id: info.id,
              item_name: info.name,
              price: unit_price,
              quantity: Map.get(data, :quantity, 1),
              buyer_id: Map.get(data, :buyer_id),
              buyer_name: Map.get(data, :buyer_name),
              request_id: Map.get(data, :request_id)
            })

            conn

          {:reject, _msg} ->
            reply(reply_to, "shop/buy-result", %{
              vendor: conn.character.name,
              unavailable: true,
              item_name: info.name,
              buyer_id: Map.get(data, :buyer_id),
              buyer_name: Map.get(data, :buyer_name),
              request_id: Map.get(data, :request_id)
            })

            conn
        end
    end
  end

  defp item_info(item_id) do
    item = Kantele.World.Item.fetch(item_id)
    meta = item.meta || %{}

    %{
      id: item_id,
      name: item.name,
      unit: Map.get(meta, :unit) || "个",
      value: Map.get(meta, :value) || 0
    }
  rescue
    _ -> nil
  end

  # #967 LPC `reset()`：把配置的初始库存合并回 `inquiry_state`，并重新排下一次。
  # 仅 `reset_interval` + `reset_inquiry_state` 同时存在的 NPC 生效；合并而非覆盖，
  # 保留 `rent_helpers` 等其它运行时键。
  def reset(conn, _event) do
    case conn.character.meta do
      %{reset_interval: interval, reset_inquiry_state: state} = meta
      when is_integer(interval) and interval > 0 and is_map(state) and map_size(state) > 0 ->
        current = Map.get(meta, :inquiry_state) || %{}

        # #999 LPC `set("bingpo-zhen", 4 + random(2))` 每次 reset() 都重掷；
        # 普通整数库存走上面的 Map.merge，带骰子规格的键在此重算。
        rolls = Map.get(meta, :reset_inquiry_rolls) || %{}

        rerolled =
          Map.new(rolls, fn {key, {base, sides}} ->
            {key, base + :rand.uniform(sides) - 1}
          end)

        meta = %{meta | inquiry_state: current |> Map.merge(state) |> Map.merge(rerolled)}
        conn = put_character(conn, %{conn.character | meta: meta})

        Process.send_after(
          self(),
          %Kalevala.Event{from_pid: self(), topic: "npc/reset", data: %{}},
          interval * 1000
        )

        conn

      _ ->
        conn
    end
  end

  defp reply(reply_to, topic, data) do
    send(
      reply_to,
      %Kalevala.Event{from_pid: self(), topic: topic, data: data}
    )
  end
end

defmodule Kantele.Character.NpcFamilyEvent do
  @moduledoc """
  NPC 侧拜师/叛师应答（A11/N5 门派 v0）

  带 teach 配置（即有门派）的 NPC 应允拜师，把门派名与师父信息
  回给玩家进程存档；无 teach 配置者婉拒。
  叛师请求使用 Master.attempt_detach 判定是否为嫡传弟子。
  """

  use Kalevala.Character.Event

  def apprentice(conn, %{data: %{reply_to: reply_to, student_name: student_name} = data}) do
    apprentice = conn.character.meta.apprentice || %{}
    teach = conn.character.meta.teach

    # 侠客岛 shi.c 的 attempt_apprentice 只有 command("ah") + command("say ...")，
    # 完全没有胜负/门派分支：显式 deny_all=true 时直接回绝，不进入 teach 应允路径。
    if Map.get(apprentice, :deny_all) == true do
      # #40 梅庄施令威 `attempt_apprentice` 用 message_vision("$N摇了摇头，对$n道：...",
      # this_object(), ob) 向全房播报（含 $n 玩家名），而非纯 notify_fail。配置
      # deny_vision 时按 vision 广播给房间所有人，不再重复发 family/result 文本。
      case Map.get(apprentice, :deny_vision) do
        vision when is_binary(vision) and vision != "" ->
          broadcast_deny_vision(conn, vision, student_name)

        _ ->
          reason = deny_reason(conn, apprentice, data)

          send(reply_to, %Kalevala.Event{
            from_pid: self(),
            topic: "family/result",
            data: %{ok: false, reason: reason}
          })
      end

      conn
    else
      apprentice_reply(conn, reply_to, student_name, teach, apprentice)
    end
  end

  # LPC message_vision(..., this_object(), ob)：{npc}→NPC 名、{name}→拜师者名，
  # 经 Room.tell_room 向房间内所有角色播报同一条文本（$N/$n 均已定量）。
  @doc false
  def deny_vision_text(conn, vision, student_name) do
    text =
      vision
      |> String.replace("{npc}", conn.character.name || "对方")
      |> String.replace("{name}", student_name || conn.character.name || "你")
      |> String.replace("{nl}", "\n")
      # Elias 把 UCL 里的 `\n` 存为字面反斜杠+n，消费端展开为真实换行。
      |> String.replace("\\n", "\n")
      |> String.trim_trailing("\n")

    text <> "\n"
  end

  defp broadcast_deny_vision(conn, vision, student_name) do
    text = deny_vision_text(conn, vision, student_name)

    case conn.character.room_id do
      room_id when is_binary(room_id) ->
        Kantele.World.Room.tell_room(%Kantele.World.Room{id: room_id}, text)

      _ ->
        :ok
    end
  end

  # #1044 条件分文案拒绝：LPC 同一 attempt_apprentice 内按门派/born 分支说不同话。
  # 未配置分支表时完全回退静态 deny_msg（老配置零影响）。
  defp deny_reason(conn, apprentice, data) do
    default = Map.get(apprentice, :deny_msg) || "#{conn.character.name}摇了摇头：我不收徒。"
    by_family = Map.get(apprentice, :deny_msg_by_family) || %{}
    by_born = Map.get(apprentice, :deny_msg_by_born) || %{}

    cond do
      is_map(by_family) and map_size(by_family) > 0 ->
        Map.get(by_family, student_family_name(data)) || default

      is_map(by_born) and map_size(by_born) > 0 ->
        born = Map.get(data, :student_born_family)

        if is_binary(born) and byte_size(born) > 0 do
          Map.get(by_born, born) || Map.get(by_born, "*") || default
        else
          Map.get(by_born, "(none)") || Map.get(by_born, "none") || default
        end

      true ->
        default
    end
  end

  defp student_family_name(data) do
    case Map.get(data, :student_family) do
      family when is_map(family) ->
        # Kalevala Family.name/1 读 :name，部分 load 出来的 map 用 :family_name。
        name =
          Map.get(family, :name) || Map.get(family, "name") ||
            Map.get(family, :family_name) || Map.get(family, "family_name")

        (is_binary(name) && name) || nil

      family when is_binary(family) ->
        family

      _ ->
        nil
    end
  end

  defp apprentice_reply(conn, reply_to, student_name, teach, apprentice) do
    case teach && Map.get(teach, :family) do
      nil ->
        send(reply_to, %Kalevala.Event{
          from_pid: self(),
          topic: "family/result",
          data: %{ok: false, reason: "#{conn.character.name}摆了摆手：老朽并无门派，不敢误人子弟。"}
        })

        conn

      family ->
        send(reply_to, %Kalevala.Event{
          from_pid: self(),
          topic: "family/result",
          data: %{
            ok: true,
            family: family,
            master_id: conn.character.id,
            # 玩家侧 FamilyEvent 需要 NPC pid 才能复刻 LPC `kill_ob`（宝象/胜谛
            # shen > 0 时主动开战）；其余收徒路径忽略该字段。
            master_pid: self(),
            master_name: conn.character.name,
            student_name: student_name,
            teach: teach,
            apprentice: apprentice
          }
        })

        conn
    end
  end

  def detach(conn, %{data: %{reply_to: reply_to, student_name: student_name}}) do
    # NonPlayerMeta 无 `:family` 字段（character.ex:285-305），门派身份只在
    # `meta.teach.family`（loader.parse_teach 字符串）；是否嫡传/是否惩罚由玩家侧
    # 据本回执（NPC 门派身份）用 Master.attempt_detach 判定（玩家侧校验）。
    case teach_family(conn.character) do
      nil ->
        send(reply_to, %Kalevala.Event{
          from_pid: self(),
          topic: "family/detach-result",
          data: %{ok: false, reason: "#{conn.character.name}摆了摆手：老朽并无门派，何来叛师之说？"}
        })

        conn

      family ->
        send(reply_to, %Kalevala.Event{
          from_pid: self(),
          topic: "family/detach-result",
          data: %{
            ok: true,
            family: family,
            master_id: conn.character.id,
            master_name: conn.character.name,
            student_name: student_name
          }
        })

        conn
    end
  end

  # cancel 通知（LPC detach.c:23 tell_object 师父「<me>改变主意不想
  # 脱离师门了。\n」）：玩家 cancel 后投给师父进程，NPC 侧无副作用，
  # 仅接受事件（可见性由其进程的命令通道渲染；无渲染通道则静默丢弃）。
  def detach_cancel_notice(conn, _event), do: conn

  defp teach_family(character) do
    case Map.get(Map.get(character.meta, :teach) || %{}, :family) do
      family when is_binary(family) and family != "" -> family
      _ -> nil
    end
  end
end

defmodule Kantele.Character.NpcAskEvent do
  @moduledoc """
  NPC 侧问答应答（A10/N4，对应 LPC inquiry）+ 任务交付判定（A11/N6 v0）
  + 任务发布/取消（A11/N6 v1）

  关键词包含匹配 inquiries 表后以 tell 回话；
  若配置了 turn_in 且玩家背包有所需物品，则触发任务完成流程。
  若配置了 quest 且玩家请求任务/取消，则按 Quest.ask_quest/cancel_quest 处理。
  """

  use Kalevala.Character.Event

  alias Kantele.World.Items
  alias Kantele.Quest
  alias Kantele.Quest.Static
  alias Kantele.Npc.Quester
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.NpcActions.NpcAttack
  alias Kantele.Character.Combat

  def call(conn, %{data: %{reply_to: reply_to, asker_id: asker_id} = data}) do
    keyword = Map.get(data, :keyword) || ""

    cond do
      answer = find_answer(conn.character.meta.inquiries || %{}, keyword) ->
        # 一问多态：inquire 值可为文本（直接回话）、脚本化 map（Q6 数据驱动
        # 事件）或 atom（交给各 NPC 专属应答）
        handle_answer(
          conn,
          Map.merge(data, %{reply_to: reply_to, asker_id: asker_id}),
          answer
        )

      keyword in ["quest", "任务"] and
          (Static.assigned_by_id?(conn.character.id) or Static.rewarded_by_id?(conn.character.id)) ->
        # LPC cmds/std/ask.c:117-121 的 QUEST_D 回落；completeQuest/doReward
        # 与 askQuest/doAssign 都在玩家进程内结算，NPC 只转交事件。
        send(
          reply_to,
          %Kalevala.Event{
            from_pid: self(),
            topic: "quest/static-ask",
            data: %{npc_id: conn.character.id, npc_name: conn.character.name}
          }
        )

        conn

      turn_in = conn.character.meta.turn_in ->
        # 任务交付引导（A11/N6 v0 + q1-T2）：
        # - 配了交付物（letter 回执/送货）→ quest/turnin-request（玩家侧校验物品并结算）
        # - 未配交付物（师门击杀类，无首级物品）→ quest/report（玩家侧按击杀进度结算）
        send(
          reply_to,
          %Kalevala.Event{
            from_pid: self(),
            topic: turn_topic(turn_in),
            data: %{
              vendor_name: conn.character.name,
              quest: Map.get(turn_in, :quest),
              item_id: Map.get(turn_in, :item),
              prompt: Map.get(turn_in, :prompt),
              rumor: Map.get(turn_in, :rumor),
              rewards: Map.get(turn_in, :rewards)
            }
          }
        )

        conn

      conn.character.meta.quest ->
        # 任务发布/取消（A11/N6 v1）：委托 Quester
        keyword_lower = String.downcase(keyword)

        if String.contains?(keyword_lower, "取消") or String.contains?(keyword_lower, "cancel") do
          handle_cancel_quest(conn, reply_to, asker_id)
        else
          handle_ask_quest(conn, reply_to, asker_id)
        end

      quest = Kantele.World.QuestDaemon.quest_for(conn.character.id) ->
        # 开放任务委员（Q1-T3）：无静态任务配置但挂有 daemon 开放任务的 NPC
        handle_daemon_quest(conn, reply_to, quest)

      true ->
        conn
    end
  end

  # 问询值多态分发：map（脚本）/ atom（NPC 专属）/ 文本（直接回话）
  defp handle_answer(conn, %{asker_id: asker_id} = data, answer) do
    case answer do
      %{"kind" => "hostile"} = script -> handle_hostile_answer(conn, data, script)
      script when is_map(script) -> handle_map_answer(conn, data, script)
      a when is_atom(a) -> handle_special_answer(conn, data, a)
      text when is_binary(text) -> handle_text_answer(conn, asker_id, text)
      _ -> conn
    end
  end

  # 未实现的闭包占位静默不回应，避免向玩家泄露源码形态；
  # 普通文本仍正常回显。
  defp handle_text_answer(conn, asker_id, text) do
    if closure_literal?(text) do
      conn
    else
      publish_tell(conn, asker_id, text)
    end
  end

  # hostile: NPC 愤怒，广播 vision 消息并触发战斗（对应 LPC kill_ob）
  defp handle_hostile_answer(conn, data, script) do
    room_id = conn.character.room_id
    asker_id = Map.get(data, :asker_id)
    asker_name = Map.get(data, :asker_name) || "你"

    message =
      script
      |> Map.get("message", "")
      |> String.replace("{name}", asker_name)

    conn = Helpers.broadcast_vision(conn, room_id, message)

    player = Enum.find(Room.npc_characters_by_id(room_id), &(Map.get(&1, :id) == asker_id))
    npc_ref = %{id: conn.character.id, pid: self(), name: conn.character.name, room_id: room_id}

    if player do
      NpcAttack.kill_ob(npc_ref, player)
    end

    conn
  end

  # 兼容 `(: fname :)` 与 `(: fname() :) / (: fname() : )` 两种 LPC 闭包语法，
  # 统一按“未实现占位，静默不回应”处理，避免向玩家泄露源码形态。
  defp closure_literal?(text) do
    Regex.match?(~r/^\(\s*:\s*[A-Za-z_][A-Za-z0-9_]*(?:\s*\(\s*\))?\s*:\s*\)$/, String.trim(text))
  end

  # 脚本 map：`kind` 走库存型问询，其余走 Q6 数据驱动效果
  defp handle_map_answer(conn, data, script) do
    case Map.get(script, "kind") do
      kind when is_binary(kind) -> handle_inquiry_script(conn, data, script, kind)
      _ -> handle_scripted_answer(conn, data, script)
    end
  end

  # 开放任务分发（Q1-T3）：
  # - deliver/supply：直接走 turnin-request（玩家有货即交付结算，无货则提示引导）
  # - search/explore：登记 todo（ask-result ok），方便玩家追踪
  defp handle_daemon_quest(conn, reply_to, quest)
       when quest.type in ~w(deliver supply) do
    send(
      reply_to,
      %Kalevala.Event{
        from_pid: self(),
        topic: "quest/turnin-request",
        data: %{
          vendor_name: conn.character.name,
          quest: quest.id,
          item_id: quest.item_id,
          prompt: quest.prompt,
          rumor: nil,
          rewards: quest.rewards
        }
      }
    )

    conn
  end

  defp handle_daemon_quest(conn, reply_to, quest)
       when quest.type in ~w(search explore) do
    send(
      reply_to,
      %Kalevala.Event{
        from_pid: self(),
        topic: "quest/ask-result",
        data: %{
          ok: true,
          npc_name: conn.character.name,
          quest: %{
            file: quest.id,
            type: quest.type,
            level: quest.level,
            limit: quest.limit,
            master_name: conn.character.name,
            master_id: conn.character.id
          }
        }
      }
    )

    conn
  end

  defp handle_daemon_quest(conn, _reply_to, _quest), do: conn

  defp handle_ask_quest(conn, reply_to, asker_id) do
    case Quester.ask_quest(conn.character, asker_id) do
      {:ok, quest_spec} ->
        send(reply_to, %Kalevala.Event{
          from_pid: self(),
          topic: "quest/ask-result",
          data: %{ok: true, quest: quest_spec, npc_name: conn.character.name}
        })

      {:error, reason} ->
        send(reply_to, %Kalevala.Event{
          from_pid: self(),
          topic: "quest/ask-result",
          data: %{ok: false, reason: reason, npc_name: conn.character.name}
        })
    end

    conn
  end

  defp handle_cancel_quest(conn, reply_to, asker_id) do
    case Quester.cancel_quest(conn.character, asker_id) do
      {:ok, quest_file} ->
        send(reply_to, %Kalevala.Event{
          from_pid: self(),
          topic: "quest/cancel-result",
          data: %{ok: true, quest: quest_file, npc_name: conn.character.name}
        })

      {:error, reason} ->
        send(reply_to, %Kalevala.Event{
          from_pid: self(),
          topic: "quest/cancel-result",
          data: %{ok: false, reason: reason, npc_name: conn.character.name}
        })
    end

    conn
  end

  # 交付话题选择：配置了交付物走收物结算；item 为空/缺省走无物品结算
  defp turn_topic(turn_in) do
    case Map.get(turn_in, :item) do
      nil -> "quest/report"
      "" -> "quest/report"
      _ -> "quest/turnin-request"
    end
  end

  # 关键词包含匹配：问题里含表中的关键词即命中（LPC add_action/inquiry 风格）
  defp find_answer(inquiries, keyword) when map_size(inquiries) > 0 and keyword != "" do
    Enum.find_value(inquiries, fn {key, value} ->
      if String.contains?(keyword, key), do: value, else: nil
    end)
  end

  defp find_answer(_, _), do: nil

  # atom 问询分发：目前只有子虚道人的宝镜链使用（对应 LPC ask/1 的动作分支）
  defp handle_special_answer(conn, %{asker_id: asker_id} = data, answer) do
    case conn.character.meta.kind do
      "zixu" -> Kantele.World.MirrorDaemon.Zixu.respond_to_ask(conn, data, answer)
      _ -> conn
    end
  end

  # 脚本化问询分发（Q6 数据驱动事件，不写死模块）：
  #   reply       -> 文本回话（默认回话文案）
  #   give        -> npc/give    给物品
  #   learn_skill -> npc/learn   传授技能
  #   family      -> npc/faction 拜入门派（gongxian 一并发放）
  # 各效果以事件送回玩家进程，由玩家侧 NpcScriptEvent 落盘并渲染。
  defp handle_scripted_answer(
         conn,
         %{reply_to: reply_to, asker_id: asker_id, keyword: keyword} = data,
         script
       ) do
    npc_name = conn.character.name

    case Map.get(script, "reply") do
      text when is_binary(text) and text != "" ->
        publish_tell(conn, asker_id, text)

      _ ->
        :ok
    end

    cond do
      item_id = Map.get(script, "give") ->
        send(reply_to, %Kalevala.Event{
          topic: "npc/give",
          data: %{npc_name: npc_name, item_id: item_id, asker_id: asker_id}
        })

        conn

      skill = Map.get(script, "learn_skill") ->
        send(reply_to, %Kalevala.Event{
          topic: "npc/learn",
          data: %{npc_name: npc_name, skill: skill, asker_id: asker_id}
        })

        conn

      family = Map.get(script, "family") ->
        send(reply_to, %Kalevala.Event{
          topic: "npc/faction",
          data: %{
            npc_name: npc_name,
            family: family,
            gongxian: Map.get(script, "gongxian", 0),
            asker_id: asker_id
          }
        })

        conn

      perform_id = Map.get(script, "perform_id") ->
        # 授绝招：NPC 只把配置与门派身份回执给玩家，门槛校验/落库在玩家侧
        # （SectMaster.inquiry_grant + Stats.learn_perform；见 NpcScriptEvent）
        send(reply_to, %Kalevala.Event{
          topic: "npc/perform",
          data: %{
            npc_name: npc_name,
            npc_family: teach_family(conn.character),
            config: script,
            perform_id: perform_id,
            # 问询键即中文绝招名（LPC tell_object(me, "你学会了「<键>」")）
            perform_name: keyword,
            asker_id: asker_id
          }
        })

        conn

      register_item = Map.get(script, "register_summon") ->
        keyword = Map.get(data, "keyword", "")

        send(reply_to, %Kalevala.Event{
          topic: "npc/register_summon",
          data: %{
            npc_name: npc_name,
            item_id: register_item,
            asker_id: asker_id,
            keyword: keyword
          }
        })

        conn

      true ->
        conn
    end
  end

  # 库存型问询（kind 分发）：把 kind/配置/当前库存回执给玩家进程，由玩家侧
  # `Kantele.World.InquiryHandlers` 校验背包/门派并落库；扣减通过
  # `npc/inquiry_consume` 回到本进程。
  defp handle_inquiry_script(
         conn,
         %{reply_to: reply_to, asker_id: asker_id} = data,
         script,
         kind
       ) do
    keyword = Map.get(data, :keyword, "")
    count_key = Map.get(script, "count")
    fallback_count_key = Map.get(script, "fallback_count")
    state = inquiry_state(conn.character)
    remaining = if is_binary(count_key), do: Map.get(state, count_key, 0), else: :infinity

    fallback_remaining =
      if is_binary(fallback_count_key),
        do: Map.get(state, fallback_count_key, 0),
        else: :infinity

    # #807 无崖子 / #797 金轮法王：LPC ask_zhihuan / ask_lun 沿 environment()
    # 向上找信物持有者，这段遍历必须在 NPC 进程完成（与 LPC 同相位）；结果以
    # owner 回执给玩家侧。两者持有者链语义相同（:asker/:object/:character/:npc），
    # 各 handler 按自己的门序解释（ask_lun 额外有 is_good/shen 前门）。
    # #820 masterd.c:474-509 give_item 的持有者遍历与上述同形：显式开启
    # `owner_check` 的 give_item 配置也在 NPC 侧取快照，玩家侧在技能门后、
    # 贡献门前按五分支给不同文案。
    owner =
      if kind in ["xiaoyao_zhihuan", "xueshan_lun", "xuedao_dao", "xuedao_book"] or
           (kind == "give_item" and Map.get(script, "owner_check") in [true, "true"]),
         do: zhihuan_owner(conn, data, script),
         else: nil

    send(reply_to, %Kalevala.Event{
      from_pid: self(),
      topic: "npc/inquiry",
      data: %{
        kind: kind,
        config: script,
        npc_name: conn.character.name,
        npc_id: conn.character.id,
        npc_pid: self(),
        npc_room_id: conn.character.room_id,
        npc_family: teach_family(conn.character),
        # #814 LPC ask_xiangliao 的 `is_busy()` / `is_fighting()` 判的是 NPC 自己：
        # 只能在 NPC 进程取快照，再交玩家侧 give_item 门控。
        npc_busy: npc_busy?(conn.character),
        npc_fighting: npc_fighting?(conn.character),
        asker_id: asker_id,
        asker_name: Map.get(data, :asker_name),
        perform_name: keyword,
        remaining: remaining,
        fallback_remaining: fallback_remaining,
        owner: owner,
        # #801 侠客岛 renter.c:149 create_all_helper 的_temp("helpers")：
        # NPC 进程持有列表，随问询回执给玩家侧 HireHelper 渲染/定价。
        helpers: Map.get(state, "rent_helpers") || Map.get(state, :rent_helpers)
      }
    })

    conn
  end

  # #807 LPC wuyazi.c:623-633 的持有者链：
  #   environment(zhihuan) 逐层向上，遇到角色或最外层对象即停。
  # ex 没有全局对象环境链，等价取数顺序为：
  #   提问者背包 -> 无崖子背包 -> 同房间其他角色背包 -> 房间地面物品 -> 无崖子新开出的信物。
  defp zhihuan_owner(conn, data, script) do
    item_id = Map.get(script, "item")
    asker_id = Map.get(data, :asker_id)
    asker_inventory = Map.get(data, :asker_inventory) || []
    room_id = conn.character.room_id

    cond do
      inventory_has_item?(asker_inventory, item_id) ->
        %{kind: :asker, name: Map.get(data, :asker_name), family: nil}

      character_holds_item?(conn.character, item_id) ->
        %{kind: :npc, name: conn.character.name, family: nil}

      owner = find_carrier_owner(room_id, item_id, asker_id) ->
        owner

      find_ground_owner(room_id, item_id) ->
        %{kind: :object, name: "逍遥神仙环", family: nil}

      # #1415 singleton give_item：登记表中的 owner 相当于 LPC
      # `environment(ob)` 跨房间可见的持有者。
      owner = registered_singleton_owner(item_id, script, asker_id, conn.character.id) ->
        owner

      true ->
        # LPC find_object/load_object 在无 environment 时由 create() move 到无崖子身上。
        %{kind: :npc, name: conn.character.name, family: nil}
    end
  end

  defp registered_singleton_owner(item_id, script, asker_id, npc_id) do
    if Map.get(script, "singleton") in [true, "true"] do
      case SingletonItems.owner(item_id) do
        nil ->
          nil

        %{kind: :character, id: id} = owner when id == asker_id ->
          %{owner | kind: :asker}

        %{kind: :npc} = owner ->
          %{
            kind: :npc,
            id: Map.get(owner, :id) || npc_id,
            name: Map.get(owner, :name),
            family: nil
          }

        owner ->
          owner
      end
    else
      nil
    end
  end

  defp inventory_has_item?(inventory, item_id) when is_list(inventory) and is_binary(item_id) do
    Enum.any?(inventory, fn instance -> Map.get(instance, :item_id) == item_id end)
  end

  defp inventory_has_item?(_inventory, _item_id), do: false

  defp character_holds_item?(%{inventory: inventory}, item_id)
       when is_list(inventory) and is_binary(item_id) do
    inventory_has_item?(inventory, item_id)
  end

  defp character_holds_item?(_character, _item_id), do: false

  defp find_carrier_owner(room_id, item_id, asker_id) do
    Enum.find_value(Room.npc_characters_by_id(room_id), fn character ->
      if Map.get(character, :id) != asker_id and
           inventory_has_item?(Map.get(character, :inventory), item_id) do
        %{
          kind: :character,
          name: Map.get(character, :name),
          family: family_name_of_character(character),
          master_id: family_master_id_of_character(character)
        }
      else
        nil
      end
    end)
  end

  defp find_ground_owner(room_id, item_id) do
    Enum.any?(Room.item_instances_by_id(room_id), fn instance ->
      Map.get(instance, :item_id) == item_id
    end)
  end

  defp family_name_of_character(character) do
    meta = Map.get(character, :meta) || %{}

    case Map.get(meta, :family) do
      family when is_map(family) ->
        Map.get(family, :name) || Map.get(family, "name") ||
          Map.get(family, :family_name) || Map.get(family, "family_name")

      family when is_binary(family) ->
        family

      _ ->
        nil
    end
  end

  defp family_master_id_of_character(character) do
    meta = Map.get(character, :meta) || %{}

    case Map.get(meta, :family) do
      family when is_map(family) ->
        Map.get(family, :master_id) || Map.get(family, "master_id")

      _ ->
        nil
    end
  end

  defp inquiry_state(%{meta: %{inquiry_state: state}}) when is_map(state), do: state
  defp inquiry_state(_character), do: %{}

  # 玩家侧确认发放后回执：NPC 进程自减共享库存。
  def inquiry_consume(conn, %{data: %{count_key: count_key}}) when is_binary(count_key) do
    case conn.character.meta do
      %Kantele.Character.NonPlayerMeta{inquiry_state: state} when is_map(state) ->
        state = Map.update(state, count_key, 0, fn count -> max(count - 1, 0) end)
        meta = %{conn.character.meta | inquiry_state: state}
        Kalevala.Character.Conn.put_character(conn, %{conn.character | meta: meta})

      _ ->
        conn
    end
  end

  def inquiry_consume(conn, _event), do: conn

  # #875 黑白子 ask_qipan：LPC `ob = new("/d/meizhuang/obj/qipan");
  # ob->move(this_object()); ob->wield();` —— NPC 发放后给自己补一把棋盘。
  # 复用 SpawnController.equip_item/2（与出生 carry 同一装备推断）。
  def replenish(conn, %{data: %{item_id: item_id}}) when is_binary(item_id) do
    Kantele.Character.SpawnController.equip_item(conn, item_id)
  end

  def replenish(conn, _event), do: conn

  # #814 丁春秋 ask_xiangliao 的 `start_busy(2)`：玩家侧发放成功后回执 NPC
  # 进程写自身 meta.combat.busy，由战斗 tick 逐轮递减（与玩家 start_busy 同原语）。
  def inquiry_busy(conn, %{data: %{rounds: rounds}}) when is_integer(rounds) and rounds > 0 do
    combat = conn.character.meta.combat || Combat.new()
    meta = %{conn.character.meta | combat: Combat.start_busy(combat, rounds)}
    Kalevala.Character.Conn.put_character(conn, %{conn.character | meta: meta})
  end

  def inquiry_busy(conn, _event), do: conn

  # #756 昆仑何太冲/何足道：把独特剑给予玩家后，NPC 按 LPC
  # `new("clone/weapon/changjian"); ->move(this_object()); ->wield()` 装备替代长剑。
  # 与 SpawnController.equip_carry/1 共用同一武器快照算法（wield 语义一致）。
  def inquiry_equip(conn, %{data: %{item_id: item_id}}) when is_binary(item_id) do
    case Items.get(item_id) do
      {:ok, item} ->
        instance = %Kalevala.World.Item.Instance{
          id: Kalevala.World.Item.Instance.generate_id(),
          item_id: item_id,
          created_at: DateTime.utc_now(),
          item: item
        }

        character = %{conn.character | inventory: conn.character.inventory ++ [instance]}

        case equip_weapon_meta(item) do
          nil ->
            Kalevala.Character.Conn.put_character(conn, character)

          snapshot ->
            combat = Kantele.Character.Combat.equip(character.meta.combat, :weapon, snapshot)
            meta = %{character.meta | combat: combat}
            Kalevala.Character.Conn.put_character(conn, %{character | meta: meta})
        end

      _ ->
        conn
    end
  end

  def inquiry_equip(conn, _event), do: conn

  # 与 SpawnController.equip_slot(conn, :weapon, item) 的快照字段一致。
  defp equip_weapon_meta(item) do
    meta = item.meta || %{}

    case Map.get(meta, :skill_type) do
      skill_type when skill_type not in [nil, ""] ->
        %{
          name: item.name,
          skill_type: skill_type,
          damage: Map.get(meta, :damage) || 0,
          prop: Map.get(meta, :weapon_prop),
          flag: Map.get(meta, :flag, 1)
        }

      _ ->
        nil
    end
  end

  defp publish_tell(conn, asker_id, text) do
    Kalevala.Character.Conn.publish_message(
      conn,
      "characters:#{asker_id}",
      text,
      [],
      &publish_error/2
    )
  end

  defp publish_error(conn, _error), do: conn

  defp teach_family(character) do
    case Map.get(Map.get(character.meta, :teach) || %{}, :family) do
      family when is_binary(family) and family != "" -> family
      _ -> nil
    end
  end

  # #814 NPC 自身战斗状态快照（LPC `is_busy()` / `is_fighting()`）。
  defp npc_busy?(%{meta: %{combat: %Combat{} = combat}}), do: Combat.busy?(combat)
  defp npc_busy?(_character), do: false

  defp npc_fighting?(%{meta: %{combat: %Combat{} = combat}}), do: Combat.fighting?(combat)
  defp npc_fighting?(_character), do: false

  @doc """
  LPC `set("name", new_name)` / `set("id", new_id)` / `set("long", ...)`：
  双儿 `ask_go()` 成功后由 NPC 进程自改名（玩家进程不能直接改 NPC 状态）。
  """
  def rename(conn, %{data: %{name: new_name, host_id: host_id} = data})
      when is_binary(new_name) and is_binary(host_id) do
    npc = conn.character
    meta = npc.meta

    aliases =
      ([Map.get(data, :alias) || host_id <> "'s shuang er"] ++ (Map.get(meta, :aliases) || []))
      |> Enum.uniq()

    env =
      (Map.get(meta, :env) || %{})
      |> Map.put("shuang_er_host_id", host_id)

    meta = %{meta | aliases: aliases, env: env}
    description = Map.get(data, :description) || Map.get(npc, :description)

    put_character(conn, %{npc | name: new_name, description: description, meta: meta})
  end

  def rename(conn, _event), do: conn
end
