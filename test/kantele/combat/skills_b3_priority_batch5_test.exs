defmodule Kantele.Combat.SkillsB3PriorityBatch5Test do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kalevala.Character.Conn
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Skills.Performs.ChongyangShenzhang.Lian
  alias Kantele.Combat.Skills.Performs.JifengCixuefa.Cang
  alias Kantele.Combat.Skills.Performs.LanshaShou.Po

  @room "quanzhen:test"

  defp weapon(name, skill_type), do: %{name: name, skill_type: skill_type}

  defp combat_with(weapon, jiali \\ 0) do
    %{Combat.new() | equipped: if(weapon, do: %{weapon: weapon}, else: %{}), jiali: jiali}
  end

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
        qi: Keyword.get(opts, :qi, 5000),
        max_qi: Keyword.get(opts, :max_qi, 5000),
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

  defp enemy(opts) do
    character(
      Keyword.merge(
        [
          id: "mob-1",
          name: "对手",
          skills: %{
            "parry" => Keyword.get(opts, :parry, 0),
            "force" => Keyword.get(opts, :force, 0),
            "dodge" => Keyword.get(opts, :dodge, 0)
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

  describe "B3 批次 5：重阳连环掌" do
    test "施展扣 80 真气并投递四连击数据" do
      character =
        character(
          skills: %{"chongyang-shenzhang" => 150, "force" => 150},
          mapped: %{"strike" => "chongyang-shenzhang"},
          prepared: %{"strike" => "chongyang-shenzhang"},
          performs: MapSet.new(["chongyang-shenzhang/lian"]),
          combat: combat_with(nil)
        )
        |> with_enemy(enemy(parry: 0, dodge: 0))

      conn = Lian.run(build_conn(character))

      assert published_text(conn) =~ "重阳连环掌"
      assert conn.private.update_character.meta.vitals.neili == 920

      assert_receive %Kalevala.Event{
        topic: "combat/perform-incoming",
        data: %{perform_id: "chongyang-shenzhang/lian", level: 150}
      }
    end

    test "目标侧四击结算，收招忙乱 1..4" do
      target = enemy(parry: 0, dodge: 0)

      conn =
        Lian.resolve_incoming(build_conn(target), target, %{pid: self(), name: "张三"}, %{
          level: 150,
          rng: fn _ -> 1 end
        })

      updated = conn.private.update_character
      # per_hit = 150/15 = 10，四击共 40
      assert updated.meta.vitals.qi == target.meta.vitals.qi - 40

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 0, busy: busy}
      }

      assert busy in 1..4
    end
  end

  describe "B3 批次 5：破靛神砂" do
    test "命中施加 sha_poison 并回执 100/3" do
      target = enemy(force: 0)
      data = %{ap: 200, level: 150, jiali: 50, rng: fn _ -> 1 end}

      conn =
        Po.resolve_incoming(
          build_conn(target),
          target,
          %{id: "player-1", pid: self(), name: "张三"},
          data
        )

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 100, busy: 3}
      }

      assert published_text(conn) =~ "伤口竟渗出黑血"

      poison = Conn.get_session(conn, "conditions")["sha_poison"]
      assert poison["level"] == 50
      assert poison["duration"] == 4
      assert conn.private.update_character.meta.vitals.qi == target.meta.vitals.qi - 100
    end

    test "落空不加毒，回执 0/3" do
      target = enemy(force: 10_000)
      data = %{ap: 200, level: 150, jiali: 50, rng: fn _ -> 1 end}

      conn =
        Po.resolve_incoming(
          build_conn(target),
          target,
          %{id: "player-1", pid: self(), name: "张三"},
          data
        )

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 0, busy: 3}
      }

      assert Conn.get_session(conn, "conditions") == nil
    end
  end

  describe "B3 批次 5：天蝎藏针" do
    test "持匕首施展扣 80 真气并投递五连击" do
      character =
        character(
          skills: %{"jifeng-cixuefa" => 150, "force" => 150, "dodge" => 150},
          mapped: %{"dagger" => "jifeng-cixuefa"},
          performs: MapSet.new(["jifeng-cixuefa/cang"]),
          combat: combat_with(weapon("匕首", "dagger"))
        )
        |> with_enemy(enemy(dodge: 0))

      conn = Cang.run(build_conn(character))

      assert published_text(conn) =~ "手中匕首连环五刺"
      assert conn.private.update_character.meta.vitals.neili == 920

      assert_receive %Kalevala.Event{
        topic: "combat/perform-incoming",
        data: %{perform_id: "jifeng-cixuefa/cang", level: 150, strikes: 5}
      }
    end

    test "目标侧五击结算" do
      target = enemy(dodge: 0)

      conn =
        Cang.resolve_incoming(build_conn(target), target, %{}, %{
          level: 150,
          strikes: 5,
          rng: fn _ -> 1 end
        })

      updated = conn.private.update_character
      # 每击 150 + random(150)，rng=1 时为 150；五击共 750
      assert updated.meta.vitals.qi == target.meta.vitals.qi - 750
    end
  end
end
