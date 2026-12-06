defmodule Kantele.Combat.SkillsB3PriorityBatch10Test do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Skills.Performs.BaihuaCuoquan.{Hong, Luan, Yi}
  alias Kantele.Combat.Skills.Performs.ZhuangziWu.Hua

  @room "honghua:test"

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

  describe "B3 批次 10：zhuangzi-wu/hua 化蝶" do
    test "按 LPC 门序挂 hua_die buff、扣内力并回收 dex 加成" do
      target = enemy()
      combat = %{Combat.new() | enemies: [target]}

      character =
        character(
          skills: %{"zhuangzi-wu" => 200, "force" => 150, "dodge" => 150},
          performs: MapSet.new(["zhuangzi-wu/hua"]),
          dex: 32,
          max_neili: 1000,
          neili: 500,
          combat: combat
        )

      conn = Hua.run(build_conn(character))
      updated = conn.private.update_character

      assert published_text(conn) =~ "一声清啸，身形一展"
      assert updated.meta.vitals.neili == 300
      assert updated.meta.combat.busy == 2
      assert updated.meta.combat.temp.dex == 4

      assert Enum.any?(updated.meta.combat.buffs, fn buff ->
               buff.key == "hua_die" and buff.applies.dex == -4
             end)
    end

    test "已运起化蝶时拒绝，不重复挂 buff" do
      target = enemy()
      combat = Combat.new()
      combat = %{combat | enemies: [target], buffs: [%{key: "hua_die", applies: %{dex: -4}}]}

      character =
        character(
          skills: %{"zhuangzi-wu" => 200, "force" => 150, "dodge" => 150},
          performs: MapSet.new(["zhuangzi-wu/hua"]),
          dex: 32,
          max_neili: 1000,
          neili: 500,
          combat: combat
        )

      conn = Hua.run(build_conn(character))

      assert output_text(conn) =~ "你已经运起「化蝶」了。"
      assert conn.character.meta.vitals.neili == 500
    end
  end

  describe "B3 批次 10：baihua-cuoquan/luan 百花错乱" do
    defp luan_character(combat) do
      character(
        skills: %{"baihua-cuoquan" => 120, "unarmed" => 400},
        mapped: %{"unarmed" => "baihua-cuoquan"},
        prepared: %{"unarmed" => "baihua-cuoquan/luan"},
        performs: MapSet.new(["baihua-cuoquan/luan"]),
        neili: 1000,
        combat: combat
      )
    end

    test "目标忙乱或死亡时在攻击方拒绝" do
      busy_target = enemy(combat: %{Combat.new() | busy: 1})

      conn =
        luan_character(Combat.new())
        |> with_enemy(busy_target)
        |> then(&Luan.run(build_conn(&1)))

      assert output_text(conn) =~ "对手目前正自顾不暇，放胆攻击吧。"

      dead_target = enemy(combat: %{Combat.new() | dead: true})

      conn =
        luan_character(Combat.new())
        |> with_enemy(dead_target)
        |> then(&Luan.run(build_conn(&1)))

      assert output_text(conn) =~ "对方都已经这样了，用不着这么费力吧？"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}, 50
    end

    test "命中造成气血伤害、目标忙乱，并回执攻击方内力与忙乱" do
      target = enemy(parry: 0)

      conn =
        Luan.resolve_incoming(
          build_conn(target),
          target,
          attacker(),
          %{ap: 400, rng: seq_rng([533, 50, 400])}
        )

      assert conn.private.update_character.meta.vitals.qi == 99_901
      assert conn.private.update_character.meta.combat.busy == 15
      assert published_text(conn) =~ "连中数拳"

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 150, busy: 1}
      }
    end

    test "落空只回执 80 内力和忙乱 3" do
      target = enemy(parry: 1000)

      conn =
        Luan.resolve_incoming(
          build_conn(target),
          target,
          attacker(),
          %{ap: 400, rng: seq_rng([1])}
        )

      assert conn.private.update_character.meta.vitals.qi == 100_000
      assert published_text(conn) =~ "奋力化解开来"

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 80, busy: 3}
      }
    end
  end

  describe "B3 批次 10：baihua-cuoquan/yi 百花错易" do
    defp yi_character(combat) do
      character(
        skills: %{"baihua-cuoquan" => 150, "force" => 280, "unarmed" => 300},
        prepared: %{"unarmed" => "baihua-cuoquan/yi"},
        performs: MapSet.new(["baihua-cuoquan/yi"]),
        max_neili: 3000,
        neili: 1000,
        combat: combat
      )
    end

    test "主手或副手持兵器时拒绝" do
      main = %{name: "长剑", skill_type: "sword"}
      secondary = %{name: "短刀", skill_type: "blade"}

      for equipped <- [%{weapon: main}, %{secondary_weapon: secondary}] do
        combat = %{Combat.new() | equipped: equipped}

        conn =
          yi_character(combat)
          |> with_enemy(enemy())
          |> then(&Yi.run(build_conn(&1)))

        assert output_text(conn) =~ "「百花错易」只能空手施展。"
      end
    end

    test "目标已死亡时在攻击方拒绝" do
      conn =
        yi_character(Combat.new())
        |> with_enemy(enemy(combat: %{Combat.new() | dead: true}))
        |> then(&Yi.run(build_conn(&1)))

      assert output_text(conn) =~ "对方都已经这样了，用不着这么费力吧？"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}, 50
    end

    test "六连击按每击 40% 判定目标忙乱，并回执攻击方忙乱" do
      target = enemy(parry: 0, dex: 0)

      conn =
        Yi.resolve_incoming(
          build_conn(target),
          target,
          attacker(),
          %{ap: 120, level: 100, rng: seq_rng([2, 1, 2, 1, 2, 1, 2, 1, 2, 1, 2, 1, 2, 1, 2])}
        )

      updated = conn.private.update_character
      assert updated.meta.vitals.qi == 99_940
      assert updated.meta.vitals.max_qi == 99_980
      assert updated.meta.combat.busy == 1
      assert published_text(conn) =~ "头晕目眩"

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 0, busy: 2}
      }
    end

    test "大招判定落空时不造成六连击伤害" do
      target = enemy(parry: 1000, combat: %{Combat.new() | busy: 1})

      conn =
        Yi.resolve_incoming(
          build_conn(target),
          target,
          attacker(),
          %{ap: 120, level: 100, rng: seq_rng([1, 1, 1, 1, 1, 1, 1, 2])}
        )

      assert conn.private.update_character.meta.vitals.qi == 100_000
      assert conn.private.update_character.meta.combat.busy == 1
      assert published_text(conn) =~ "勉强抵挡"

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 0, busy: 2}
      }
    end
  end

  describe "B3 批次 10：baihua-cuoquan/hong 战神轰天诀" do
    defp hong_character(combat, opts \\ []) do
      character(
        Keyword.merge(
          [
            skills: %{
              "baihua-cuoquan" => 250,
              "zhanshen-xinjing" => 250,
              "unarmed" => 300,
              "force" => 300,
              "dodge" => 200,
              "parry" => 200
            },
            mapped: %{"unarmed" => "baihua-cuoquan", "force" => "zhanshen-xinjing"},
            prepared: %{"unarmed" => "baihua-cuoquan/hong"},
            performs: MapSet.new(["baihua-cuoquan/hong"]),
            combat_exp: 1000,
            max_neili: 5000,
            neili: 1000,
            combat: combat
          ],
          opts
        )
      )
    end

    test "improve 只累计 unarmed 可用技能并保持 LPC 整数除法" do
      target = enemy()

      conn =
        hong_character(Combat.new())
        |> with_enemy(target)
        |> then(&Hong.run(build_conn(&1)))

      assert published_text(conn) =~ "一声怒嚎"
      assert_receive %Kalevala.Event{topic: "combat/perform-incoming", data: %{ap: 1200}}
    end

    test "目标已死亡时在攻击方拒绝" do
      conn =
        hong_character(Combat.new())
        |> with_enemy(enemy(combat: %{Combat.new() | dead: true}))
        |> then(&Hong.run(build_conn(&1)))

      assert output_text(conn) =~ "对方都已经这样了，用不着这么费力吧？"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}, 50
    end

    test "普通命中追加 150% 创伤并回执 400 内力" do
      target = enemy(parry: 0, dodge: 0, max_qi: 100_000, qi: 100_000)

      conn =
        Hong.resolve_incoming(
          build_conn(target),
          target,
          attacker(),
          %{ap: 300, attacker_max_neili: 6000, rng: seq_rng([300, 300])}
        )

      updated = conn.private.update_character
      assert updated.meta.vitals.qi == 99_252
      assert updated.meta.vitals.max_qi == 99_252
      assert published_text(conn) =~ "拳力掌劲顿时透体而入"

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 400, busy: 4}
      }
    end

    test "内力碾压命中置目标死亡并回执 100 内力" do
      target = enemy(parry: 0, dodge: 0)

      conn =
        Hong.resolve_incoming(
          build_conn(target),
          target,
          attacker(),
          %{ap: 300, attacker_max_neili: 20_000, rng: seq_rng([300])}
        )

      updated = conn.private.update_character
      assert updated.meta.vitals.qi == 0
      assert updated.meta.combat.dead == true
      assert published_text(conn) =~ "心脉俱碎"

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 100, busy: 2}
      }
    end

    test "落空回执 150 内力和忙乱 5" do
      target = enemy(parry: 1000, dodge: 1000)

      conn =
        Hong.resolve_incoming(
          build_conn(target),
          target,
          attacker(),
          %{ap: 300, attacker_max_neili: 20_000, rng: seq_rng([1])}
        )

      assert conn.private.update_character.meta.vitals.qi == 100_000
      assert published_text(conn) =~ "斜斜一跃避开"

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 150, busy: 5}
      }
    end
  end
end
