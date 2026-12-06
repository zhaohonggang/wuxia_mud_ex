defmodule Kantele.Combat.SkillsB3PriorityBatch8Test do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Skills.Performs.XueshanDao.Kai

  @room "xuedao:test"

  defp weapon(name, skill_type), do: %{name: name, skill_type: skill_type}

  defp combat_with(weapon) do
    %{Combat.new() | equipped: if(weapon, do: %{weapon: weapon}, else: %{})}
  end

  defp character(opts) do
    stats =
      struct(
        Stats.new(),
        Keyword.take(opts, [:skills, :mapped, :performs, :prepared, :combat_exp, :str, :con])
      )

    vitals = %{
      Vitals.new()
      | neili: Keyword.get(opts, :neili, 1000),
        max_neili: 5000,
        qi: Keyword.get(opts, :qi, 5000),
        max_qi: Keyword.get(opts, :max_qi, 5000),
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
          skills: %{
            "parry" => Keyword.get(opts, :parry, 0),
            "dodge" => Keyword.get(opts, :dodge, 0),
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

  defp attacker(opts \\ []) do
    %{
      id: Keyword.get(opts, :id, "player-1"),
      pid: self(),
      name: Keyword.get(opts, :name, "张三"),
      room_id: @room
    }
  end

  defp ready_character(combat) do
    character(
      skills: %{"force" => 200, "xueshan-dao" => 150, "blade" => 200},
      mapped: %{"blade" => "xueshan-dao"},
      performs: MapSet.new(["xueshan-dao/kai"]),
      combat: combat
    )
  end

  describe "B3 批次 8：冰河开封攻击方" do
    test "目标门先于武器门，非战斗目标先报无法使用" do
      character = ready_character(combat_with(weapon("长剑", "sword")))

      conn = Kai.run(build_conn(character))
      assert output_text(conn) =~ "「冰河开封」只能对战斗中的对手使用。"
    end

    test "非刀兵器被拒绝" do
      character =
        ready_character(combat_with(weapon("长剑", "sword")))
        |> with_enemy(enemy())

      conn = Kai.run(build_conn(character))
      assert output_text(conn) =~ "你使用的武器不对，难以施展「冰河开封」。"
    end

    test "起手广播保留双方名字与刀名，不在攻击方预扣真气/忙乱" do
      character =
        ready_character(combat_with(weapon("寒铁刀", "blade")))
        |> with_enemy(enemy())

      conn = Kai.run(build_conn(character))
      assert published_text(conn) =~ "只见张三手中的寒铁刀豪光绽放"
      assert published_text(conn) =~ "向对手砍落！"

      assert conn.character.meta.vitals.neili == 1000
      assert conn.character.meta.combat.busy == 0

      assert_receive %Kalevala.Event{
        topic: "combat/perform-incoming",
        data: %{perform_id: "xueshan-dao/kai", ap: 200}
      }
    end
  end

  describe "B3 批次 8：冰河开封目标侧" do
    test "命中时仅按 parry 判定，扣 100 真气 / 忙乱 2 并造成 35% 创伤" do
      target = enemy(parry: 0)

      conn =
        Kai.resolve_incoming(
          build_conn(target),
          target,
          attacker(),
          %{ap: 200, rng: fn _ -> 1 end}
        )

      updated = conn.private.update_character
      assert updated.meta.vitals.qi == 4900
      assert updated.meta.vitals.max_qi == 4965

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 100, busy: 2}
      }

      assert published_text(conn) =~ "对手招架不及，顿时被张三凌厉的刀芒划中要害"
    end

    test "失手时扣 50 真气 / 忙乱 3，且不造成气血伤害" do
      target = enemy(parry: 10_000)

      conn =
        Kai.resolve_incoming(
          build_conn(target),
          target,
          attacker(),
          %{ap: 200, rng: fn _ -> 1 end}
        )

      assert conn.private.update_character.meta.vitals.qi == target.meta.vitals.qi

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 50, busy: 3}
      }

      assert published_text(conn) =~ "可是对手凝神聚气，护住门户，张三刀芒虽然凌厉"
    end

    test "目标已死亡时不结算也不回执" do
      target = enemy(combat: %{Combat.new() | dead: true})

      _conn =
        Kai.resolve_incoming(
          build_conn(target),
          target,
          attacker(),
          %{ap: 200, rng: fn _ -> 1 end}
        )

      refute_receive %Kalevala.Event{topic: "combat/perform-feedback"}, 50
    end
  end
end
