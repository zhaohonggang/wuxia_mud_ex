defmodule Kantele.World.HongqigongAccept do
  @moduledoc """
  洪七公收「食物」的完整状态机（LPC `kungfu/class/gaibang/hong.c:940-1050`
  `accept_object`，食物/情侣链机制）。

  ## LPC 原文门序（逐条对应）

  ```lpc
  int accept_object(object who, object ob)
  {
      int lv;
      string by;
      object me;
      string hid;
      object hob;

      me = this_object();

      // Gate 1: !food_supply -> 拒收
      if (! ob->query("food_supply"))
      {
          command("say 你给我这个干啥？");
          return -1;
      }

      // Gate 2: !intp(level) || lv<1 || !stringp(by) -> 拒收
      if (! intp(lv = ob->query("level"))
         || lv < 1
         || ! stringp(by = ob->query("by")))
      {
          command("say 这东西看上去也没啥特别的，你自个留着吧。");
          return -1;
      }

      // Gate 3: lv<100 -> 拒收（message_vision）
      if (lv < 100) { message_vision(...); return -1; }

      // Gate 4: lv<120 -> 拒收（message_vision）
      if (lv < 120) { message_vision(...); return -1; }

      // Gate 5: 赞美广播（message_vision，落地后继续）
      message_vision(HIW "$N" HIW "嗅了嗅$n" HIW "递来的" + ob->name() +
                     HIW "，尝了几口，直咂舌头，连声称赞。\n" NOR, me, who);

      // Gate 6: !who->id(by) -> 收下，不授（return 1）
      if (! who->id(by)) { command("say ..."); return 1; }

      // Gate 7: gender != "女性" -> 收下，不授（return 1）
      if (who->query("gender") != "女性") { command("say ..."); return 1; }

      // Gate 8: family == 丐帮 -> 收下，不授（return 1）
      if (who->query("family/family_name") == query("family/family_name"))
      { command("say ..."); return 1; }

      // Gate 9: can_learn/hong/xiaoyaoyou >= 1 -> 收下，不授（return 1）
      if (who->query("can_learn/hong/xiaoyaoyou") >= 1)
      { command("pat ..."); command("say ..."); return 1; }

      // Gate 10: 授 xiaoyaoyou + improve_skill("martial-cognize", 1500000)
      command("stuff");
      command("say 老叫花没啥值钱的，就传你一套拳法作为报答吧。");
      tell_object(who, HIC "\n洪七公同意传授你「逍遥游拳法」。\n" NOR);
      who->set("can_learn/hong/xiaoyaoyou", 1);
      who->improve_skill("martial-cognize", 1500000);

      // Gate 11: lv>=200 -> 情侣链（授配偶 xianglong-zhang + improve_skill）
      if (lv >= 200) { ... }

      // Gate 12: destruct(ob)，return 1
      destruct(ob);
      return 1;
  }
  ```

  ## ex 侧的进程边界

  本模块跑在**洪七公自己的进程**里（`characters/give` 事件）。
  所有门控只依赖：
  - `item_instance.item.attrs` 中的 `food_supply`/`level`/`by`（UCL `meta` 映射）
  - `data` 中的 `from_gender`/`from_family_name`/`from_couple_id`/
    `from_can_learn_hong_xiaoyaoyou`（由 `give_command.ex` 经 `room.ex` 透传）

  唯一跨进程的是**玩家 meta 修改**（can_learn 标记、martial-cognize 批量加点、
  物品销毁）：由 NPC 进程通过 `give_character_object/result` 事件发回
  赠予者进程，由 `Kantele.Character.GiveEvent.result_character_object/2` 落地。

  配偶授武功（门 11）：NPC 进程向配偶 pid 发 `hongqigong/spouse_grant` 事件，
  配偶进程自行落地 can_learn/improve_skill。

  ## 与 LPC 的偏差（如实登记）

  1. **物品销毁由玩家进程执行**：LPC `destruct(ob)` 在 NPC 进程；ex 中物品在玩家背包，
     由玩家进程 `result_character_object/2` 移除实例。
  2. **`who->id(by)` 译为 `from_id == by`**：LPC `id()` 检查对象 id 是否匹配字符串；
     ex 中 `from_id` 是赠予者 player id，`by` 是食物 item.attrs 上的字符串。
  3. **`pat`/`stuff`/`sigh` 动作**：LPC `command("pat ...")` 等 emote，ex 中合并进
     广播文案（不影响机制逻辑）。
  """

  alias Kalevala.Event
  alias Kantele.World.RoomActions.Helpers

  @xiaoyaoyou_key "can_learn/hong/xiaoyaoyou"
  @xianglongzhang_key "can_learn/hong/xianglong-zhang"
  @martial_cognize "martial-cognize"
  @cognize_points 1_500_000

  @doc """
  入口：由 `Kantele.Character.GiveEvent.handle_accept_give/4` 在洪七公进程里调用。

  `data` 需包含：from_id, from_name, from_gender, from_family_name, from_couple_id,
  from_can_learn_hong_xiaoyaoyou, reply_to。
  """
  def handle(conn, npc, item_instance, data, _from_name, _rule \\ nil) do
    # `item_instance.item` 在未解析时是 ItemNotLoaded 占位，且 Item 结构体并无
    # `attrs` 字段（旧实现 `item.attrs` 恒 nil → 恒 Gate 1 拒收）。
    # 统一走 `Item.fetch/1` 取共享定义，食物任务字段在 `meta` 上。
    item = Kantele.World.Item.fetch(item_instance.item_id)
    meta = item.meta

    food_supply = Map.get(meta, :food_supply)
    level = Map.get(meta, :level)
    by = Map.get(meta, :by)

    from_id = Map.get(data, :from_id)
    from_name = Map.get(data, :from_name)
    from_gender = Map.get(data, :from_gender)
    from_family_name = Map.get(data, :from_family_name)
    from_couple_id = Map.get(data, :from_couple_id)
    from_can_learn_xiaoyaoyou = Map.get(data, :from_can_learn_hong_xiaoyaoyou) || 0

    npc_family = Map.get(Map.get(npc.meta, :family) || %{}, :family_name) || "丐帮"

    # ---- Gates 1-4：拒收（LPC return -1，item 留在玩家背包）----
    # 注意：`not nil` 在 Elixir 会抛 ArgumentError（`not` 是严格布尔算子），
    # LPC `!food_supply` 把 nil 当 false，故这里必须用 `in [true, 1]` 判真。
    # 另外必须用 tagged 结果 + case 分流：原先 cond 的返回值被丢弃，
    # 拒收后仍会继续执行 Gate 5+（误授武功）。
    gate =
      cond do
        food_supply not in [true, 1] ->
          {:reject, "你给我这个干啥？"}

        not is_integer(level) or level < 1 or not is_binary(by) ->
          {:reject, "这东西看上去也没啥特别的，你自个留着吧。"}

        level < 100 ->
          {:reject_after_broadcast, "这东西你还是自个留着吧。"}

        level < 120 ->
          {:reject_after_broadcast, "味道不错，可还是稍微欠那么点儿火候。"}

        true ->
          :ok
      end

    case gate do
      {:reject, line} ->
        return_reject(conn, npc, data, say(line))

      {:reject_after_broadcast, line} ->
        conn = broadcast_line(conn, npc, say(line))
        return_reject(conn, npc, data, [])

      :ok ->
        accept_path(
          conn,
          npc,
          item_instance,
          data,
          item,
          level,
          by,
          from_id,
          from_name,
          from_gender,
          from_family_name,
          from_couple_id,
          from_can_learn_xiaoyaoyou,
          npc_family
        )
    end
  end

  # ---- Gate 5+：收下并可能授武功 ----

  defp accept_path(
         conn,
         npc,
         item_instance,
         data,
         item,
         level,
         by,
         from_id,
         from_name,
         from_gender,
         from_family_name,
         from_couple_id,
         from_can_learn_xiaoyaoyou,
         npc_family
       ) do
    # ---- Gate 5：赞美广播（落地后继续，非终端）----
    conn =
      broadcast_line(
        conn,
        npc,
        "{npc}嗅了嗅#{from_name}递来的#{item.name}，尝了几口，直咂舌头，连声称赞。"
      )

    # ---- Gates 6-12：收下并可能授武功 ----
    cond do
      # Gate 6：给予者不是制作者（from_id != by）
      from_id != by ->
        conn = broadcast_line(conn, npc, say("可惜不知道是谁做的，有空可得给我引见引见。"))
        return_accept_keep_only(conn, npc, data, item_instance)

      # Gate 7：非女性
      from_gender != "女性" ->
        conn = broadcast_line(conn, npc, say("想不到你一个大老爷们手艺也不错。难得，难得。"))
        return_accept_keep_only(conn, npc, data, item_instance)

      # Gate 8：本帮弟子（family_name == 丐帮）
      from_family_name == npc_family ->
        conn = broadcast_line(conn, npc, say("帮里有你这样的人真不错，以后就靠你多照顾了。"))
        return_accept_keep_only(conn, npc, data, item_instance)

      # Gate 9：已学过逍遥游拳法
      from_can_learn_xiaoyaoyou >= 1 ->
        conn = broadcast_line(conn, npc, say("pat " <> from_id))
        conn = broadcast_line(conn, npc, say("又给老叫花解搀来了？多谢，多谢。"))
        return_accept_keep_only(conn, npc, data, item_instance)

      # Gate 10-11：授武功 + 可能情侣链
      true ->
        conn = broadcast_line(conn, npc, say("老叫花没啥值钱的，就传你一套拳法作为报答吧。"))

        # 授予者：can_learn/hong/xiaoyaoyou=1 + improve_skill("martial-cognize", 1500000)
        reply(data, %{
          ok: true,
          instance_id: item_instance.id,
          can_learn_set: %{
            @xiaoyaoyou_key => 1
          },
          improve_skill_batch: %{
            @martial_cognize => @cognize_points
          },
          message: "\n洪七公同意传授你「逍遥游拳法」。\n"
        })

        # Gate 11：lv>=200 情侣链
        if level >= 200 do
          handle_couple_chain(conn, npc, data, from_id, from_name, from_couple_id)
        else
          conn
        end
    end
  end

  # ---- 配偶链（LPC lv>=200 分支）----

  defp handle_couple_chain(conn, npc, data, from_id, from_name, from_couple_id) do
    cond do
      # 没有 couple/id
      not is_binary(from_couple_id) or from_couple_id == "" ->
        conn = broadcast_line(conn, npc, say("却不知你如今有婆家了没有，可要老叫花给你介绍？"))
        conn

      true ->
        case find_spouse_pid(from_couple_id) do
          # 配偶不在线
          nil ->
            conn = broadcast_line(conn, npc, say("可惜你那位不在，否则我倒是可以传他两手功夫。罢了，罢了。"))
            conn

          # 配偶在线 -> 发 hongqigong/spouse_grant 事件
          spouse_pid ->
            send(spouse_pid, %Event{
              from_pid: self(),
              topic: "hongqigong/spouse_grant",
              data: %{
                grantor_id: from_id,
                grantor_name: from_name,
                can_learn_set: %{
                  @xianglongzhang_key => 1
                },
                improve_skill_batch: %{
                  @martial_cognize => @cognize_points
                },
                message: "\n洪七公同意传授你「降龙十八掌」。\n"
              }
            })

            conn = broadcast_line(conn, npc, say("什么时候空了也叫你那位来，我也教他点东西。"))
            conn
        end
    end
  end

  defp find_spouse_pid(couple_id) do
    case Kantele.Character.Presence.characters() do
      chars when is_list(chars) ->
        Enum.find(chars, fn c -> c.id == couple_id end)
        |> Map.get(:pid)

      _ ->
        nil
    end
  rescue
    _ ->
      nil
  end

  # ---- 拒收（item 留在玩家背包，ok: false）----

  defp return_reject(conn, npc, data, lines) do
    conn = broadcast_lines(conn, npc, lines)

    # lines 可能是单条字符串，也可能是 []（已先行广播后调用）→ List.last 可能 nil。
    reason =
      case lines |> List.wrap() |> List.last() do
        nil -> ""
        line when is_binary(line) -> strip_placeholders(line)
        _ -> ""
      end

    reply(data, %{ok: false, reason: reason})

    conn
  end

  # ---- 收下但不授武功（item 移入 NPC，ok: true，无教学数据）----

  defp return_accept_keep_only(conn, _npc, data, item_instance) do
    reply(data, %{
      ok: true,
      instance_id: item_instance.id,
      can_learn_set: %{},
      improve_skill_batch: %{}
    })

    conn
  end

  # ---- 工具函数 ----

  defp say(text), do: "{npc}说道：#{text}"

  defp broadcast_line(conn, npc, line) when is_binary(line) do
    Helpers.broadcast_vision(conn, npc.room_id, line <> "\n")
  end

  defp broadcast_lines(conn, npc, lines) do
    Enum.reduce(List.wrap(lines), conn, fn line, acc ->
      broadcast_line(acc, npc, line)
    end)
  end

  defp strip_placeholders(text) do
    text
    |> String.replace("{npc}说道：", "")
    |> String.replace("{name}", "你")
  end

  defp reply(data, payload) do
    case Map.get(data, :reply_to) do
      pid when is_pid(pid) ->
        send(pid, %Event{
          from_pid: self(),
          topic: "give_character_object/result",
          data: payload
        })

        :ok

      _ ->
        :ok
    end
  end
end
