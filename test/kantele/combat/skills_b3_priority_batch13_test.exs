defmodule Kantele.Combat.SkillsB3PriorityBatch13Test do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Skills.Performs.LanhuaShou.Fu

  @room "lanhua:test"

  defp character(opts) do
    stat_keys = [:skills, :mapped, :performs, :prepared, :combat_exp, :str, :dex]
    stats = struct(Stats.new(), Keyword.take(opts, stat_keys))

    vitals = %{
      Vitals.new()
      | neili: Keyword.get(opts, :neili, 1000),
        max_neili: Keyword.get(opts, :max_neili, 5000),
        qi: Keyword.get(opts, :qi, 100_000),
        max_qi: Keyword.get(opts, :max_qi, 100_000),
        jing: 2000,
        max_jing: 2000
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
          skills: %{"parry" => Keyword.get(opts, :parry, 0)},
          combat: Keyword.get(opts, :combat, Combat.new())
        ],
        opts
      )
    )
  end

  defp attacker(opts \\ []) do
    %{
      id: Keyword.get(opts, :id, "player-1"),
      pid: self(),
      name: Keyword.get(opts, :name, "张三"),
      room_id: @room
    }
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

  describe "B3 批次 13：lanhua-shou/fu 兰花拂穴" do
    test "目标忙乱时拒绝施展" do
      target = enemy(combat: %{Combat.new() | busy: 2})
      combat = %{Combat.new() | enemies: [target]}

      character =
        character(
          skills: %{"lanhua-shou" => 140, "jingluo-xue" => 140, "hand" => 140},
          mapped: %{"hand" => "lanhua-shou"},
          prepared: %{"hand" => "lanhua-shou"},
          performs: MapSet.new(["lanhua-shou/fu"]),
          combat: combat
        )

      conn = Fu.run(build_conn(character))

      assert output_text(conn) =~ "目前正自顾不暇"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "主手有兵器时拒绝施展" do
      target = enemy()

      combat = %{
        Combat.new()
        | enemies: [target],
          equipped: %{weapon: %{name: "长剑", skill_type: "sword"}}
      }

      character =
        character(
          skills: %{"lanhua-shou" => 140, "jingluo-xue" => 140, "hand" => 140},
          mapped: %{"hand" => "lanhua-shou"},
          prepared: %{"hand" => "lanhua-shou"},
          performs: MapSet.new(["lanhua-shou/fu"]),
          combat: combat
        )

      conn = Fu.run(build_conn(character))

      assert output_text(conn) =~ "只能空手施展"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "起手广播点向目标胁下要穴" do
      target = enemy()

      character =
        character(
          skills: %{"lanhua-shou" => 140, "jingluo-xue" => 140, "hand" => 140},
          mapped: %{"hand" => "lanhua-shou"},
          prepared: %{"hand" => "lanhua-shou"},
          performs: MapSet.new(["lanhua-shou/fu"]),
          combat: %{Combat.new() | enemies: [target]}
        )

      conn = Fu.run(build_conn(character))

      assert published_text(conn) =~ "婉转如一朵盛开的兰花"
      assert_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "命中：目标忙乱 ap/30+2，回执 100 真气 / 忙乱 1" do
      target = enemy()

      conn =
        Fu.resolve_incoming(build_conn(target), target, attacker(), %{
          ap: 120,
          rng: fn _ -> 1 end
        })

      assert published_text(conn) =~ "点个正着"
      assert published_text(conn) =~ "呆立当场"

      updated = conn.private.update_character
      assert updated.meta.combat.busy == 6

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 100, busy: 1}
      }
    end

    test "落空：回执 0 真气 / 忙乱 2，目标不忙乱" do
      target = enemy(parry: 200)

      conn =
        Fu.resolve_incoming(build_conn(target), target, attacker(), %{
          ap: 120,
          rng: fn _ -> 1 end
        })

      assert published_text(conn) =~ "看破了张三的企图"
      assert target.meta.combat.busy == 0

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 0, busy: 2}
      }
    end

    test "目标已死亡时不再结算" do
      target = enemy(combat: %{Combat.new() | dead: true})

      conn =
        Fu.resolve_incoming(build_conn(target), target, attacker(), %{
          ap: 120,
          rng: fn _ -> 1 end
        })

      assert published_text(conn) == ""
      refute_receive %Kalevala.Event{topic: "combat/perform-feedback"}
    end
  end
end
