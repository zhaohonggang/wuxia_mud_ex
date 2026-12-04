defmodule Kantele.Combat.SkillsB3PriorityBatch6Test do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Skills.Performs.BaguaDao.{Mang, Sha}
  alias Kantele.Combat.Skills.Performs.BaishengQuan.Kai
  alias Kantele.Combat.Skills.Performs.BazhenZhang.Yin
  alias Kantele.Combat.Skills.Performs.ShangjiaDao.Juan
  alias Kantele.Combat.Skills.Performs.WaiBagua.Zhen

  @room "bagua:test"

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
        max_qi: 5000,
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

  describe "B3 批次 6：八卦震" do
    test "施展扣 50 真气 / 忙乱 3；命中令目标忙乱并掉血" do
      character =
        character(
          skills: %{"force" => 200, "wai-bagua" => 150},
          performs: MapSet.new(["wai-bagua/zhen"]),
          combat: combat_with(nil)
        )
        |> with_enemy(enemy(force: 0))

      conn = Zhen.run(build_conn(character))
      updated = conn.private.update_character
      assert updated.meta.vitals.neili == 950
      assert updated.meta.combat.busy == 3

      target = enemy(force: 0)

      conn =
        Zhen.resolve_incoming(build_conn(target), target, %{name: "张三"}, %{
          force: 200,
          level: 150,
          rng: fn _ -> 2 end
        })

      updated = conn.private.update_character
      assert updated.meta.combat.busy == 1
      assert updated.meta.vitals.qi == target.meta.vitals.qi - 76
    end
  end

  describe "B3 批次 6：混沌初开" do
    test "广播保留双方名字；命中回执 100/2，落空 60/3" do
      character =
        character(
          skills: %{"baisheng-quan" => 150, "cuff" => 200, "force" => 150},
          mapped: %{"cuff" => "baisheng-quan"},
          prepared: %{"cuff" => "baisheng-quan"},
          performs: MapSet.new(["baisheng-quan/kai"]),
          combat: combat_with(nil)
        )
        |> with_enemy(enemy(dodge: 0))

      conn = Kai.run(build_conn(character))
      assert published_text(conn) =~ "朝对手攻去"

      target = enemy(dodge: 0)

      _conn =
        Kai.resolve_incoming(build_conn(target), target, %{pid: self(), name: "张三"}, %{
          damage: 200,
          rng: fn _ -> 2 end
        })

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 100, busy: 2}
      }

      miss_target = enemy(dodge: 10_000)

      _conn =
        Kai.resolve_incoming(build_conn(miss_target), miss_target, %{pid: self(), name: "张三"}, %{
          damage: 200,
          rng: fn _ -> 1 end
        })

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 60, busy: 3}
      }
    end
  end

  describe "B3 批次 6：神卦天印" do
    test "副手持械拒绝，主手持械也拒绝" do
      base =
        character(
          skills: %{"force" => 200, "bazhen-zhang" => 150, "strike" => 200},
          mapped: %{"strike" => "bazhen-zhang"},
          prepared: %{"strike" => "bazhen-zhang"},
          performs: MapSet.new(["bazhen-zhang/yin"])
        )
        |> with_enemy(enemy())

      for equipped <- [
            %{secondary_weapon: weapon("短剑", "sword")},
            %{weapon: weapon("长剑", "sword")}
          ] do
        character = %{base | meta: %{base.meta | combat: %{Combat.new() | equipped: equipped}}}
        conn = Yin.run(build_conn(character))
        assert output_text(conn) =~ "「神卦天印」只能空手施展。"
      end
    end

    test "命中回执 250/2，落空 100/3" do
      target = enemy(parry: 0)

      _conn =
        Yin.resolve_incoming(build_conn(target), target, %{pid: self(), name: "张三"}, %{
          damage: 200,
          rng: fn _ -> 2 end
        })

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 250, busy: 2}
      }

      miss_target = enemy(parry: 10_000)

      _conn =
        Yin.resolve_incoming(build_conn(miss_target), miss_target, %{pid: self(), name: "张三"}, %{
          damage: 200,
          rng: fn _ -> 1 end
        })

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 100, busy: 3}
      }
    end
  end

  describe "B3 批次 6：商家刀/八卦刀" do
    test "寒芒暴卷命中回执 80/2，落空 30/3" do
      target = enemy(parry: 0)

      _conn =
        Juan.resolve_incoming(build_conn(target), target, %{pid: self(), name: "张三"}, %{
          ap: 200,
          rng: fn _ -> 1 end
        })

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 80, busy: 2}
      }

      miss_target = enemy(parry: 10_000)

      _conn =
        Juan.resolve_incoming(build_conn(miss_target), miss_target, %{pid: self(), name: "张三"}, %{
          ap: 200,
          rng: fn _ -> 1 end
        })

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 30, busy: 3}
      }
    end

    test "劈天神芒命中回执 150/2，落空 60/3" do
      target = enemy(parry: 0)

      _conn =
        Mang.resolve_incoming(build_conn(target), target, %{pid: self(), name: "张三"}, %{
          ap: 200,
          rng: fn _ -> 1 end
        })

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 150, busy: 2}
      }

      miss_target = enemy(parry: 10_000)

      _conn =
        Mang.resolve_incoming(build_conn(miss_target), miss_target, %{pid: self(), name: "张三"}, %{
          ap: 200,
          rng: fn _ -> 1 end
        })

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 60, busy: 3}
      }
    end

    test "杀龙无悔命中回执 200/3，落空 100/4" do
      target = enemy(parry: 0, con: 0)

      _conn =
        Sha.resolve_incoming(build_conn(target), target, %{pid: self(), name: "张三"}, %{
          ap: 500,
          rng: fn _ -> 1 end
        })

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 200, busy: 3}
      }

      miss_target = enemy(parry: 10_000, con: 100)

      _conn =
        Sha.resolve_incoming(build_conn(miss_target), miss_target, %{pid: self(), name: "张三"}, %{
          ap: 500,
          rng: fn _ -> 1 end
        })

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 100, busy: 4}
      }
    end
  end
end
