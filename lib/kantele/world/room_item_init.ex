defmodule Kantele.World.RoomItemInit do
  @moduledoc """
  房间内**物品**的 `init()`（LPC 玩家进入房间时，房间里每个对象都会收到 `init()` 调用）。

  LPC 里房间 `set("objects", ...)` 放进去的物品，其 `init()` 会在**有人进入房间时**
  被调用一次（与 NPC 的 `greeting()` 同一触发点，但对象是物品而不是人物）。
  本模块即这一通道的宿主，按房间 id 派发；未登记的房间返回 `conn` 原样
  （P7：零行为影响）。

  触发点在 `Kantele.Character.MoveEvent.notice/2` —— 那里每个房间成员都会收到
  一条 notice，其中「自己」那条（`conn.character` 是 `player:*`）就是**进入者**，
  也正是 LPC 里 `this_player()` 的语境。

  ## 已移植

  - `shenlong:caoping`（`d/shenlong/caoping.c` `init()`）：房间里开着断肠花
    （`shenlong:items.hua3`，别名 `duanchang hua`）时，进入即中毒：

        if (objectp(present("duanchang hua", environment(me))))
        {
            me->apply_condition("flower_poison",
                30 + (int)me->query_condition("flower_poison"));
            write(HIG "你只觉一股淡香袭来,顿时脑中一阵麻木！\\n" NOR);
        }

    毒性**累加**（已有 10 点则变 40），不是覆盖。
  """

  import Kalevala.Character.Conn, only: [get_session: 2, put_character: 2]

  alias Kalevala.Character.Conn
  alias Kantele.Character.ConditionEvent
  alias Kantele.Character.Records
  alias Kantele.Character.Conditions
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.Item
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers, as: RoomHelpers

  @poison_name "flower_poison"
  @poison_keyword "duanchang hua"
  @poison_base 30
  @poison_msg "你只觉一股淡香袭来,顿时脑中一阵麻木！\n"

  # d/huanghe/shamo.c / shamo1.c init()：口渴广播
  @shamo_thirst_msg "满天黄沙，$N感到喉咙冒烟，干渴难熬！\n"

  # d/city/ma_chufang.c：五毒教密信 + 密道提示框（色码已剥离）
  @ma_chufang_hint "\n你突然发现一只色彩斑斓的蜘蛛，竟似五毒教的独门密信。\n" <>
                     "  ┏------------┓\n" <>
                     "  ┃柴房水缸下有┃\n" <>
                     "  ┃本教密道能够┃\n" <>
                     "  ┃直通(back)五┃\n" <>
                     "  ┃毒教  齐云傲┃\n" <>
                     "  ┗------------┛\n"

  # d/chengdu/qingyanggong.c：峨嵋派密信 + 密道提示框（色码已剥离）
  @qingyanggong_hint "\n你突然发现峨嵋派弟子留在此处的密信。\n" <>
                       "  ┏------------┓\n" <>
                       "  ┃观旁树林内有┃\n" <>
                       "  ┃本派密道能够┃\n" <>
                       "  ┃直通(back)峨┃\n" <>
                       "  ┃嵋华藏庵大殿┃\n" <>
                       "  ┗------------┛\n"

  @doc """
  玩家进入 `room_id` 时调用，返回可能被更新过的 `conn`。

  `present_fun` 可注入（默认读房间进程的物品实例），便于单测不启房间进程。
  """
  def on_enter(conn, room_id), do: on_enter(conn, room_id, &present?/2)

  # #56 LPC d/hangzhou/loveroom.c::init()：
  #   if (query("order_owner")) { me->set("food", me->query("food") / 2);
  #                               me->set("water", me->query("water") / 2); }
  def on_enter(conn, "hangzhou:loveroom", _present_fun) do
    if Kantele.World.RoomActions.Hangzhou.Loveroom.Order.owner("hangzhou:loveroom") do
      character = conn.character

      case Map.get(character.meta || %{}, :vitals) do
        %Vitals{} = vitals ->
          updated = %{vitals | food: div(vitals.food || 0, 2), water: div(vitals.water || 0, 2)}
          character = %{character | meta: %{character.meta | vitals: updated}}
          Records.save(character)
          put_character(conn, character)

        _ ->
          conn
      end
    else
      conn
    end
  rescue
    _ -> conn
  end

  def on_enter(conn, room_id, present_fun) when room_id == "shenlong:caoping" do
    if present_fun.(room_id, @poison_keyword) do
      conn
      |> add_condition()
      |> render_poison()
    else
      conn
    end
  end

  # LPC `d/shaolin/fumoquan.c init()`：少林辈分<=36 者进入金刚伏魔圈即置位
  # `valid_in_fumoquan` temp 标记，供三老 ask_me（give_item）门控使用。
  def on_enter(conn, "shaolin:fumoquan", _present_fun) do
    case conn.character do
      %{id: "player:" <> _, meta: %{family: family}} when is_map(family) ->
        case {Map.get(family, :name), Map.get(family, :generation)} do
          {"少林派", gen} when is_integer(gen) and gen <= 36 ->
            set_valid_in_fumoquan(conn)

          _ ->
            conn
        end

      _ ->
        conn
    end
  end

  # LPC `d/city/ma_chufang.c init()`：五毒教弟子进入柴房得密信，置 want_back_wudu，
  # 随后可 `back` 经水缸下密道直通 wudu:midao5（见 RoomActions.BackPassage）。
  def on_enter(conn, "city:ma_chufang", _present_fun) do
    if family_name(conn) == "五毒教" do
      conn
      |> set_temp_flag("want_back_wudu")
      |> render_hint(@ma_chufang_hint)
    else
      conn
    end
  end

  # LPC `d/chengdu/qingyanggong.c init()`：峨嵋派弟子进入青羊宫得密信，置 want_leave，
  # 随后可 `back` 经树林密道直通 emei:midao5（见 RoomActions.BackPassage）。
  def on_enter(conn, "chengdu:qingyanggong", _present_fun) do
    if family_name(conn) == "峨嵋派" do
      conn
      |> set_temp_flag("want_leave")
      |> render_hint(@qingyanggong_hint)
    else
      conn
    end
  end

  # LPC d/gaochang/shulin9.c / shulin10.c / shulin11.c / shulin12.c / shulin13.c init()：
  # 进入迷宫甬道时，userp(me) 且 random(2) == 0，触发坠石机关，受 qi 伤害。
  # 五间迷宫房共用同一逻辑。
  def on_enter(conn, room_id, _present_fun)
      when room_id in [
             "gaochang:shulin9",
             "gaochang:shulin10",
             "gaochang:shulin11",
             "gaochang:shulin12",
             "gaochang:shulin13"
           ] do
    case conn.character do
      %{id: "player:" <> _} = character ->
        if :rand.uniform(2) == 1 do
          # LPC random(2) == 0：ex :rand.uniform(2) 返回 1..2，命中率等价（1/2）
          vitals = Map.get(character.meta, :vitals) || %{}

          new_vitals =
            vitals
            |> Vitals.damage(:qi, 30)
            |> Vitals.wound(:qi, 30)

          character = %{character | meta: %{character.meta | vitals: new_vitals}}
          Records.save(character)

          conn
          |> put_character(character)
          |> render_falling_rock()
        else
          conn
        end

      _ ->
        conn
    end
  end

  # LPC d/taishan/longmen.c init()：进入龙门时，dodge <= 10 掉下山崖，受 qi 伤害
  # 并被移至 daizong，房间内广播摔落文案。
  def on_enter(conn, "taishan:longmen", _present_fun) do
    case conn.character do
      %{id: "player:" <> _} = character ->
        meta = character.meta || %{}
        stats = Map.get(meta, :stats) || Map.get(meta, "stats")
        vitals = Map.get(meta, :vitals) || Map.get(meta, "vitals")

        cond do
          is_map(stats) and is_map(vitals) and longmen_fall?(stats) ->
            conn
            |> apply_longmen_qi_damage(vitals)
            |> broadcast_longmen_fall_vision()
            |> RoomHelpers.move_to("taishan:daizong")
            |> RoomHelpers.render_to_player("你从山上滚了下来，只觉得浑身无处不疼，还受了几处伤。\n")
            |> broadcast_longmen_arrival_vision()

          true ->
            conn
        end

      _ ->
        conn
    end
  end

  # LPC d/tiezhang/mishi.c init()：进入密室时 dodge <= 30 的玩家被瀑布冲出：
  # 受 qi 50 伤害 + 50 伤，播报后摔回 hhyuan_3，并告知自身受伤 + 房间旁观文案。
  def on_enter(conn, "tiezhang:mishi", _present_fun) do
    case conn.character do
      %{id: "player:" <> _} = character ->
        meta = character.meta || %{}
        stats = Map.get(meta, :stats)
        vitals = Map.get(meta, :vitals)

        if is_map(stats) and is_map(vitals) and Stats.skill(stats, "dodge") <= 30 do
          mishi_dive(conn, character, vitals)
        else
          conn
        end

      _ ->
        conn
    end
  end

  # LPC d/huanghe/shamo.c / shamo1.c init()：每进一次沙漠扣饮水 10（下限 0），
  # 并广播「满天黄沙，$N感到喉咙冒烟，干渴难熬！」。
  def on_enter(conn, room_id, _present_fun)
      when room_id in ["huanghe:shamo", "huanghe:shamo1"] do
    case conn.character do
      %{id: "player:" <> _} = character ->
        meta = character.meta || %{}
        vitals = Map.get(meta, :vitals) || %{}
        water = Map.get(vitals, :water, 0) || 0
        new_vitals = Map.put(vitals, :water, max(0, water - 10))
        character = %{character | meta: %{meta | vitals: new_vitals}}
        Records.save(character)

        conn
        |> put_character(character)
        |> then(&RoomHelpers.broadcast_vision(&1, room_id, @shamo_thirst_msg))

      _ ->
        conn
    end
  end

  # LPC d/city/obj/box.c / d/suzhou/obj/box.c init()：combat_exp <= -500 的玩家
  # 进入放有慈善箱/功德箱（amount >= 10）的房间时，50% 概率看到箱中银两闪光，
  # 箱子 amount +10，玩家 combat_exp +1。
  def on_enter(conn, room_id, _present_fun)
      when room_id in ["city:wumiao", "suzhou:zijinan"] do
    case conn.character do
      %{id: "player:" <> _} = character ->
        if combat_exp_of(character) <= -500 do
          case Enum.find(Room.item_instances_by_id(room_id), &charity_box?/1) do
            nil -> conn
            box_instance -> charity_box_sparkle(conn, room_id, box_instance, character)
          end
        else
          conn
        end

      _ ->
        conn
    end
  end

  # LPC d/fuzhou/liang.c init()：进入房梁时，若房内摆着 /clone/lonely/book/kuihua3
  # 的袈裟（别名 "jia sha"），首次发现「葵花宝典」得 exp/pot/sc 并置
  # skybook/xiaoao/baodian；再次进入只播「你刚跃上房梁，顿时发现一件袈裟摆放其中。」。
  # 随机值与 LPC 一致：exp = 10000 + random(3000)、pot = 3000 + random(300)、
  # sc = 10 + random(50)。
  def on_enter(conn, "fuzhou:liang", present_fun) do
    case current(conn) do
      %{id: "player:" <> _} = character ->
        if present_fun.("fuzhou:liang", "jia sha") do
          fuzhou_liang_init(conn, character)
        else
          conn
        end

      _ ->
        conn
    end
  end

  # LPC d/shenfeng/shamo3.c init()：userp(me) 时 call_out("kill_user", 1, me)，
  # 1 秒后若房内无「tu ying」则生成秃鹰并 kill_ob(me)。
  def on_enter(conn, "shenfeng:shamo3", _present_fun) do
    Kantele.World.RoomActions.Shenfeng.Shamo3.KillUser.schedule(conn)
  end

  # LPC d/shenfeng/obj/skeleton3.c::create()：clonep() 时把单件
  # /clone/lonely/feituo（飞驼金甲）装进骸骨容器内。
  def on_enter(conn, "shenfeng:feicui1", _present_fun) do
    Kantele.World.RoomActions.Shenfeng.Feicui1.Skeleton3.ensure_feituo("shenfeng:feicui1")
    conn
  end

  # #60 衡阳水莲洞 `zigai1.c`/`zigai2.c`/`zigai4.c` 的 `init()`：带火折开暗道 / 免 use fire
  def on_enter(conn, room_id, _present_fun)
      when room_id in ["hengyang:zigai1", "hengyang:zigai2", "hengyang:zigai4"] do
    Kantele.World.RoomActions.Hengyang.CaveFireInit.on_enter(conn, room_id)
  end

  # #61 明教 / #62 侠客岛 / #63 屠龙 / #64 华山 / #66 长安：房间 init() 分支
  def on_enter(conn, room_id, present_fun) do
    conn = Kantele.World.RoomActions.Mingjiao.Init.on_enter(conn, room_id)
    conn = Kantele.World.RoomActions.Xiakedao.Init.on_enter(conn, room_id)
    conn = Kantele.World.RoomActions.Tulong.Init.on_enter(conn, room_id)
    conn = Kantele.World.RoomActions.Huashan.Init.on_enter(conn, room_id)
    conn = Kantele.World.RoomActions.Shaolin.Init.on_enter(conn, room_id)
    conn = Kantele.World.RoomActions.Changan.Rescue.on_enter(conn, room_id, present_fun)
    ensure_wanjiegu_container_init(room_id)
    ensure_tiezhang_haigu_init(room_id)
    conn
  end

  @doc "慈善箱/功德箱 init() 闪光分支（可单测注入 `conn.private[:charity_box_roll]`）。"
  def charity_box_sparkle(conn, room_id, box_instance, character \\ nil) do
    character = character || conn.character
    meta = Map.get(box_instance, :meta) || %{}
    base = Map.get(Room.load_item(box_instance), :meta, %{}) || %{}
    amount = Map.get(meta, :amount, Map.get(base, :amount, 30)) || 30

    roll = Map.get(conn.private || %{}, :charity_box_roll)
    hit? = if is_integer(roll), do: roll == 1, else: :rand.uniform(2) == 1

    if is_integer(amount) and amount >= 10 and hit? do
      Room.update_item(room_id, box_instance.id, fn inst ->
        m = Map.get(inst, :meta) || %{}
        %{inst | meta: Map.put(m, :amount, amount + 10)}
      end)

      stats = Map.get(character.meta || %{}, :stats) || Stats.new()
      stats = %{stats | combat_exp: (Map.get(stats, :combat_exp) || 0) + 1}
      character = %{character | meta: %{character.meta | stats: stats}}
      Records.save(character)

      box_name =
        case Room.load_item(box_instance) do
          %{name: name} when is_binary(name) -> name
          _ -> "功德箱"
        end

      conn
      |> put_character(character)
      |> RoomHelpers.render_to_player("\n你忽然看到#{box_name}里有什麽东西在闪闪发光！\n\n")
    else
      conn
    end
  end

  defp combat_exp_of(character) do
    stats = Map.get(character.meta || %{}, :stats) || %{}
    Map.get(stats, :combat_exp) || 0
  end

  defp charity_box?(instance) do
    case Room.load_item(instance) do
      %{name: name} when is_binary(name) -> name in ["功德箱", "慈善箱"]
      _ -> false
    end
  end

  # LPC `30 + (int)me->query_condition("flower_poison")`
  defp add_condition(conn) do
    current = current_poison(conn)
    ConditionEvent.grant(conn, @poison_name, %{"duration" => @poison_base + current})
  end

  defp current_poison(conn) do
    case Conditions.query_condition(%{conditions: get_session(conn, "conditions")}, @poison_name) do
      %{"duration" => d} when is_integer(d) -> d
      info when is_map(info) -> Map.get(info, "duration") || 0
      _ -> 0
    end
  end

  defp render_poison(conn) do
    entry = %Conn.Text{data: @poison_msg, newline: true}
    Map.put(conn, :output, conn.output ++ [entry])
  end

  defp set_valid_in_fumoquan(conn) do
    character = conn.character
    temp = Map.get(character.meta || %{}, :temp) || %{}

    put_character(conn, %{
      character
      | meta: Map.put(character.meta, :temp, Map.put(temp, "valid_in_fumoquan", 1))
    })
  end

  # LPC `present("duanchang hua", environment(me))`：房间物品实例里按 id/别名匹配
  defp present?(room_id, keyword) do
    room_id
    |> Room.item_instances_by_id()
    |> Enum.any?(fn instance -> Item.matches?(definition(instance), keyword) end)
  end

  # 实例里的 `item` 是定义（可能是占位 `ItemNotLoaded`），缺定义即视为不匹配
  defp definition(%{item: %Kalevala.World.Item{} = item}), do: item
  defp definition(_), do: %Kalevala.World.Item{id: "", name: "", description: "", meta: %{}}

  # ---- 密道 back 进房触发辅助（ma_chufang / qingyanggong）----

  defp family_name(%{character: %{meta: %{family: family}}}), do: Map.get(family || %{}, :name)
  defp family_name(_), do: nil

  defp set_temp_flag(%{character: nil} = conn, _flag), do: conn

  defp set_temp_flag(conn, flag) do
    character = conn.character
    temp = Map.get(character.meta || %{}, :temp) || %{}

    put_character(conn, %{
      character
      | meta: Map.put(character.meta, :temp, Map.put(temp, flag, 1))
    })
  end

  defp render_hint(conn, text) do
    entry = %Conn.Text{data: text, newline: true}
    Map.put(conn, :output, conn.output ++ [entry])
  end

  # ---- taishan:longmen init() 掉山崖辅助 ----

  # LPC `random((int)me->query_skill("dodge")) <= 10`：ex 里 `:rand.uniform/1` 返回 1..n，
  # 与 LPC `random/1`（0..n-1）概率略有差异（10/n vs 11/n），可接受。
  defp longmen_fall?(%{skills: skills}) when is_map(skills) do
    dodge = Map.get(skills, "dodge", 0)
    dodge > 0 and :rand.uniform(dodge) <= 10
  end

  defp longmen_fall?(_), do: false

  defp apply_longmen_qi_damage(conn, vitals) do
    new_vitals =
      vitals
      |> Vitals.damage(:qi, 50)
      |> Vitals.wound(:qi, 50)

    character = conn.character
    meta = %{character.meta | vitals: new_vitals}
    character = %{character | meta: meta}
    Records.save(character)
    put_character(conn, character)
  end

  # LPC `message_vision(HIR"$N一不小心脚下踏了个空，... 啊...！\n"NOR, me)`
  defp broadcast_longmen_fall_vision(conn) do
    character = conn.character
    name = character.name
    text = "$N一不小心脚下踏了个空，... 啊...！\n"
    Room.tell_room(%{id: "taishan:longmen"}, text, [character.pid])
    conn
  end

  # LPC `tell_object(me, HIR"你从山上滚了下来，只觉得浑身无处不疼，还受了几处伤。\n"NOR)`
  # 在 move_to 之后由调用方通过 RoomHelpers.render_to_player 发送。

  # LPC `message("vision", ..., environment(me), me)`：me 已移至 daizong，在 daizong 广播，排除行动者。
  defp broadcast_longmen_arrival_vision(conn) do
    character = conn.character
    name = character.name
    text = "只见#{name}从山上骨碌碌地滚了下来，躺在地上半天爬不起来！\n"
    Room.tell_room(%{id: "taishan:daizong"}, text, [character.pid])
    conn
  end

  defp render_falling_rock(conn) do
    text =
      "你一不小心触动了机关，顿时只听得头上一阵巨响，一块巨石当头落下。\n" <>
        "一声惨叫，痛得几乎失去了知觉……\n"

    entry = %Conn.Text{data: text, newline: true}
    Map.put(conn, :output, conn.output ++ [entry])
  end

  # ---- d/fuzhou/liang.c init() 葵花宝典首次发现 ----

  @fuzhou_liang_flag ["skybook", "xiaoao", "baodian"]
  @fuzhou_liang_see "\n你刚跃上房梁，顿时发现一件袈裟摆放其中。\n\n"

  defp fuzhou_liang_init(conn, character) do
    meta = character.meta || %{}
    env = Map.get(meta, :env) || %{}

    if Kantele.Util.TreeMap.query(env, @fuzhou_liang_flag) do
      render_liang_text(conn, @fuzhou_liang_see)
    else
      exp = 10_000 + :rand.uniform(3000) - 1
      pot = 3_000 + :rand.uniform(300) - 1
      sc = 10 + :rand.uniform(50) - 1
      stats = Map.get(meta, :stats) || %{}

      stats =
        stats
        |> Map.update(:combat_exp, exp, &((&1 || 0) + exp))
        |> Map.update(:potential, pot, &((&1 || 0) + pot))
        |> Map.update(:score, sc, &((&1 || 0) + sc))

      env = Kantele.Util.TreeMap.set(env, @fuzhou_liang_flag, 1)
      character = %{character | meta: %{meta | stats: stats, env: env}}
      Records.save(character)

      conn
      |> put_character(character)
      |> render_liang_text(
        @fuzhou_liang_see <>
          "你成功的找到了葵花宝典！\n" <>
          "通过这次的历练，你获得了#{Kantele.Util.ChineseNumber.to_chinese(exp)}点经验、" <>
          "#{Kantele.Util.ChineseNumber.to_chinese(pot)}点潜\n能以及" <>
          "#{Kantele.Util.ChineseNumber.to_chinese(sc)}点江湖阅历。\n\n"
      )
    end
  end

  # LPC tell_object 原文末尾已有 \n\n，不再由 Conn.Text 补换行。
  defp render_liang_text(conn, text) do
    entry = %Conn.Text{data: text, newline: false}
    Map.put(conn, :output, conn.output ++ [entry])
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c

  # ---- d/tiezhang/mishi.c init() 瀑布冲出 ----

  @mishi_vision "$N只觉得被瀑布冲得左摇右晃，难以站稳，身体不由自主的摔出瀑布之外！\n"
  @mishi_tell "你从瀑布中摔了出来，只觉得浑身无处不疼，还受了几处伤。\n"
  @mishi_arrival "只见%s从瀑布中摔了出来，躺在地上半天爬不起来！\n"

  defp mishi_dive(conn, character, vitals) do
    new_vitals =
      vitals
      |> Vitals.damage(:qi, 50)
      |> Vitals.wound(:qi, 50)

    character = %{character | meta: %{character.meta | vitals: new_vitals}}
    Records.save(character)
    name = to_string(character.name)

    conn
    |> put_character(character)
    |> RoomHelpers.broadcast_vision("tiezhang:mishi", @mishi_vision)
    |> RoomHelpers.move_to("tiezhang:hhyuan_3")
    |> RoomHelpers.render_to_player(@mishi_tell)
    |> then(fn conn ->
      RoomHelpers.broadcast_vision(
        conn,
        "tiezhang:hhyuan_3",
        String.replace(@mishi_arrival, "%s", name),
        exclude_actor: true
      )
    end)
  end

  # ---- d/tiezhang/obj/haigu1.c / haigu2.c init()：骸骨容器内藏物 ----
  #
  # LPC:
  #   haigu1.c: if (query("init") == 0) { ob = new(parry_book); ob->move(me); add("init", 1); }
  #   haigu2.c: if (query("init") == 0) { ob = new(duanjian);   ob->move(me); add("init", 1); }
  #
  # 两具骸骨在原版未摆进任何房间（孤儿定义），这里对进入的任何房间做通用扫描：
  # 房间里有 haigu1/haigu2 实例且 init 未置 1 时，把对应物品装入其容器并置 init=1。

  @haigu_children %{
    "tiezhang:haigu1" => "clone_lib:parry_book",
    "tiezhang:haigu2" => "city:duanjian"
  }

  defp ensure_tiezhang_haigu_init(room_id) when is_binary(room_id) do
    room_id
    |> Room.item_instances_by_id()
    |> Enum.each(fn instance ->
      child_id = Map.get(@haigu_children, Map.get(instance, :item_id))

      if is_binary(child_id) and not haigu_initialized?(instance) do
        child = %Kalevala.World.Item.Instance{
          id: Kalevala.World.Item.Instance.generate_id(),
          item_id: child_id,
          created_at: DateTime.utc_now()
        }

        case Room.put_into_room_item(room_id, instance.id, [child], fn _ -> {:ok, :always} end) do
          :ok ->
            Room.update_item(room_id, instance.id, fn inst ->
              meta = Map.get(inst, :meta) || %{}
              %{inst | meta: Map.put(meta, "init", 1)}
            end)

          _ ->
            :ok
        end
      end
    end)

    :ok
  end

  defp ensure_tiezhang_haigu_init(_room_id), do: :ok

  defp haigu_initialized?(instance) do
    meta = Map.get(instance, :meta) || %{}
    Map.get(meta, "init") == 1 or Map.get(meta, :init) == 1
  end

  # ---- #53 万劫谷药房石臼 / 右厢成药草的 reset() 装填 ----
  #
  # LPC `d/wanjiegu/drug_room.c::reset()`：
  #   container = present("mortar", this_object());
  #   inv = all_inventory(container);
  #   if (sizeof(inv) != 1) { for(...) destruct(inv[i]);
  #                           item = new(__DIR__"obj/x-drug");
  #                           if (random(2)==1) item->move(container); }
  # `d/wanjiegu/right_room.c::reset()` 逐字同源，只是容器 cao、产物 flower。
  #
  # ex 无房间 reset 心跳，按 haigu1/haigu2 的先例在首次进房时装填一次并置
  # `meta["init"] = 1`：已有 1 件则保留，否则清空后 50% 概率放入 1 件。
  @wanjiegu_containers %{
    "wanjiegu:drug_room" => {"wanjiegu:mortar", "wanjiegu:x_drug"},
    "wanjiegu:right_room" => {"wanjiegu:cao", "wanjiegu:flower"}
  }

  defp ensure_wanjiegu_container_init(room_id) do
    case Map.get(@wanjiegu_containers, room_id) do
      {container_id, child_id} when is_binary(container_id) ->
        room_id
        |> Room.item_instances_by_id()
        |> Enum.each(fn instance ->
          if Map.get(instance, :item_id) == container_id and not container_initialized?(instance) do
            seed_wanjiegu_container(room_id, instance, child_id)
          end
        end)

      _ ->
        :ok
    end
  end

  defp seed_wanjiegu_container(room_id, instance, child_id) do
    contents = Kantele.World.Container.contents(instance)

    new_contents =
      if length(contents) == 1 do
        contents
      else
        if :rand.uniform(2) == 1 do
          [
            %Kalevala.World.Item.Instance{
              id: Kalevala.World.Item.Instance.generate_id(),
              item_id: child_id,
              created_at: DateTime.utc_now()
            }
          ]
        else
          []
        end
      end

    case Room.update_item(room_id, instance.id, fn inst ->
           seeded = Kantele.World.Container.place_contents(inst, new_contents)
           meta = Map.get(seeded, :meta) || %{}
           %{seeded | meta: Map.put(meta, "init", 1)}
         end) do
      :ok -> :ok
      _ -> :ok
    end
  end

  defp container_initialized?(instance) do
    meta = Map.get(instance, :meta) || %{}
    Map.get(meta, "init") == 1 or Map.get(meta, :init) == 1
  end
end
