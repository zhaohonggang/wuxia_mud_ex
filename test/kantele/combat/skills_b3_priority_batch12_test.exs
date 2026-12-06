defmodule Kantele.Combat.SkillsB3PriorityBatch12Test do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Skills.Performs.PomopimaJian.Zui

  @room "pomopima:test"

  defp character(opts) do
    stat_keys = [:skills, :mapped, :performs, :prepared, :combat_exp, :str, :dex]
    stats = struct(Stats.new(), Keyword.take(opts, stat_keys))

    vitals = %{
      Vitals.new()
      | neili: Keyword.get(opts, :neili, 5000),
        max_neili: Keyword.get(opts, :max_neili, 10_000),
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

  defp sword_combat(target) do
    %{
      Combat.new()
      | enemies: [target],
        equipped: %{weapon: %{name: "长剑", skill_type: "sword"}}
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

  describe "B3 批次 12：pomopima-jian/zui 醉里乾坤" do
    test "门序：先判定战斗目标，再判定是否已学此招" do
      character =
        character(
          skills: %{"force" => 160, "pomopima-jian" => 130, "sword" => 100},
          mapped: %{"sword" => "pomopima-jian"},
          neili: 1000,
          combat: Combat.new()
        )

      conn = Zui.run(build_conn(character))

      assert output_text(conn) =~ "只能在战斗中对对手使用"
      refute output_text(conn) =~ "外功中没有这种功能"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "兵器不是 sword 时拒绝施展" do
      target = enemy()

      combat = %{
        Combat.new()
        | enemies: [target],
          equipped: %{weapon: %{name: "木棍", skill_type: "club"}}
      }

      character =
        character(
          skills: %{"force" => 160, "pomopima-jian" => 130, "sword" => 100},
          mapped: %{"sword" => "pomopima-jian"},
          performs: MapSet.new(["pomopima-jian/zui"]),
          neili: 1000,
          combat: combat
        )

      conn = Zui.run(build_conn(character))

      assert output_text(conn) =~ "武器无法施展"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "起手广播带武器名" do
      target = enemy()

      character =
        character(
          skills: %{"force" => 160, "pomopima-jian" => 130, "sword" => 100},
          mapped: %{"sword" => "pomopima-jian"},
          performs: MapSet.new(["pomopima-jian/zui"]),
          neili: 1000,
          combat: sword_combat(target)
        )

      conn = Zui.run(build_conn(character))

      assert published_text(conn) =~ "一声长吟，手中长剑连划三个圆圈"
      assert_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "命中：ap/2+random(ap/2) 伤害与 70% 创伤，回执 200 / 忙乱 2" do
      target = enemy()

      conn =
        Zui.resolve_incoming(build_conn(target), target, attacker(), %{
          ap: 100,
          rng: seq_rng([1, 1])
        })

      assert published_text(conn) =~ "已连中三剑，鲜血飞溅"

      updated = conn.private.update_character
      assert updated.meta.vitals.qi == 99_950
      assert updated.meta.vitals.max_qi == 99_965

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 200, busy: 2}
      }
    end

    test "落空：回执 100 / 忙乱 3，文案用目标与攻击方占位" do
      target = enemy(parry: 100)

      conn =
        Zui.resolve_incoming(build_conn(target), target, attacker(), %{
          ap: 100,
          rng: fn _ -> 1 end
        })

      assert published_text(conn) =~ "对手见来势迅猛，飞身一跃，闪开了张三这凌厉的几剑"

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 100, busy: 3}
      }
    end

    test "目标已死亡时不再结算" do
      target = enemy(combat: %{Combat.new() | dead: true})

      conn =
        Zui.resolve_incoming(build_conn(target), target, attacker(), %{
          ap: 100,
          rng: fn _ -> 1 end
        })

      assert published_text(conn) == ""
      refute_receive %Kalevala.Event{topic: "combat/perform-feedback"}
    end
  end
end
