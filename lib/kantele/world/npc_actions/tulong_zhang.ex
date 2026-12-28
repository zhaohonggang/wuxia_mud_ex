defmodule Kantele.World.NpcActions.TulongZhang do
  @moduledoc """
  张翠山 `do_get` → `begin` → `biwu*` → `shu` → `end` → `storm*` → `arrive`
  王盘山夺刀剧情链（`d/tulong/tulong/npc/zhang.c`，`#63`）。

  由 `Kantele.World.NpcActions.Bi` 在四关（常金鹏/元广波/麦鲸/过三拳）全部
  倒下后的 `get <x> from ding` 路径调用 `get_from_ding/3`；LPC 守卫为
  `present("mai jing") || present("guo sanquan")` 时不处理。

  ## 进程边界

  LPC 整条链跑在张翠山 NPC 进程，本引擎里用 `Process.send_after` +
  `trap/effect` 按顺序把文案/状态副作用投回玩家进程：
  - 房间 `tulong:huichang` / `tulong:huichang_back` 的 `ding` 容器内的
    `tulong:tulongdao` 由 `{:consume_container_item, ...}` 移除，
    同时 `{:give_item, "tulong:tulongdao"}` 发给玩家；
  - 一次性奖励门 `guan/王盘扬刀威名扬` 用 `{:grant_once, ...}` 表达；
  - 张翠山 / 殷素素随玩家上船并随后在 `boat3` 下船的 NPC 位移无法由玩家
    进程驱动，属已知差异（不影响玩家拿到屠龙宝刀与抵达 `tulong:boat3`）。
  """

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Tulong.Schedule

  @huichang "tulong:huichang"
  @huichang_back "tulong:huichang_back"
  @boat "tulong:boat"
  @boat3 "tulong:boat3"
  @mark "guan/王盘扬刀威名扬"

  @say_begin "张翠山说道：阁下武功高强，就请持此屠龙刀去，却请饶了岛上一干人的性命。"
  @begin_vision1 "$N说道：敢问阁下是谁，凭什么对我发号施令，我们先来比试比试。\n"
  @begin_vision2 "$N说道：兵刃、拳脚、内功、暗器、轻功、水功，随便哪一桩，由你自己挑，我都奉陪。\n"
  @biwu_say "张翠山说道：我不是跟你比兵刃，只是比写几个字。"
  @biwu_vision "\n张翠山说着缓步走到左首山峰前一堵大石壁前，吸一口气，猛地里双脚一撑，提身而起。\n"
  @biwu2_visions [
    "\n张翠山身形纵起丈余，跟着使出“梯云纵”绝技，右脚在山壁一撑，一借力，又纵起两丈。\n",
    "\n手中判官笔看准石面，嗤嗤嗤几声，已写了一个“武”字。\n",
    "\n张翠山一个字写完，身子便要落下，突然左手挥出，银钩在握，倏地一翻，钩住了石壁的缝隙。\n",
    "\n利用缝隙支住身子的重量，右手跟着又写了个“林”字。\n"
  ]
  @biwu3_visions [
    "\n张翠山两个字写罢，跟着又写“至”字，“尊”字。越写越快，但见石屑纷纷而下。\n",
    "\n字迹或如灵蛇盘腾，或如猛兽屹立，须臾间二十四字一齐写毕。\n\n",
    "\n这一番石壁刻书，当真如李白诗云：\n\n",
    "\n            飘风骤雨惊飒飒，落花飞雪何茫茫。\n\n",
    "\n            起来向壁不停手，一行数字大如斗。\n\n",
    "\n            恍恍如闻鬼神惊，时时只见龙蛇走。\n\n",
    "\n            左盘右蹙如惊雷，状同楚汉相攻战。\n\n",
    "\n张翠山写到“锋”字的最后一笔，银钩在石壁上一撑，翻身落地，轻轻巧巧的落在殷素素身旁。\n",
    "\n$N凝视着石壁上那三行大字，良久良久，没有作声。\n"
  ]
  @shu_visions [
    "\n$N终于叹了一口气，说道：“我写不出，是我输了。”\n",
    "\n$N说道：“请问阁下有何吩咐？”\n"
  ]
  @end_effects [
    {:vision, "张翠山说道：既是我胜了，就请饶了一干人的性命。"},
    {:vision, "张翠山说道：走吧"},
    {:delete_temp, "biwu"},
    {:consume_container_item, nil, "tulong:ding", "tulong:tulongdao"},
    {:give_item, "tulong:tulongdao"},
    {:grant_once, @mark,
     [
       {:add, :combat_exp, 20_000},
       {:add, :potential, 500},
       {:add, :weiwang, 10_000},
       {:add, :score, 5_000}
     ]},
    {:text, "\n你得到了屠龙宝刀！\n\n"},
    {:vision, "\n$N等三人上船，扬帆而去。\n"},
    {:force_move_if_in, nil, @boat, ""}
  ]
  @storm_visions [
    "\n突然之间，张翠山身子一侧，滚了几个转身，只听得疾风呼啸，\n波浪轰击之声，似乎千百个巨浪同时袭到。\n",
    "\n脚底下舱板斗然间向左侧去，船中的海水又向外倒泻，\n但听得狂风呼啸，身周尽是海水。\n",
    "\n天上乌云慢慢散开，露出星夜之光。\n",
    "\n船慢慢地向东向北飘流。\n"
  ]
  @arrive_effects [
    {:vision, "\n只见正北方一条大船向这方驶来，看来回到中原了。\n"},
    {:vision, "张翠山抱拳说道：咱们就此别过，后会有期。\n"},
    {:force_move_if_in, @boat, @boat3, ""}
  ]

  @doc "按 LPC 关卡守卫在 `get <x> from ding` 中接手张翠山剧情；未命中返回 `:not_handled`。"
  def get_from_ding(conn, room_id, trailing) do
    char = Helpers.current(conn)

    with {_what, "ding"} <- parse_from(trailing),
         false <- guard_active?(room_id) do
      if truthy?(PlayerMeta.get_temp(char.meta, "biwu")) do
        Helpers.render_to_player(conn, "正在和别人比试呢！急什么急！\n")
      else
        start(conn, char, room_id)
      end
    else
      _ -> :not_handled
    end
  end

  defp start(conn, char, room_id) do
    char = %{
      char
      | meta:
          char.meta
          |> PlayerMeta.put_temp("biwu", 1)
          |> PlayerMeta.put_temp("bizhang", 1)
    }

    Records.save(char)

    conn =
      conn
      |> put_character(char)
      |> Helpers.broadcast_vision(room_id, @say_begin)
      |> Helpers.broadcast_vision(room_id, @begin_vision1)
      |> Helpers.broadcast_vision(room_id, @begin_vision2)

    schedule_chain(char.pid, room_id)
    conn
  end

  defp schedule_chain(pid, room_id) do
    ding_room = if room_id == @huichang_back, do: @huichang_back, else: @huichang

    # biwu (3s)
    Schedule.send_effects(pid, [{:vision, @biwu_say}, {:vision, @biwu_vision}], 3_000)

    # biwu2 (11s)
    Schedule.send_effects(pid, Enum.map(@biwu2_visions, &{:vision, &1}), 11_000)

    # biwu3 (19s)
    Schedule.send_effects(pid, Enum.map(@biwu3_visions, &{:vision, &1}), 19_000)

    # shu (23s)
    Schedule.send_effects(
      pid,
      Enum.map(@shu_visions, &{:vision, &1}) ++
        [{:delete_temp, "bizhang"}, {:set_temp, "shu", 1}],
      23_000
    )

    # end (28s)
    end_effects =
      Enum.map(@end_effects, fn
        {:consume_container_item, nil, container, child} ->
          {:consume_container_item, ding_room, container, child}

        {:force_move_if_in, nil, dest, text} ->
          {:force_move_if_in, ding_room, dest, text}

        other ->
          other
      end)

    Schedule.send_effects(pid, end_effects, 28_000)

    # storm (28s + random(30)) 及 arrive
    storm_base = 28_000 + :rand.uniform(30) * 1_000

    drift = {:vision, Enum.at(@storm_visions, 3)}

    Schedule.send_effects(
      pid,
      Enum.take(@storm_visions, 2) |> Enum.map(&{:vision, &1}),
      storm_base
    )

    Schedule.send_effects(pid, [{:vision, Enum.at(@storm_visions, 2)}], storm_base + 4_000)
    Schedule.send_effects(pid, [drift], storm_base + 8_000)
    Schedule.send_effects(pid, [drift], storm_base + 12_000)
    Schedule.send_effects(pid, [drift], storm_base + 16_000)
    Schedule.send_effects(pid, [drift], storm_base + 20_000)
    Schedule.send_effects(pid, @arrive_effects, storm_base + 24_000)
  end

  defp guard_active?(room_id) do
    room_id
    |> Room.npc_characters_by_id()
    |> List.wrap()
    |> Enum.any?(fn char ->
      aliases = get_in(char, [:meta, :aliases]) || []
      "mai jing" in aliases or "guo sanquan" in aliases
    end)
  end

  defp parse_from(trailing) when is_binary(trailing) do
    case Regex.run(~r/^\s*(.+?)\s+from\s+(\S+)\s*$/u, trailing) do
      [_, what, where] -> {String.trim(what), where}
      _ -> nil
    end
  end

  defp parse_from(_), do: nil

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(""), do: false
  defp truthy?(_), do: true
end
