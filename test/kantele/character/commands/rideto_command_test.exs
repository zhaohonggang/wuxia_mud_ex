defmodule Kantele.Character.RidetoCommandTest do
  @moduledoc """
  `rideto <地点>` 门控与顺序测试（对应 LPC cmds/usr/rideto.c）。

  重点覆盖 N3 补齐的四项真实缺口及判定顺序：
  - query_encumbrance() < 0 → "你的负荷出现故障，动弹不得。"
  - query_temp("sleeped") → "你现在正躺着呢。"
  - !present(riding->query("id"), me) → "你的坐骑不在你身边！"
  - fighting 先于 busy（LPC 91-95 行顺序）
  - killer / no_ride / maze / gaochang / letter 等门控
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Character
  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.RidetoCommand
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Character.Combat

  # 轻量级假房间 GenServer，供 Room.flag?/2 在 :global 下查找
  defmodule TestRoom do
    use GenServer

    def start_link(room_id, flags) do
      GenServer.start_link(__MODULE__, flags, name: {:global, {Kalevala.World.Room, room_id}})
    end

    def init(flags), do: {:ok, %{data: %{flags: flags}}}
  end

  @riding %{instance_id: "mount-1", item_id: "horse", name: "骏马"}

  defp player(overrides \\ []) do
    attrs =
      Keyword.get(overrides, :attributes, %{
        "carry_weight" => 10,
        "max_carry" => 100
      })

    temp = Keyword.get(overrides, :temp, %{})
    combat = Keyword.get(overrides, :combat, Combat.new())
    riding = Keyword.get(overrides, :riding, @riding)
    carrying = Keyword.get(overrides, :carrying, [%{id: "mount-1", name: "骏马"}])
    room_id = Keyword.get(overrides, :room_id, "liuxi:field")

    meta = %PlayerMeta{
      vitals: Vitals.new(),
      stats: Stats.new(),
      combat: combat,
      temp: temp,
      riding: riding,
      carrying: carrying
    }

    %Character{
      id: "rideto-test-player",
      name: "rideto-test-player",
      pid: self(),
      room_id: room_id,
      attributes: attrs,
      inventory: [],
      meta: meta
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp run_rideto(player, place \\ "beijing", conn_overrides \\ []) do
    build_conn(player)
    |> Map.merge(Map.new(conn_overrides))
    |> RidetoCommand.run(%{"place" => place})
  end

  describe "N3 补齐门控" do
    test "carry_weight < 0 → 负荷故障（先于 sleeped）" do
      player =
        player(
          attributes: %{"carry_weight" => -1, "max_carry" => 100},
          temp: %{"sleeped" => true}
        )

      assert output_text(run_rideto(player)) =~ "你的负荷出现故障，动弹不得。"
    end

    test "carry_weight > max_carry → 负荷过重" do
      player = player(attributes: %{"carry_weight" => 200, "max_carry" => 100})
      assert output_text(run_rideto(player)) =~ "你的负荷过重，动弹不得。"
    end

    test "temp.sleeped == true → 你现在正躺着呢" do
      player = player(temp: %{"sleeped" => true})
      assert output_text(run_rideto(player)) =~ "你现在正躺着呢。"
    end

    test "坐骑不在身边（riding 存在但 carrying 中无该 instance_id）" do
      player = player(carrying: [])
      assert output_text(run_rideto(player)) =~ "你的坐骑不在你身边！"
    end

    test "坐骑在身边时通过此门" do
      player = player(carrying: [%{id: "mount-1", name: "骏马"}])
      refute output_text(run_rideto(player)) =~ "你的坐骑不在你身边"
    end
  end

  describe "判定顺序与 LPC 一致" do
    test "fighting 先于 busy（LPC 91 行先于 94 行）" do
      combat = %{Combat.new() | enemies: ["some-npc"], busy: 5}
      player = player(combat: combat)
      assert output_text(run_rideto(player)) =~ "你现在正在战斗！"
    end

    test "busy 先于 has_riding" do
      player =
        player(
          riding: nil,
          attributes: %{"carry_weight" => 10, "max_carry" => 100, "doing" => "x"}
        )

      assert output_text(run_rideto(player)) =~ "你的动作还没有完成，不能移动。"
    end

    test "killer 条件（session.conditions）→ 命案在身" do
      player = player(room_id: "liuxi:field")

      assert output_text(
               run_rideto(player, "beijing", session: %{"conditions" => %{"killer" => %{}}})
             ) =~
               "你有命案在身呢"
    end

    test "killer 条件（FingerD 通缉名单）→ 命案在身" do
      player = player(room_id: "liuxi:field")
      Kantele.World.FingerD.mark_killer("rideto-test-player")
      on_exit(fn -> Kantele.World.FingerD.clear_killer("rideto-test-player") end)

      assert output_text(run_rideto(player)) =~ "你有命案在身呢"
    end

    test "携带密函（letter）→ 身上带着密函" do
      player = player(carrying: [%{id: "mount-1", name: "骏马"}, %{id: "letter", name: "密函"}])
      assert output_text(run_rideto(player)) =~ "你身上带着密函！"
    end

    test "没有坐骑 → 你还没有坐骑" do
      player = player(riding: nil)
      assert output_text(run_rideto(player)) =~ "你还没有坐骑！"
    end

    test "ghost → 等你还了阳再说吧" do
      player = player(attributes: %{"carry_weight" => 10, "max_carry" => 100, "ghost" => true})
      assert output_text(run_rideto(player)) =~ "等你还了阳再说吧。"
    end
  end

  describe "gaochang / no_ride / maze 房间门" do
    setup do
      {:ok, _} = TestRoom.start_link("gaochang:field", ["outdoors"])
      {:ok, _} = TestRoom.start_link("liuxi:no_ride_test", ["no_ride"])
      {:ok, _} = TestRoom.start_link("liuxi:maze_test", ["maze"])

      on_exit(fn ->
        :global.unregister_name({Kalevala.World.Room, "gaochang:field"})
        :global.unregister_name({Kalevala.World.Room, "liuxi:no_ride_test"})
        :global.unregister_name({Kalevala.World.Room, "liuxi:maze_test"})
      end)

      :ok
    end

    test "gaochang 户外房 → 坐骑不听指挥" do
      player = player(room_id: "gaochang:field")
      assert output_text(run_rideto(player)) =~ "你发现在这里坐骑好象不听你的指挥！"
    end

    test "no_ride 房间 → 有点古怪" do
      player = player(room_id: "liuxi:no_ride_test")
      assert output_text(run_rideto(player)) =~ "你发现这里有点古怪"
    end

    test "maze 房间 → 有点古怪" do
      player = player(room_id: "liuxi:maze_test")
      assert output_text(run_rideto(player)) =~ "你发现这里有点古怪"
    end

    test "maze 房间先于 killer（LPC 114 行先于 118 行）" do
      player = player(room_id: "liuxi:maze_test")

      assert output_text(
               run_rideto(player, "beijing", session: %{"conditions" => %{"killer" => %{}}})
             ) =~
               "你发现这里有点古怪"
    end
  end

  describe "目标地点" do
    test "无参数 → 列出地点表" do
      conn = RidetoCommand.run(build_conn(player()), %{})
      assert output_text(conn) =~ "利用坐骑到达某个地点"
      assert output_text(conn) =~ "home     : 住  房"
      assert output_text(conn) =~ "rideto family"
    end

    test "未知地点 → 这个地方无法乘坐骑去" do
      assert output_text(run_rideto(player(), "nowhere")) =~ "这个地方无法乘坐骑去。"
    end

    test "普通地点 → 传送并播报到达文案" do
      conn = run_rideto(player(), "beijing")
      assert output_text(conn) =~ "你一路马不停蹄，风尘仆仆的赶到了"
      assert Enum.any?(conn.events, &(&1.topic == Kalevala.Event.Movement))
    end
  end

  describe "特殊目标 home / family / npc（LPC 121-241 行）" do
    defp with_family(player, family) do
      %{player | meta: %{player.meta | family: family}}
    end

    defp with_stats(player, exp) do
      %{player | meta: %{player.meta | stats: %{player.meta.stats | combat_exp: exp}}}
    end

    test "home → 无私人房间系统，提示还没有住房" do
      assert output_text(run_rideto(player(), "home")) =~ "你还没有住房呢！"
    end

    test "family 无门派 → 提示还没有门派" do
      assert output_text(run_rideto(player(), "family")) =~ "你还没有门派，不能使用 rideto family 指令！"
    end

    test "family 经验不足 80 万且未转世 → 提示经验不够" do
      player = player() |> with_family(%{name: "少林派"}) |> with_stats(799_999)
      assert output_text(run_rideto(player, "family")) =~ "以你现在的经验还不够使用 rideto family 指令。"
    end

    test "family 经验达标 → 传送到门派任务使房间" do
      player = player() |> with_family(%{name: "少林派"}) |> with_stats(800_000)
      conn = run_rideto(player, "family")
      assert output_text(conn) =~ "你一路马不停蹄，风尘仆仆的赶到了"
      assert Enum.any?(conn.events, &(&1.topic == Kalevala.Event.Movement))
    end

    test "family 门派不支持 → 提示无法直达任务使" do
      player = player() |> with_family(%{name: "侠客盟"}) |> with_stats(800_000)
      assert output_text(run_rideto(player, "family")) =~ "你所在的门派无法使用 rideto family 直达任务使功能。"
    end

    test "family 古墓派按 master_name 分支（李莫愁 → liangong3）" do
      player = player() |> with_family(%{name: "古墓派", master_name: "李莫愁"}) |> with_stats(800_000)
      conn = run_rideto(player, "family")
      assert Enum.any?(conn.events, &(&1.topic == Kalevala.Event.Movement))
    end

    test "npc 无引踪香 → 提示缺少神魂引踪香" do
      assert output_text(run_rideto(player(), "npc")) =~ "缺少神魂引踪香，你无法追踪任务目标。"
    end

    test "npc 持引踪香但无 quest[id] → 你没有任务在身 + 坐骑迷茫（LPC yinzongxiang.c:36 + rideto.c:244）" do
      player = %{player() | inventory: [%{item_id: "clone_lib:yinzongxiang"}]}
      text = output_text(run_rideto(player, "npc"))
      assert text =~ "你没有任务在身，折腾个啥。"
      assert text =~ "你的坐骑变得迷茫起来，不知道要去哪儿...。"
    end

    test "npc 持引踪香 + quest[id] 但目标已消失 → 目标无影无踪 + 坐骑迷茫" do
      player =
        %{player() | inventory: [%{item_id: "clone_lib:yinzongxiang"}]}
        |> with_quest_id("gone-npc-999")

      text = output_text(run_rideto(player, "npc"))
      assert text =~ "你的任务目标早就无影无踪了，还是想想其它办法吧。"
      assert text =~ "你的坐骑变得迷茫起来，不知道要去哪儿...。"
    end

    test "npc 命中目标 → 引踪香燃烧文案 + 消耗香 + 传送到目标房间" do
      Kantele.World.QuestTarget.register("target-npc-1", "dali:center")
      on_exit(fn -> Kantele.World.QuestTarget.unregister("target-npc-1") end)

      player =
        %{player() | inventory: [%{item_id: "clone_lib:yinzongxiang"}]}
        |> with_quest_id("target-npc-1")

      conn = run_rideto(player, "npc")
      text = output_text(conn)

      assert text =~ "线香顶端突然亮起一点银光"
      assert text =~ "借助师门任务的因果之力"
      assert text =~ "神魂引踪香燃烧殆尽，化作一缕青烟"
      assert text =~ "你一路马不停蹄，风尘仆仆的赶到了"
      assert Enum.any?(conn.events, &(&1.topic == Kalevala.Event.Movement))

      # destruct(this_object())：引踪香从背包消失
      updated = conn.private.update_character || conn.character
      refute Enum.any?(updated.inventory, &(&1.item_id == "clone_lib:yinzongxiang"))
    end

    test "npc 目标移动后按最新房间定位（QuestTarget.move/2）" do
      Kantele.World.QuestTarget.register("target-npc-2", "dali:center")
      Kantele.World.QuestTarget.move("target-npc-2", "chengdu:guangchang")
      on_exit(fn -> Kantele.World.QuestTarget.unregister("target-npc-2") end)

      assert {:ok, "chengdu:guangchang"} = Kantele.World.QuestTarget.find_room("target-npc-2")

      player =
        %{player() | inventory: [%{item_id: "clone_lib:yinzongxiang"}]}
        |> with_quest_id("target-npc-2")

      conn = run_rideto(player, "npc")

      assert Enum.any?(conn.events, fn event ->
               event.topic == Kalevala.Event.Movement and event.data.direction == :to and
                 event.data.room_id == "chengdu:guangchang"
             end)
    end

    test "npc 目标注销后视为无影无踪（QuestTarget.unregister/1）" do
      Kantele.World.QuestTarget.register("target-npc-3", "dali:center")
      Kantele.World.QuestTarget.unregister("target-npc-3")

      player =
        %{player() | inventory: [%{item_id: "clone_lib:yinzongxiang"}]}
        |> with_quest_id("target-npc-3")

      assert output_text(run_rideto(player, "npc")) =~ "你的任务目标早就无影无踪了"
    end
  end

  defp with_quest_id(player, quest_id) do
    env = Map.get(player.meta, :env, %{}) || %{}
    env = Kantele.Util.TreeMap.set(env, [:quest, :id], quest_id)
    %{player | meta: %{player.meta | env: env}}
  end
end
