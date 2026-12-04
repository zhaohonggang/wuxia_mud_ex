defmodule Kantele.Combat.SkillsB3PriorityBatch3Test do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Skills.TaijiJian
  alias Kantele.Combat.Skills.Performs.TaijiJian.{Jia, Zhenwu}

  @room "wudang:test"

  defp weapon(name, skill_type), do: %{name: name, skill_type: skill_type}

  defp combat_with(weapon, busy \\ 0) do
    %{Combat.new() | equipped: %{weapon: weapon}, busy: busy}
  end

  defp character(opts) do
    stats =
      struct(
        Stats.new(),
        Keyword.take(opts, [:skills, :mapped, :performs, :combat_exp, :shen])
      )

    vitals = %{Vitals.new() | neili: Keyword.get(opts, :neili, 1000), max_neili: 5000}

    meta = %PlayerMeta{
      vitals: vitals,
      stats: stats,
      combat: Keyword.get(opts, :combat, Combat.new())
    }

    meta =
      case Keyword.get(opts, :shen_type) do
        nil -> meta
        shen_type -> Map.put(meta, :shen_type, shen_type)
      end

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: self(),
      room_id: @room,
      meta: meta
    }
  end

  defp target(opts) do
    character(
      Keyword.merge(
        [
          id: "mob-1",
          name: "对手",
          skills: %{"parry" => Keyword.get(opts, :parry, 0)},
          combat: Keyword.get(opts, :combat, Combat.new())
        ],
        opts
      )
    )
  end

  defp with_enemy(character, enemy) do
    combat = %{character.meta.combat | enemies: [enemy]}
    %{character | meta: %{character.meta | combat: combat}}
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp published_text(conn) do
    conn.private.channel_changes
    |> Enum.flat_map(fn
      {:publish, _channel, %Kalevala.Event{topic: Kalevala.Event.Message, data: data}, _, _} ->
        [data.text]

      _ ->
        []
    end)
    |> Enum.join("")
  end

  describe "B3 批次 3：太极剑招式表" do
    test "31 条静态招式 + 350 级极意与 LPC 对齐" do
      actions = TaijiJian.actions()

      assert length(actions) == 31
      assert List.first(actions)["lvl"] == 0
      assert List.first(actions)["action"] =~ "蜻蜓点水"
      assert List.last(actions)["lvl"] == 250
      assert List.last(actions)["action"] =~ "拨云瞻日"
    end
  end

  describe "B3 批次 3：驾字诀" do
    test "持剑对持械目标施展：广播双方兵器名并投递目标侧结算数据" do
      enemy = target(combat: combat_with(weapon("铁棍", "club")))

      character =
        character(
          skills: %{"taiji-jian" => 150, "sword" => 200},
          mapped: %{"sword" => "taiji-jian"},
          performs: MapSet.new(["taiji-jian/jia"]),
          combat: combat_with(weapon("长剑", "sword"))
        )
        |> with_enemy(enemy)

      conn = Jia.run(build_conn(character))

      assert published_text(conn) =~ "手中长剑"
      assert published_text(conn) =~ "铁棍"
      assert published_text(conn) =~ "似放\n出一条细丝"

      assert_receive %Kalevala.Event{
        topic: "combat/perform-incoming",
        data: %{
          perform_id: "taiji-jian/jia",
          weapon_name: "长剑",
          target_weapon_name: "铁棍",
          ap: 200,
          damage: damage
        }
      }

      assert damage >= 25 and damage <= 49
    end

    test "己方武器不是剑时按 LPC 文案拒绝" do
      enemy = target(combat: combat_with(weapon("铁棍", "club")))

      character =
        character(
          skills: %{"taiji-jian" => 150, "sword" => 200},
          mapped: %{"sword" => "taiji-jian"},
          performs: MapSet.new(["taiji-jian/jia"]),
          combat: combat_with(weapon("木棍", "club"))
        )
        |> with_enemy(enemy)

      conn = Jia.run(build_conn(character))

      assert output_text(conn) =~ "你使用的武器不对，难以施展「驾字诀」。"
      refute_received %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "目标忙乱时拒绝" do
      enemy = target(combat: combat_with(weapon("铁棍", "club"), 5))

      character =
        character(
          skills: %{"taiji-jian" => 150, "sword" => 200},
          mapped: %{"sword" => "taiji-jian"},
          performs: MapSet.new(["taiji-jian/jia"]),
          combat: combat_with(weapon("长剑", "sword"))
        )
        |> with_enemy(enemy)

      conn = Jia.run(build_conn(character))

      assert output_text(conn) =~ "目前正自顾不暇，放胆攻击吧。"
      refute_received %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "命中：目标掉血并忙乱，攻击方回执 80 内力 / 1 忙乱" do
      enemy =
        target(
          parry: 0,
          combat: combat_with(weapon("铁棍", "club"))
        )

      data = %{
        ap: 200,
        damage: 10,
        rng: fn _ -> 1 end,
        weapon_name: "长剑",
        target_weapon_name: "铁棍"
      }

      conn =
        Jia.resolve_incoming(
          build_conn(enemy),
          enemy,
          %{id: "a", pid: self(), name: "张三", room_id: @room},
          data
        )

      assert published_text(conn) =~ "却见对手手中铁棍被长剑缠住后不断增加重量"

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 80, busy: 1}
      }

      updated = conn.private.update_character
      assert updated.meta.vitals.qi == enemy.meta.vitals.qi - 10
      assert updated.meta.combat.busy == div(200, 30) + 2
    end

    test "落空：攻击方回执 60 内力 / 3 忙乱，目标不掉血" do
      enemy = target(parry: 10_000, combat: combat_with(weapon("铁棍", "club")))

      data = %{
        ap: 200,
        damage: 10,
        rng: fn _ -> 1 end,
        weapon_name: "长剑",
        target_weapon_name: "铁棍"
      }

      conn =
        Jia.resolve_incoming(
          build_conn(enemy),
          enemy,
          %{id: "a", pid: self(), name: "张三", room_id: @room},
          data
        )

      assert published_text(conn) =~ "方才摆脱张三的力道。"

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 60, busy: 3}
      }

      refute conn.private.update_character
    end

    test "目标已忙乱时目标侧直接回执文案，不扣攻击方内力" do
      enemy = target(combat: combat_with(weapon("铁棍", "club"), 5))

      conn =
        Jia.resolve_incoming(
          build_conn(enemy),
          enemy,
          %{id: "a", pid: self(), name: "张三", room_id: @room},
          %{ap: 200, damage: 10, rng: fn _ -> 1 end}
        )

      assert published_text(conn) =~ "目前正自顾不暇，放胆攻击吧。"
      refute_receive %Kalevala.Event{topic: "combat/perform-feedback"}, 50
    end
  end

  describe "B3 批次 3：真武除邪" do
    test "ap 叠加至多 5 门剑法，邪恶目标再 +ap/8" do
      enemy =
        target(
          parry: 0,
          shen: -1000,
          shen_type: -1,
          combat: combat_with(weapon("铁棍", "club"))
        )

      character =
        character(
          skills: %{
            "sword" => 100,
            "taiji-jian" => 200,
            "wudang-jian" => 300,
            "shenmen-jian" => 400,
            "duanjia-jian" => 50,
            "huifeng-jian" => 60,
            "blade" => 600
          },
          mapped: %{"sword" => "taiji-jian"},
          performs: MapSet.new(["taiji-jian/zhenwu"]),
          combat_exp: 1000,
          combat: combat_with(weapon("长剑", "sword"))
        )
        |> with_enemy(enemy)

      _conn = Zhenwu.run(build_conn(character))

      assert_receive %Kalevala.Event{
        topic: "combat/perform-incoming",
        data: %{perform_id: "taiji-jian/zhenwu", ap: 397, damage: damage}
      }

      assert damage >= 397 and damage <= 528
    end

    test "命中：追加精力伤害并回执 50 内力 / 2 忙乱" do
      enemy = target(parry: 0, combat: combat_with(weapon("铁棍", "club")))
      data = %{ap: 300, damage: 400, rng: fn _ -> 1 end}

      conn =
        Zhenwu.resolve_incoming(
          build_conn(enemy),
          enemy,
          %{id: "a", pid: self(), name: "张三", room_id: @room},
          data
        )

      assert published_text(conn) =~ "剑势\n忽然一变"
      assert published_text(conn) =~ "鲜血崩流，惨不忍睹"

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 50, busy: 2}
      }

      updated = conn.private.update_character
      assert updated.meta.vitals.qi == max(enemy.meta.vitals.qi - 400, 0)
      assert updated.meta.vitals.jing < enemy.meta.vitals.jing
    end

    test "落空：仍回执 50 内力 / 2 忙乱" do
      enemy = target(parry: 10_000, combat: combat_with(weapon("铁棍", "club")))
      data = %{ap: 300, damage: 400, rng: fn _ -> 1 end}

      conn =
        Zhenwu.resolve_incoming(
          build_conn(enemy),
          enemy,
          %{id: "a", pid: self(), name: "张三", room_id: @room},
          data
        )

      assert published_text(conn) =~ "镇定逾恒，全神应对自如。"

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 50, busy: 2}
      }

      refute conn.private.update_character
    end
  end
end
