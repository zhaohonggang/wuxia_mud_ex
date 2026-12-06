defmodule Kantele.Combat.SkillsB3PriorityBatch14Test do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Skills.Performs.TanzhiShentong.Xiao

  @room "tanzhi:test"

  defp character(opts) do
    stat_keys = [:skills, :mapped, :performs, :prepared, :combat_exp, :str, :dex]
    stats = struct(Stats.new(), Keyword.take(opts, stat_keys))

    vitals = %{
      Vitals.new()
      | neili: Keyword.get(opts, :neili, 5000),
        max_neili: Keyword.get(opts, :max_neili, 10_000),
        qi: Keyword.get(opts, :qi, 100_000),
        max_qi: Keyword.get(opts, :max_qi, 100_000),
        jing: Keyword.get(opts, :jing, 2000),
        max_jing: Keyword.get(opts, :max_jing, 2000)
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
          skills: %{"force" => Keyword.get(opts, :force, 0)},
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

  defp seq_rng(values) do
    {:ok, pid} = Agent.start_link(fn -> values end)

    fn n ->
      value =
        Agent.get_and_update(pid, fn
          [head | tail] -> {head, tail}
          [] -> {1, []}
        end)

      max(min(value, n), 1)
    end
  end

  describe "B3 批次 14：tanzhi-shentong/xiao 啸沧海" do
    test "门序：最大内力不足在激发/准备之后、真气之前拒绝" do
      target = enemy()

      character =
        character(
          skills: %{
            "tanzhi-shentong" => 220,
            "jingluo-xue" => 220,
            "finger" => 220
          },
          mapped: %{"finger" => "tanzhi-shentong"},
          prepared: %{"finger" => "tanzhi-shentong"},
          performs: MapSet.new(["tanzhi-shentong/xiao"]),
          max_neili: 1000,
          neili: 5000,
          combat: %{Combat.new() | enemies: [target]}
        )

      conn = Xiao.run(build_conn(character))

      assert output_text(conn) =~ "内力修为不足"
      refute output_text(conn) =~ "没有激发弹指神通"
      refute output_text(conn) =~ "真气不够"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "副手有兵器时拒绝施展" do
      target = enemy()

      combat = %{
        Combat.new()
        | enemies: [target],
          equipped: %{"secondary_weapon" => %{name: "匕首", skill_type: "dagger"}}
      }

      character =
        character(
          skills: %{
            "tanzhi-shentong" => 220,
            "jingluo-xue" => 220,
            "finger" => 220
          },
          mapped: %{"finger" => "tanzhi-shentong"},
          prepared: %{"finger" => "tanzhi-shentong"},
          performs: MapSet.new(["tanzhi-shentong/xiao"]),
          max_neili: 5000,
          neili: 5000,
          combat: combat
        )

      conn = Xiao.run(build_conn(character))

      assert output_text(conn) =~ "只能空手施展"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "起手广播带目标名" do
      target = enemy()

      character =
        character(
          skills: %{
            "tanzhi-shentong" => 220,
            "jingluo-xue" => 220,
            "finger" => 220
          },
          mapped: %{"finger" => "tanzhi-shentong"},
          prepared: %{"finger" => "tanzhi-shentong"},
          performs: MapSet.new(["tanzhi-shentong/xiao"]),
          max_neili: 5000,
          neili: 5000,
          combat: %{Combat.new() | enemies: [target]}
        )

      conn = Xiao.run(build_conn(character))

      assert published_text(conn) =~ "直袭对手气海大穴"
      assert_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "命中：先算 damage 再判命中，扣目标 jing 与真气，回执忙乱 3" do
      target = enemy()

      conn =
        Xiao.resolve_incoming(build_conn(target), target, attacker(), %{
          ap: 120,
          rng: seq_rng([50, 1])
        })

      assert published_text(conn) =~ "顿感真气涣散几欲晕厥"

      updated = conn.private.update_character
      assert updated.meta.vitals.jing == 1775
      assert updated.meta.vitals.max_jing == 1944
      assert updated.meta.vitals.neili == 4493

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 0, busy: 3}
      }
    end

    test "落空：不扣目标 jing/真气，回执忙乱 4" do
      target = enemy(force: 200)

      conn =
        Xiao.resolve_incoming(build_conn(target), target, attacker(), %{
          ap: 120,
          rng: seq_rng([1, 1])
        })

      assert published_text(conn) =~ "防守严密，紧守门户"
      assert target.meta.vitals.jing == 2000
      assert target.meta.vitals.neili == 5000

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 0, busy: 4}
      }
    end

    test "目标已死亡时不再结算" do
      target = enemy(combat: %{Combat.new() | dead: true})

      conn =
        Xiao.resolve_incoming(build_conn(target), target, attacker(), %{
          ap: 120,
          rng: fn _ -> 1 end
        })

      assert published_text(conn) == ""
      refute_receive %Kalevala.Event{topic: "combat/perform-feedback"}
    end
  end
end
