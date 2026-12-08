defmodule Kantele.Combat.SnakeRewardTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kalevala.Event
  alias Kantele.Character.Combat
  alias Kantele.Character.CombatEvent
  alias Kantele.Character.NPCConfig
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Fighter
  alias Kantele.Combat.SnakeReward

  defp min_rng, do: fn _ -> 1 end
  defp max_rng, do: fn n -> n end

  defp victim(opts) do
    env =
      Keyword.get(opts, :env, %{
        "is_snake" => 1,
        "owner" => Keyword.get(opts, :owner, "player-1")
      })

    vitals =
      Vitals.new()
      |> struct(qi: Keyword.get(opts, :qi, 8), max_qi: 200, jing: 100, max_jing: 100)

    stats =
      Stats.new()
      |> struct(
        combat_exp: 500,
        skills: %{"unarmed" => 20, "dodge" => 1, "parry" => 1}
      )

    meta = %NonPlayerMeta{
      vitals: vitals,
      stats: stats,
      combat: Combat.new(),
      combat_config: %NPCConfig{spawn_room_id: "test:spawn"},
      env: env,
      power: Keyword.get(opts, :power, 12)
    }

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "baituo:dushe"),
      name: Keyword.get(opts, :name, "毒蛇"),
      pid: self(),
      room_id: "test:room",
      meta: meta
    }
  end

  defp killer(opts \\ []) do
    %{
      id: Keyword.get(opts, :id, "player-1"),
      combat_exp: Keyword.get(opts, :combat_exp, 100)
    }
  end

  defp player do
    stats =
      Stats.new()
      |> struct(
        str: 20,
        dex: 20,
        con: 20,
        int: 20,
        skills: %{"sword" => 60, "force" => 60, "dodge" => 60, "parry" => 60},
        mapped: %{"sword" => "liuxin-jian"},
        potential: 100
      )

    combat = Combat.new() |> Combat.equip(:weapon, %{name: "长剑", skill_type: "sword", damage: 40})

    %Kalevala.Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: "test:room",
      meta: %PlayerMeta{vitals: Vitals.new(), stats: stats, combat: combat}
    }
  end

  defp ref(character),
    do: %{id: character.id, pid: character.pid, name: character.name, room_id: character.room_id}

  defp current_character(conn), do: conn.private.update_character || conn.character

  defp kill_snake(attacker, victim, max_rounds \\ 40) do
    fighter = Fighter.from_character(attacker)
    do_kill_snake(fighter, attacker, victim, 0, max_rounds)
  end

  defp do_kill_snake(_fighter, _attacker, victim, n, max) when n >= max, do: victim

  defp do_kill_snake(fighter, attacker, victim, n, max) do
    conn =
      CombatEvent.incoming(build_conn(victim), %{
        topic: "combat/incoming",
        data: %{attacker: ref(attacker), fighter: fighter}
      })

    new_victim = current_character(conn)

    if new_victim.meta.combat.dead do
      new_victim
    else
      do_kill_snake(fighter, attacker, new_victim, n + 1, max)
    end
  end

  test "非蛇：即使带 owner/power 也不发猎取奖励" do
    victim = %{name: "野猪", meta: %{env: %{"owner" => "player-1"}, power: 12}}
    refute SnakeReward.snake?(victim)

    assert SnakeReward.bonus(
             %{victim | meta: %{env: %{"owner" => "player-1"}, power: 12}},
             killer()
           ) == %{}
  end

  test "无 owner / owner 不匹配：按 LPC 门槛不发奖" do
    assert SnakeReward.bonus(%{name: "毒蛇", meta: %{env: %{"is_snake" => 1}, power: 12}}, killer()) ==
             %{}

    victim = %{
      name: "毒蛇",
      meta: %{env: %{"is_snake" => 1, "owner" => "player-2"}, power: 12}
    }

    assert SnakeReward.bonus(victim, killer()) == %{}
  end

  test "combat_exp <= 500000 才发奖（含等号）" do
    victim = %{name: "毒蛇", meta: %{env: %{"is_snake" => 1, "owner" => "player-1"}, power: 12}}

    bonus = SnakeReward.bonus(victim, killer(combat_exp: 500_000), min_rng())
    assert bonus.exp == 12
    assert bonus.potential == 4
    assert bonus.score == 0

    assert SnakeReward.bonus(victim, killer(combat_exp: 500_001), min_rng()) == %{}
  end

  test "power 钳制到 5..500；random(n) 用 LPC 的 0..n-1 语义" do
    low = %{name: "小蛇", meta: %{env: %{"is_snake" => 1, "owner" => "player-1"}, power: 1}}

    assert SnakeReward.bonus(low, killer(), min_rng()) == %{
             exp: 5,
             potential: 1,
             score: 0,
             bonus_prompt: "通过这次猎取小蛇的经历"
           }

    high = %{name: "巨蛇", meta: %{env: %{"is_snake" => 1, "owner" => "player-1"}, power: 600}}
    bonus = SnakeReward.bonus(high, killer(), max_rng())
    assert bonus.exp == 999
    assert bonus.potential == 331
    assert bonus.score == 124
  end

  test "owner atom 键与 meta.owner 也兼容" do
    victim = %{name: "毒蛇", meta: %{env: %{is_snake: 1, owner: "player-1"}, power: 12}}
    assert SnakeReward.bonus(victim, killer(), min_rng()).exp == 12

    victim = %{name: "毒蛇", meta: %{env: %{"is_snake" => 1}, owner: "player-1", power: 12}}
    assert SnakeReward.bonus(victim, killer(), min_rng()).exp == 12
  end

  test "奖励文案逐字对齐 giftd.c bonus/2（prompt、中文数字、能力得到了提升）" do
    bonus =
      SnakeReward.bonus(
        %{name: "毒蛇", meta: %{env: %{"is_snake" => 1, "owner" => "player-1"}, power: 12}},
        killer(),
        min_rng()
      )

    text = bonus |> SnakeReward.message() |> IO.iodata_to_binary()

    assert text =~ "通过这次猎取毒蛇的经历，你获得了十二点经验、四点潜能、能力得到了提升。"
    assert text =~ "{color foreground=\"green\"}"
  end

  test "score=0 时不输出阅历项" do
    bonus =
      SnakeReward.bonus(
        %{name: "毒蛇", meta: %{env: %{"is_snake" => 1, "owner" => "player-1"}, power: 12}},
        killer(),
        min_rng()
      )

    text = bonus |> SnakeReward.message() |> IO.iodata_to_binary()
    refute String.contains?(text, "江湖阅历")
  end

  test "击杀有主蛇：combat/enemy-died 携带 bonus_prompt 与额外 exp" do
    victim = victim(power: 12)
    final = kill_snake(player(), victim)
    assert final.meta.combat.dead

    assert_receive %Event{topic: "combat/enemy-died", data: data}, 3_000
    assert Map.get(data, :bonus_prompt) == "通过这次猎取毒蛇的经历"
    # 常规奖励 = victim.combat_exp/10 = 50，猎取奖励 exp >= 12
    assert data.exp >= 62
    assert is_integer(Map.get(data, :score))
  end

  test "击杀无主蛇：只有常规奖励，不带 bonus_prompt" do
    victim = victim(owner: "player-2")
    final = kill_snake(player(), victim)
    assert final.meta.combat.dead

    assert_receive %Event{topic: "combat/enemy-died", data: data}, 3_000
    refute Map.has_key?(data, :bonus_prompt)
    assert data.exp == 50
    assert data.potential == 25
  end

  describe "drops/3（蛇类死亡掉落）" do
    defp max_rng_minus_one, do: fn n -> n - 1 end
    defp zero_rng, do: fn _ -> 0 end

    defp snake_with_drops(env \\ %{"is_snake" => 1}) do
      victim = victim(env: env)
      %{victim | meta: Map.put(Map.put(victim.meta, :drop_a, "sherou"), :drop_b, "shedan")}
    end

    test "非蛇：不掉落" do
      assert SnakeReward.drops(%{name: "野猪", meta: %{env: %{}}}, killer()) == []
    end

    test "蛇无 drop_a/b/c：不掉落" do
      victim = victim(env: %{"is_snake" => 1})
      assert SnakeReward.drops(victim, killer()) == []
    end

    test "hunting=0：random(0)=0 <= 10，不掉落" do
      victim = snake_with_drops()
      assert SnakeReward.drops(victim, killer(), zero_rng()) == []
    end

    test "hunting 高，掷出最大值：掉落 item1+sherou 和 item2=shedan" do
      victim = snake_with_drops()
      killer = Map.put(killer(), :skills, %{"hunting" => 100})

      assert SnakeReward.drops(victim, killer, max_rng_minus_one()) == ["sherou", "shedan"]
    end

    test "hunting 仅够过 item1 门槛：只掉落 sherou" do
      victim = snake_with_drops()
      killer = Map.put(killer(), :skills, %{"hunting" => 15})

      assert SnakeReward.drops(victim, killer, max_rng_minus_one()) == ["sherou"]
    end

    test "缺省 rng：按 LPC random 语义掷骰（不崩溃，返回列表）" do
      victim = snake_with_drops()
      killer = Map.put(killer(), :skills, %{"hunting" => 100})

      result = SnakeReward.drops(victim, killer)
      assert is_list(result)
      assert Enum.all?(result, &is_binary/1)
    end
  end
end
