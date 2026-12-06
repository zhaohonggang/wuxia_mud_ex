defmodule Kantele.Combat.SkillsB3PriorityBatch15Test do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Skills.Performs.YuxiaoJian.Qing

  @room "yuxiao:test"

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
          skills: %{"force" => Keyword.get(opts, :force, 0)},
          neili: Keyword.get(opts, :neili, 5000),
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

  defp sword_combat(target, skill_type \\ "sword") do
    %{
      Combat.new()
      | enemies: [target],
        equipped: %{weapon: %{name: "长剑", skill_type: skill_type}}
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

  describe "B3 批次 15：yuxiao-jian/qing 天地情长" do
    test "目标真气不足时拒绝施展" do
      target = enemy(neili: 200)

      character =
        character(
          skills: %{"yuxiao-jian" => 180, "sword" => 200, "force" => 200, "chuixiao-jiafa" => 100},
          mapped: %{"sword" => "yuxiao-jian"},
          performs: MapSet.new(["yuxiao-jian/qing"]),
          neili: 5000,
          combat: sword_combat(target)
        )

      conn = Qing.run(build_conn(character))

      assert output_text(conn) =~ "对方真气并不充沛"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "兵器不是 sword 时拒绝施展" do
      target = enemy()

      character =
        character(
          skills: %{"yuxiao-jian" => 180, "sword" => 200, "force" => 200, "chuixiao-jiafa" => 100},
          mapped: %{"sword" => "yuxiao-jian"},
          performs: MapSet.new(["yuxiao-jian/qing"]),
          neili: 5000,
          combat: sword_combat(target, "blade")
        )

      conn = Qing.run(build_conn(character))

      assert output_text(conn) =~ "武器不对"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "起手广播带武器名" do
      target = enemy()

      character =
        character(
          skills: %{"yuxiao-jian" => 180, "sword" => 200, "force" => 200, "chuixiao-jiafa" => 100},
          mapped: %{"sword" => "yuxiao-jian"},
          performs: MapSet.new(["yuxiao-jian/qing"]),
          neili: 5000,
          combat: sword_combat(target)
        )

      conn = Qing.run(build_conn(character))

      assert published_text(conn) =~ "手中的长剑倏的刺出"
      assert_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "命中：扣目标 500+(ap-dp)*3/2 真气，回执 500 / 忙乱 1" do
      target = enemy(force: 100)

      conn =
        Qing.resolve_incoming(build_conn(target), target, attacker(), %{
          ap: 500,
          rng: fn _ -> 1 end
        })

      assert published_text(conn) =~ "难以捉摸去处"

      updated = conn.private.update_character
      assert updated.meta.vitals.neili == 4050

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 500, busy: 1}
      }
    end

    test "落空：不扣目标真气，回执 120 / 忙乱 2" do
      target = enemy(force: 100)

      conn =
        Qing.resolve_incoming(build_conn(target), target, attacker(), %{
          ap: 400,
          rng: fn _ -> 1 end
        })

      assert published_text(conn) =~ "心神安定"

      assert target.meta.vitals.neili == 5000

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 120, busy: 2}
      }
    end

    test "目标已死亡时不再结算" do
      target = enemy(combat: %{Combat.new() | dead: true})

      conn =
        Qing.resolve_incoming(build_conn(target), target, attacker(), %{
          ap: 500,
          rng: fn _ -> 1 end
        })

      assert published_text(conn) == ""
      refute_receive %Kalevala.Event{topic: "combat/perform-feedback"}
    end
  end
end
