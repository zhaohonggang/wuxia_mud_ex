defmodule Kantele.Character.GiveCommand do
  @moduledoc """
  赠送命令：`give <物品> to <人>` / `give <人> <物品>` / `give all to <人>` / `give <数量> <物品> to <人>`

  物品在自己的背包里找（按 name 或 instance id 匹配），校验不可装备/已装备后
  发 `room/give` 事件，由房间解析目标并把物品实例转交给对方进程；本进程在收到
  `give/result` 确认后再从自己背包移除物品并落盘。

  参数按空格切开后手工归类（兼容 LPC 的 `item to target` 与 `target item` 两种顺序）：
  - 含 ` to ` → 其前为物品（可带 `数量 前缀`），其后为目标
  - 否则 → 首词为目标，其余为物品

  特殊：若物品为任务物品（`liuxi:task/*`），且目标为对应 NPC（owner_id 匹配），
  则触发任务奖励结算（exp/pot/score/银子+里程碑仙丹），物品消耗，通知 MirrorDaemon。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.Carry
  alias Kantele.Character.CommandView
  alias Kantele.Character.SpecialSkills
  alias Kantele.World.Forging
  alias Kantele.World.Items
  alias Kantele.World.MirrorDaemon
  alias Kantele.World.NpcActions.Helpers
  alias Kantele.Character.SpouseSadness

  def run(conn, %{"rest" => rest}) do
    rest = String.trim(rest || "")

    case parse_args(rest) do
      {:error, msg} ->
        conn
        |> render(CommandView, "text", %{text: msg})
        |> prompt(CommandView, "prompt", %{})

      {:ok, target, item_spec} ->
        do_give(conn, target, item_spec)
    end
  end

  def run(conn, _params) do
    conn
    |> render(CommandView, "text", %{text: "你要给谁什么东西？\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  # ---- 参数解析 ----

  defp parse_args(rest) do
    cond do
      rest == "" ->
        {:error, "你要给谁什么东西？\n"}

      String.contains?(rest, " to ") ->
        parse_with_to(rest)

      true ->
        parse_target_first(rest)
    end
  end

  # give <物品> to <人> / give <数量> <物品> to <人>
  defp parse_with_to(rest) do
    [item_part, target] = String.split(rest, " to ", parts: 2)

    if String.trim(target) == "" do
      {:error, "你要给谁什么东西？\n"}
    else
      {:ok, String.trim(target), item_part}
    end
  end

  # give <人> <物品> / give <人> all
  defp parse_target_first(rest) do
    case String.split(rest, ~r/\s+/, parts: 2) do
      [target, item] ->
        if String.trim(item) == "" do
          {:error, "你要给谁什么东西？\n"}
        else
          {:ok, target, item}
        end

      _ ->
        {:error, "你要给谁什么东西？\n"}
    end
  end

  # ---- 物品解析与开送 ----

  defp do_give(conn, target, item_spec) do
    # 先判断是否为「赠予跟随者/随从」（Task #1297）：item_spec 匹配自己领导的
    # 某个跟随者，则走跟随者转让流程（room/give_character），否则走现有物品
    # 赠送流程（room/give）。
    case find_follower(conn, item_spec) do
      {:ok, follower} ->
        do_give_character(conn, target, follower)

      nil ->
        # LPC `cmds/std/give.c`：`present(item, me)` 同样会命中背包里的
        # **角色对象**（昏迷被背走的人），走 `accept_object(me, obj)`。
        # 用 `current_character/1` 而不是 `conn.character`：`get` 已经把
        # `meta.carrying` 写进 `private.update_character`，`conn.character`
        # 可能还是命令入口前的旧快照。
        case Carry.find(current_character(conn), strip_qty(item_spec)) do
          nil ->
            give_item_to_target(conn, target, item_spec)

          entry ->
            do_give_carried_character(conn, target, entry)
        end
    end
  end

  # 物品赠送（原有路径，抽成函数以便角色分支并列）
  defp give_item_to_target(conn, target, item_spec) do
    item_instance = find_item(conn, item_spec)

    cond do
      is_nil(item_instance) ->
        conn
        |> render(CommandView, "text", %{text: "你身上没有这样东西。\n"})
        |> prompt(CommandView, "prompt", %{})

      equipped?(conn, item_instance) ->
        conn
        |> render(CommandView, "text", %{text: "这件东西必须先取下装备才能给别人。\n"})
        |> prompt(CommandView, "prompt", %{})

      # LPC give.c::do_give() 首门：`no_drop` → 固定文案「这样东西不能随便给人。」
      # （量词分支才透传字符串语；EX 单件路径走 do_give 口径，P0-5）。
      # LPC 真值：0 放行，与 drop/dealer 同口径。
      lpc_truthy?(no_drop_of(item_instance)) ->
        conn
        |> render(CommandView, "text", %{text: "这样东西不能随便给人。\n"})
        |> prompt(CommandView, "prompt", %{})

      true ->
        item = Kantele.World.Item.fetch(item_instance.item_id)

        # 特殊：任务物品上交给对应 NPC
        if is_task_item?(item) do
          handle_task_give(conn, target, item_instance, item)
        else
          # 普通赠送走 room/give 事件
          # bag_extra：玩家背包扩展格总数，供莫邪判定乾坤石走「升级」还是「报价」
          # wizard：巫师打造只收 1 文（LPC moye.c wizardp 分支）
          conn
          |> event("room/give", %{
            target: target,
            item_instance: item_instance,
            item_name: item.name,
            from_id: conn.character.id,
            from_name: conn.character.name,
            # #992 洪七公 accept_object：赠予者性氏/帮派/情侣/已学标记
            from_gender: SpouseSadness.gender(conn.character),
            from_family_name: Helpers.family_name(conn.character),
            from_couple_id: SpouseSadness.couple_id(conn.character),
            from_can_learn_hong_xiaoyaoyou:
              Map.get(conn.character.meta.marks || %{}, "can_learn/hong/xiaoyaoyou", 0),
            # GAP #979 何铁手 accept_object 分支：玩家是否为教主嫡传。
            from_master_id: get_in(conn.character.meta.family || %{}, [:master_id]),
            bag_extra: Forging.bag_extra(conn.character),
            wizard: Access.wizardp(conn.character),
            # #801 侠客岛 renter.c accept_object：NPC 进程读不到玩家 temp，
            # 由给予端把 pending/rent 与特技标记随 room/give 事件带过去。
            pending_rent: pending_rent_of(conn.character),
            treat_skill: SpecialSkills.owned?(conn.character, "treat"),
            respect: Helpers.respect(conn.character),
            # #995 简长老 accept_object：读取玩家袋数/贡献/临时标记（have_cloth/newtitle）
            from_family_beggarlvl: beggarlvl_of(conn.character),
            from_gongxian: Map.get(conn.character.meta.stats || %{}, :gongxian, 0),
            from_temp_have_cloth:
              temp_of(conn.character, :have_cloth) || temp_of(conn.character, "have_cloth") || 0,
            from_temp_newtitle:
              temp_of(conn.character, :newtitle) || temp_of(conn.character, "newtitle"),
            # #38 桃花岛老船夫 accept_object：赠予者 query_temp("出海")
            from_temp_chuhai: temp_of(conn.character, "出海") || 0,
            # #67 少林汉水船夫 accept_object：玩家随身携带的货物数（非钱币物件）
            from_cargo_count:
              Enum.count(conn.character.inventory || [], fn inst ->
                case Kantele.World.Items.get(inst.item_id) do
                  {:ok, item} -> not Kantele.Item.is_currency?(item)
                  _ -> false
                end
              end),
            # #64 华山李铁嘴 accept_object：marks/李[234] 伪造书信状态机
            from_temp_marks_li: temp_of(conn.character, "marks/李") || 0,
            from_temp_marks_li2: temp_of(conn.character, "marks/李2") || 0,
            from_temp_marks_li3: temp_of(conn.character, "marks/李3") || 0,
            from_temp_marks_li4: temp_of(conn.character, "marks/李4") || 0
          })
          |> assign(:prompt, false)
        end
    end
  end

  # ---- 背着的非活体角色交给 NPC（LPC give.c 角色对象分支）----

  # LPC `do_give()` 对角色对象：
  #   message_vision("$N拿出" + obj->short() + "给$n。\n", me, who);
  #   r = who->accept_object(me, obj);      // 角色对象当普通 object 交出
  #
  # 目标必须是活人（LPC `give.c` 早退：`if (!living(who)) ... "你还是得等人家
  # 醒了再说吧。"`）。这里做与 `do_give_character/3` 同款的前置校验，
  # 活体判定由房间事件在转发时再做一次（房间侧才有完整快照）。
  defp do_give_carried_character(conn, target_name, entry) do
    target_char = find_character_in_room(conn, target_name)

    cond do
      is_nil(target_char) ->
        conn
        |> render(CommandView, "text", %{text: "这里没有这个人。\n"})
        |> prompt(CommandView, "prompt", %{})

      not Carry.living?(target_char) ->
        conn
        |> render(CommandView, "text", %{text: "你还是得等人家醒了再说吧。\n"})
        |> prompt(CommandView, "prompt", %{})

      target_char.pid == conn.character.pid ->
        conn
        |> render(CommandView, "text", %{text: "你自己给自己东西干吗？\n"})
        |> prompt(CommandView, "prompt", %{})

      true ->
        # LPC `do_give`：`message_vision("$N拿出" + obj->short() + "给$n。\n", me, who)`
        # 在调用 `accept_object` **之前**广播（拒收也照样出现）。
        Kantele.World.RoomActions.Helpers.broadcast_vision(
          conn,
          conn.character.room_id,
          "{npc}拿出#{Map.get(entry, :name) || "她"}给#{target_char.name}。\n"
        )

        conn
        |> event("room/give_carried_character", %{
          target: target_name,
          carried: entry,
          from_id: conn.character.id,
          from_name: conn.character.name
        })
        |> assign(:prompt, false)
    end
  end

  # ---- 跟随者/随从转让（Task #1297）----

  defp do_give_character(conn, target_name, follower) do
    target_char = find_character_in_room(conn, target_name)

    cond do
      is_nil(target_char) ->
        conn
        |> render(CommandView, "text", %{text: "这里没有这个人。\n"})
        |> prompt(CommandView, "prompt", %{})

      target_char.pid == conn.character.pid ->
        conn
        |> render(CommandView, "text", %{text: "不能把跟随者交给自己。\n"})
        |> prompt(CommandView, "prompt", %{})

      true ->
        conn
        |> event("room/give_character", %{
          target: target_name,
          follower: %{
            id: follower.id,
            pid: follower.pid,
            name: follower.name
          },
          from_id: conn.character.id,
          from_name: conn.character.name
        })
        |> assign(:prompt, false)
    end
  end

  # 在自己领导的跟随者列表中按 id 或 name 匹配跟随者
  defp find_follower(conn, follower_spec) do
    followers = conn.character.meta.followers || []

    case Enum.find(followers, fn follower ->
           follower.id == follower_spec or follower.name == follower_spec
         end) do
      nil -> nil
      follower -> {:ok, follower}
    end
  end

  defp find_character_in_room(conn, target_name) do
    room = get_room(conn)
    private = room.private || %{}
    characters = Map.get(private, :characters, [])

    Enum.find(characters, fn char ->
      char.id == target_name or char.name == target_name
    end)
  end

  defp pending_rent_of(character) do
    temp = Map.get(character.meta || %{}, :temp) || %{}
    Map.get(temp, "pending/rent") || Map.get(temp, :pending_rent)
  end

  # 判断是否为任务物品
  defp is_task_item?(item) do
    String.starts_with?(item.id, "liuxi:task/")
  end

  # 处理任务物品上交
  defp handle_task_give(conn, target, item_instance, item) do
    # 在当前房间找目标 NPC
    target_npc = find_npc_in_room(conn, target)

    if target_npc && valid_task_target?(item, target_npc) do
      settle_task_reward(conn, item_instance, item, target_npc)
    else
      conn
      |> render(CommandView, "text", %{text: "这个人不需要这件东西。\n"})
      |> prompt(CommandView, "prompt", %{})
    end
  end

  defp find_npc_in_room(conn, target) do
    room = get_room(conn)
    private = room.private || %{}
    characters = Map.get(private, :characters, [])

    Enum.find(characters, fn char ->
      char.id == target || char.name == target
    end)
  end

  defp get_room(conn) do
    Map.get(conn, :room) || conn.private.room ||
      Kantele.World.Room.snapshot(conn.character.room_id)
  end

  defp valid_task_target?(item, npc) do
    target_id = item.meta.owner_id
    target_id && (npc.id == target_id || npc.name == item.meta.owner)
  end

  defp settle_task_reward(conn, item_instance, item, target_npc) do
    character = conn.character

    # 1. 从背包移除物品实例
    conn = remove_item(conn, item_instance)

    # 2. 计算奖励（参考 LPC do_return）
    mirror_count = Map.get(character.meta.stats, :mirror_count, 0) + 1
    new_count = mirror_count

    exp = (100 + :rand.uniform(100)) * new_count

    pot =
      cond do
        new_count > 20 -> 2000 + :rand.uniform(2000)
        new_count > 10 -> 1000 + :rand.uniform(1000)
        new_count > 5 -> 500 + :rand.uniform(500)
        true -> 100 + :rand.uniform(100)
      end

    pot =
      case new_count do
        10 -> pot + 1000
        20 -> pot + 4000
        30 -> pot + 10000
        _ -> pot
      end

    # Stats.new() 里 kar 初值为 0（LPC logind.c 未设福缘）；
    # :rand.uniform(0) 会抛 FunctionClauseError，令整个任务奖励结算崩掉。
    # 福缘 <= 0 时按 LPC `random(kar)` 的边界语义回落到 1（score 最低 11）。
    kar = max(Map.get(character.meta.stats, :kar, 20) || 20, 1)
    score = 10 + :rand.uniform(kar)

    # 3. 发放奖励（每步都基于 conn 当前角色，避免相互覆盖）
    conn = add_exp(conn, exp)
    conn = add_pot(conn, pot)
    conn = add_score(conn, score)
    conn = give_silver(conn, 10)
    conn = update_mirror_count(conn, new_count)

    # 4. 里程碑奖励
    conn = check_milestone_reward(conn, new_count)

    # 5. 通知 MirrorDaemon
    task_name = String.replace(item.id, "liuxi:task/", "")
    MirrorDaemon.on_task_completed(task_name, %{id: character.id, name: character.name})

    # 6. 广播
    conn
    |> render(CommandView, "text", %{
      text:
        "你将#{item.name}交给了#{target_npc.name}。\n" <>
          "获得#{exp}点经验、#{pot}点潜能、#{score}点阅历、10两白银。\n" <>
          "这是你这一轮完成的第#{new_count}个宝镜任务。\n"
    })
    |> prompt(CommandView, "prompt", %{})
  end

  defp current_character(conn), do: conn.private.update_character || conn.character

  defp remove_item(conn, item_instance) do
    character = current_character(conn)
    new_inventory = Enum.reject(character.inventory, fn inst -> inst.id == item_instance.id end)
    conn |> put_character(%{character | inventory: new_inventory})
  end

  defp add_exp(conn, exp) do
    character = current_character(conn)
    new_stats = Map.put(character.meta.stats, :combat_exp, character.meta.stats.combat_exp + exp)
    conn |> put_character(%{character | meta: %{character.meta | stats: new_stats}})
  end

  defp add_pot(conn, pot) do
    character = current_character(conn)
    limit = Map.get(character.meta.stats, :potential_limit, 10000)
    current = character.meta.stats.potential
    new_pot = min(current + pot, limit)
    new_stats = Map.put(character.meta.stats, :potential, new_pot)
    conn |> put_character(%{character | meta: %{character.meta | stats: new_stats}})
  end

  defp add_score(conn, score) do
    character = current_character(conn)
    new_stats = Map.put(character.meta.stats, :score, character.meta.stats.score + score)
    conn |> put_character(%{character | meta: %{character.meta | stats: new_stats}})
  end

  defp give_silver(conn, amount) do
    character = current_character(conn)

    new_stats =
      Map.put(character.meta.stats, :silver, Map.get(character.meta.stats, :silver, 0) + amount)

    conn |> put_character(%{character | meta: %{character.meta | stats: new_stats}})
  end

  defp update_mirror_count(conn, count) do
    character = current_character(conn)
    new_stats = Map.put(character.meta.stats, :mirror_count, count)
    conn |> put_character(%{character | meta: %{character.meta | stats: new_stats}})
  end

  defp check_milestone_reward(conn, count) do
    gift_id =
      case count do
        100 ->
          random_gift([
            "liuxi:gift/perwan",
            "liuxi:gift/kardan",
            "liuxi:etc/prize4",
            "liuxi:etc/prize5"
          ])

        200 ->
          random_gift(["liuxi:gift/str2", "liuxi:gift/int2", "liuxi:gift/con2", "liuxi:gift/dex2"])

        300 ->
          random_gift(["liuxi:gift/str3", "liuxi:gift/int3", "liuxi:gift/con3", "liuxi:gift/dex3"])

        400 ->
          random_gift([
            "liuxi:item/xuantie",
            "liuxi:etc/bipo",
            "liuxi:etc/huanshi",
            "liuxi:etc/binghuozhu",
            "liuxi:etc/leishenzhu"
          ])

        500 ->
          random_gift(["liuxi:obj/guo", "liuxi:max/xuanhuang", "liuxi:max/longjia"])

        _ ->
          nil
      end

    if gift_id do
      case Kantele.World.Story.Gift.drop_to_random_room(
             gift_id,
             gift_drop_text(gift_id),
             fn _ -> true end
           ) do
        {:ok, _player} -> :ok
        _ -> :ok
      end
    end

    conn
  end

  defp gift_drop_text(gift_id) do
    item = Kantele.World.Item.fetch(gift_id)
    unit = Map.get(item.meta, :unit) || "个"
    "一#{unit}#{item.name}从天而降！"
  end

  defp random_gift(list) do
    Enum.random(list)
  end

  # 按 数量 前缀：`give 2 包子 to 人`。数量项本期简化为整物转移（数量拆分留待后续）。
  defp find_item(conn, item_spec) do
    item_name = strip_qty(item_spec)

    Enum.find(conn.character.inventory, fn instance ->
      item = Kantele.World.Item.fetch(instance.item_id)

      instance.id == item_name || item.callback_module.matches?(item, item_name)
    end)
  rescue
    _ -> nil
  end

  defp strip_qty(item_spec) do
    case Integer.parse(String.trim(item_spec)) do
      {_qty, rest} when rest != "" -> String.trim(rest)
      _ -> item_spec
    end
  end

  # LPC 真值（query 判定）：nil/false/0 为假，其余（含自定义字符串）为真
  defp lpc_truthy?(nil), do: false
  defp lpc_truthy?(false), do: false
  defp lpc_truthy?(0), do: false
  defp lpc_truthy?(_), do: true

  defp no_drop_of(item_instance) do
    item = Kantele.World.Item.fetch(item_instance.item_id)
    meta = Map.get(item, :meta) || %{}
    Map.get(meta, :no_drop) || Map.get(meta, "no_drop")
  rescue
    _ -> nil
  end

  # 已装备物品不能赠送：装备快照没有 instance id，按名称比对（LPC equipped worn/wielded）
  defp equipped?(conn, item_instance) do
    item = Kantele.World.Item.fetch(item_instance.item_id)
    character = conn.private.update_character || conn.character

    character.meta.combat.equipped
    |> Enum.any?(fn {_slot, snap} -> Map.get(snap, :name) == item.name end)
  end

  # #995：玩家袋数，优先 meta.family.beggarlvl，回退 meta.env.beggarlvl（与 sect_master.ex/gaibang_qingzhu.ex 一致）
  defp beggarlvl_of(character) do
    case Map.get(character.meta, :family) do
      family when is_map(family) ->
        case Map.get(family, :beggarlvl) || Map.get(family, "beggarlvl") do
          lvl when is_integer(lvl) -> lvl
          _ -> env_beggarlvl(character)
        end

      _ ->
        env_beggarlvl(character)
    end
  end

  defp env_beggarlvl(character) do
    case Map.get(Map.get(character.meta, :env, %{}), :beggarlvl) ||
           Map.get(Map.get(character.meta, :env, %{}), "beggarlvl") do
      lvl when is_integer(lvl) -> lvl
      _ -> 0
    end
  end

  # #995：读取玩家 meta.temp 中的标记（atom 或 string key 双读，对应 LPC query_temp）
  defp temp_of(character, key) do
    temp = Map.get(character.meta, :temp) || %{}

    case key do
      k when is_atom(k) ->
        Map.get(temp, k) || Map.get(temp, Atom.to_string(k))

      k when is_binary(k) ->
        Map.get(temp, k) || Map.get(temp, String.to_atom(k))

      _ ->
        nil
    end
  end
end
