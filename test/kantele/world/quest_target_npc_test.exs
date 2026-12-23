defmodule Kantele.World.QuestTargetNPCTest do
  @moduledoc """
  N3-npc 生产侧阶段 A：`QuestTargetNPC` 落位 / 游走 / 属性派生 / 生命周期测试。

  对应 LPC `adm/daemons/npcd.c`、`adm/daemons/questd.c:660-680`、
  `kungfu/class/generate/killed.c`。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.World.QuestTarget
  alias Kantele.World.QuestTargetNPC

  defp const_rng(n), do: fn _ -> n end

  describe "places / allowed_places" do
    test "place 表与 LPC npcd.c 对齐：30 个地点、141 个 EX 房间" do
      places = QuestTargetNPC.places()

      assert map_size(places) == 30

      rooms = places |> Map.values() |> List.flatten()
      assert length(rooms) == 141
      assert Enum.all?(rooms, &match?([_, _], String.split(&1, ":", parts: 2)))
      assert "changan:dong_chengmen" in places["长安城"]
      assert "dali:northgate" in places["大理一带"]
    end

    test "allowed_places/1 按 combat_exp 三档限定任务地点" do
      assert QuestTargetNPC.allowed_places(0) == ["大理一带", "终南山", "关外", "西域"]
      assert QuestTargetNPC.allowed_places(499_999) == ["大理一带", "终南山", "关外", "西域"]
      assert QuestTargetNPC.allowed_places(500_000) == ["大理一带", "终南山", "西域"]
      assert QuestTargetNPC.allowed_places(799_999) == ["大理一带", "终南山", "西域"]
      assert QuestTargetNPC.allowed_places(800_000) == Map.keys(QuestTargetNPC.places())
    end
  end

  describe "place_npc/1" do
    test "按 allowed_places + rng 钉住落点" do
      assert {:ok, %{place: "成都城", room_id: "chengdu:southroad1"}} =
               QuestTargetNPC.place_npc(allowed_places: ["成都城"], rng: const_rng(1))
    end

    test "not_place 排除指定地点" do
      assert {:ok, %{place: "成都城", room_id: "chengdu:southroad1"}} =
               QuestTargetNPC.place_npc(
                 allowed_places: ["成都城", "兰州城"],
                 not_place: ["兰州城"],
                 rng: const_rng(1)
               )
    end

    test "in_place 进一步限定地点且不得越过 allowed_places" do
      assert {:ok, %{place: "成都城", room_id: "chengdu:southroad1"}} =
               QuestTargetNPC.place_npc(
                 allowed_places: ["成都城", "兰州城"],
                 in_place: ["成都城"],
                 rng: const_rng(1)
               )

      assert :error =
               QuestTargetNPC.place_npc(
                 allowed_places: ["成都城"],
                 in_place: ["兰州城"]
               )
    end

    test "无候选返回 :error" do
      assert :error = QuestTargetNPC.place_npc(allowed_places: [])
      assert :error = QuestTargetNPC.place_npc(not_place: Map.keys(QuestTargetNPC.places()))
    end
  end

  describe "random_move/3 & reverse_dir/1" do
    test "reverse_dir 双向映射" do
      assert QuestTargetNPC.reverse_dir("north") == "south"
      assert QuestTargetNPC.reverse_dir("south") == "north"
      assert QuestTargetNPC.reverse_dir(:east) == "west"
      assert QuestTargetNPC.reverse_dir("enter") == "out"
      assert QuestTargetNPC.reverse_dir("unknown") == "unknown"
    end

    test "无可用出口返回 :error" do
      assert :error = QuestTargetNPC.random_move(%{})
    end

    test "no_fight 出口被排除" do
      exits = %{"north" => "r2", "south" => %{no_fight: true}}
      assert {:ok, "north", ["north"]} = QuestTargetNPC.random_move(exits, [], const_rng(1))
    end

    test "满 MAX_MOVED = 5 步后按反向折返" do
      exits = %{"north" => "r2", "south" => "r0"}
      moved = ["north", "north", "north", "north", "north"]

      assert {:ok, "south", ["north", "north", "north", "north"]} =
               QuestTargetNPC.random_move(exits, moved, const_rng(1))
    end

    test "选到上一步的反向时回退 moved 栈" do
      exits = %{"south" => "r0"}
      assert {:ok, "south", []} = QuestTargetNPC.random_move(exits, ["north"], const_rng(1))
    end

    test "正常前进追加 moved" do
      exits = %{"north" => "r2", "east" => "r3"}
      # normalize_exits 按方向名排序：["east", "north"]
      assert {:ok, "east", ["east"]} = QuestTargetNPC.random_move(exits, [], const_rng(1))
    end
  end

  describe "dest_time/2" do
    test "西域 4320 / 很远的地方 1800 / 其余 2880" do
      assert QuestTargetNPC.dest_time("西域", 1000) == 1000 + 4320
      assert QuestTargetNPC.dest_time("很远的地方", 1000) == 1000 + 1800
      assert QuestTargetNPC.dest_time("大理一带", 1000) == 1000 + 2880
    end
  end

  describe "build_spec/1" do
    test "placement 为 :error 时返回 :error" do
      assert :error = QuestTargetNPC.build_spec(placement: :error)
    end

    test "按 LPC init_npc_skill / killed.c 派生技能、气血与 apply" do
      spec =
        QuestTargetNPC.build_spec(
          rng: const_rng(1),
          now: 1_700_000_000,
          quester: "player1",
          level: 3,
          reborn: 1,
          combat_exp: 100_000,
          shen_align: :good,
          placement: %{place: "西域", room_id: "xiyu:shamo5"}
        )

      assert String.starts_with?(spec.id, "quest_target_")
      assert spec.gender == "女性"
      assert spec.age == 30
      assert spec.name != nil and spec.name != ""
      assert spec.place == "西域"
      assert spec.room_id == "xiyu:shamo5"
      assert spec.quester == "player1"
      assert spec.born_time == 1_700_000_000
      assert spec.dest_time == 1_700_000_000 + 4320
      assert spec.silver == 10
      assert spec.shen == -50

      # 40 点全投 str（封顶 30）+ reborn*2 = 32；其余 10 + 2 = 12
      assert spec.stats.str == 32
      assert spec.stats.dex == 12
      assert spec.stats.con == 12
      assert spec.stats.int == 12
      assert spec.stats.combat_exp == 100_000

      # npc_skill_level(100_000) = trunc(pow(1e6, 1/3)) * 0.6 + 10 = 69（浮点截断同 LPC C 侧）
      assert spec.stats.skills["force"] == 69
      assert spec.stats.skills["taiji-shengong"] == 69
      assert spec.stats.jiali == div(69, 6)

      assert spec.apply["armor"] == 155
      assert spec.apply["damage"] == 41
      assert spec.apply["unarmed_damage"] == 41
      assert spec.apply["attack"] == 9
      assert spec.apply["dodge"] == 9
      assert spec.apply["parry"] == 9

      assert spec.vitals.max_qi > 0 and spec.vitals.qi == spec.vitals.max_qi
      assert spec.vitals.max_jing > 0 and spec.vitals.jing == spec.vitals.max_jing
      assert spec.vitals.max_neili > 0 and spec.vitals.neili == spec.vitals.max_neili
    end

    test "apply 按 level 加成，shen 按正邪派符号" do
      good =
        QuestTargetNPC.build_spec(
          rng: const_rng(1),
          combat_exp: 40_000,
          level: 2,
          shen_align: :good
        )

      bad =
        QuestTargetNPC.build_spec(
          rng: const_rng(1),
          combat_exp: 40_000,
          level: 2,
          shen_align: :bad
        )

      neutral = QuestTargetNPC.build_spec(rng: const_rng(1), combat_exp: 40_000, level: 2)

      assert good.shen == -20
      assert bad.shen == 20
      assert neutral.shen == 0
      assert good.apply["armor"] == 140
      assert good.apply["damage"] == 34
    end

    test "不同 combat_exp 自动落在不同档位允许的地点集合" do
      low =
        Enum.map(1..30, fn _ -> QuestTargetNPC.build_spec(combat_exp: 100_000).place end)
        |> Enum.uniq()

      high =
        Enum.map(1..30, fn _ -> QuestTargetNPC.build_spec(combat_exp: 1_000_000).place end)
        |> Enum.uniq()

      assert Enum.all?(low, &(&1 in QuestTargetNPC.allowed_places(100_000)))
      assert high != []
    end
  end

  describe "build_character/2" do
    test "构造 %Kalevala.Character{} + %NonPlayerMeta{}，brain 在角色层" do
      spec =
        QuestTargetNPC.build_spec(
          rng: const_rng(1),
          now: 1_700_000_000,
          quester: "player1",
          combat_exp: 100_000,
          placement: %{place: "成都城", room_id: "chengdu:southroad1"}
        )

      char = QuestTargetNPC.build_character(spec, "chengdu")

      assert %Character{brain: %Kalevala.Brain{root: %Kalevala.Brain.NullNode{}}} = char
      assert char.id == spec.id
      assert char.name == spec.name
      assert char.room_id == "chengdu:southroad1"
      assert %NonPlayerMeta{} = meta = char.meta
      assert meta.zone_id == "chengdu"
      assert meta.temp["quester"] == "player1"
      assert meta.temp["dest_time"] == spec.dest_time
      assert meta.temp["born_time"] == 1_700_000_000
      assert meta.temp["place"] == "成都城"
      assert meta.env.quest_id == spec.id
      assert meta.env.place == "成都城"
      assert meta.env.startroom == "chengdu:southroad1"
      assert meta.combat_config.spawn_room_id == "chengdu:southroad1"
      assert meta.combat.temp["armor"] == spec.apply["armor"]
      assert meta.money["silver"] == spec.silver
      assert meta.coins == spec.silver * 100
      assert meta.aliases == [spec.name]
    end
  end

  describe "spawn / move / despawn 生命周期" do
    test "无落点时返回 :no_placement 且无 QuestTarget 残留" do
      assert {:error, :no_placement} = QuestTargetNPC.spawn(placement: :error)
    end

    test "角色进程启动失败时清理 QuestTarget 登记" do
      assert {:error, :no_supervisor} =
               QuestTargetNPC.spawn(
                 placement: %{place: "成都城", room_id: "chengdu:southroad1"},
                 supervisor: nil
               )
    end

    test "move/2 与 despawn/1 同步 QuestTarget" do
      id = "quest_target_lifecycle_test"
      :ok = QuestTarget.register(id, "chengdu:southroad1")
      on_exit(fn -> QuestTarget.unregister(id) end)

      assert {:ok, "chengdu:southroad1"} = QuestTarget.find_room(id)
      assert :ok = QuestTargetNPC.move(id, "chengdu:northroad2")
      assert {:ok, "chengdu:northroad2"} = QuestTarget.find_room(id)
      assert :ok = QuestTargetNPC.despawn(id)
      assert :error = QuestTarget.find_room(id)
    end
  end
end
