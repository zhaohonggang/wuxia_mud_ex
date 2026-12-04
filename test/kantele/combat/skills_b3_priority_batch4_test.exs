defmodule Kantele.Combat.SkillsB3PriorityBatch4Test do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Skills.Performs.TaijiQuan.{Ji, Yin, Zhan, Zhen}

  @room "wudang:test"
  @perform "taiji-quan/zhen"

  defp character(opts) do
    stats =
      struct(
        Stats.new(),
        Keyword.take(opts, [:skills, :mapped, :performs, :prepared, :combat_exp])
      )

    vitals = %{
      Vitals.new()
      | neili: Keyword.get(opts, :neili, 1000),
        max_neili: Keyword.get(opts, :max_neili, 5000),
        qi: Keyword.get(opts, :qi, 1000),
        max_qi: Keyword.get(opts, :max_qi, 1000),
        jing: Keyword.get(opts, :jing, 200),
        max_jing: Keyword.get(opts, :max_jing, 1000)
    }

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: self(),
      room_id: @room,
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Keyword.get(opts, :combat, Combat.new())
      }
    }
  end

  defp enemy(opts \\ []) do
    character(
      Keyword.merge(
        [
          id: "mob-1",
          name: "对手",
          skills: %{
            "parry" => Keyword.get(opts, :parry, 0),
            "force" => Keyword.get(opts, :force, 0)
          },
          combat: Keyword.get(opts, :combat, Combat.new())
        ],
        opts
      )
    )
  end

  defp with_enemy(character, target) do
    combat = %{character.meta.combat | enemies: [target]}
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

  defp fighter(opts) do
    character(
      Keyword.merge(
        [
          skills: %{"taiji-quan" => 200, "unarmed" => 200, "force" => 200},
          mapped: %{"unarmed" => "taiji-quan"},
          prepared: %{"unarmed" => "taiji-quan"},
          performs: MapSet.new([@perform])
        ],
        opts
      )
    )
  end

  describe "B3 批次 4：震字诀" do
    test "副手持械也按空手门拒绝" do
      combat = %{Combat.new() | equipped: %{secondary_weapon: %{name: "短剑", skill_type: "sword"}}}

      character =
        fighter(combat: combat, performs: MapSet.new(["taiji-quan/zhen"]))
        |> with_enemy(enemy())

      conn = Zhen.run(build_conn(character))
      assert output_text(conn) =~ "「震字诀」只能空手施展。"
    end

    test "施展扣 50 真气 / 忙乱 3；命中按 force 结算" do
      character =
        fighter(performs: MapSet.new(["taiji-quan/zhen"])) |> with_enemy(enemy(force: 0))

      conn = Zhen.run(build_conn(character))

      assert published_text(conn) =~ "太极拳「震」字诀"
      updated = conn.private.update_character
      assert updated.meta.vitals.neili == 950
      assert updated.meta.combat.busy == 3

      assert_receive %Kalevala.Event{
        topic: "combat/perform-incoming",
        data: %{perform_id: "taiji-quan/zhen", force: 200}
      }

      target = enemy(force: 0)

      conn =
        Zhen.resolve_incoming(build_conn(target), target, %{name: "张三"}, %{
          force: 200,
          rng: fn _ -> 2 end
        })

      updated = conn.private.update_character
      assert updated.meta.vitals.qi == target.meta.vitals.qi - 101
      assert updated.meta.combat.busy == 1
      assert published_text(conn) =~ "一拳正好命中"
    end
  end

  describe "B3 批次 4：引字诀" do
    test "目标忙乱时拒绝" do
      target = enemy(combat: %{Combat.new() | busy: 5})
      character = fighter(performs: MapSet.new(["taiji-quan/yin"])) |> with_enemy(target)

      conn = Yin.run(build_conn(character))
      assert output_text(conn) =~ "目前正自顾不暇，放胆攻击吧。"
    end

    test "命中回执 80/1 并令目标忙乱；落空回执 60/3" do
      target = enemy(parry: 0)
      data = %{ap: 200, damage: 25, rng: fn _ -> 1 end}

      conn = Yin.resolve_incoming(build_conn(target), target, %{pid: self(), name: "张三"}, data)

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 80, busy: 1}
      }

      assert conn.private.update_character.meta.combat.busy == div(200, 30) + 2
      assert conn.private.update_character.meta.vitals.qi == target.meta.vitals.qi - 25

      miss_target = enemy(parry: 10_000)

      conn =
        Yin.resolve_incoming(
          build_conn(miss_target),
          miss_target,
          %{pid: self(), name: "张三"},
          data
        )

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 60, busy: 3}
      }

      refute conn.private.update_character
    end
  end

  describe "B3 批次 4：挤字诀 / 粘字诀" do
    test "挤字诀命中回执 30/2，落空 10/4" do
      target = enemy(parry: 0)
      data = %{ap: 200, damage: 100, rng: fn _ -> 1 end}

      conn = Ji.resolve_incoming(build_conn(target), target, %{pid: self(), name: "张三"}, data)

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 30, busy: 2}
      }

      assert conn.private.update_character.meta.vitals.jing < target.meta.vitals.jing

      miss_target = enemy(parry: 10_000)

      _conn =
        Ji.resolve_incoming(
          build_conn(miss_target),
          miss_target,
          %{pid: self(), name: "张三"},
          data
        )

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 10, busy: 4}
      }
    end

    test "粘字诀命中回执 30/2 并令目标忙乱 5；落空 10/3" do
      target = enemy(parry: 0)
      data = %{ap: 200, damage: 50, rng: fn _ -> 1 end}

      conn = Zhan.resolve_incoming(build_conn(target), target, %{pid: self(), name: "张三"}, data)

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 30, busy: 2}
      }

      assert conn.private.update_character.meta.combat.busy == 5

      miss_target = enemy(parry: 10_000)

      _conn =
        Zhan.resolve_incoming(
          build_conn(miss_target),
          miss_target,
          %{pid: self(), name: "张三"},
          data
        )

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 10, busy: 3}
      }
    end
  end
end
