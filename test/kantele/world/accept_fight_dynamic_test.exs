defmodule Kantele.World.AcceptFightDynamicTest do
  use ExUnit.Case, async: true

  alias Kantele.Character.Combat
  alias Kantele.Character.NPCConfig
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kalevala.Character
  alias Kalevala.World.Room.Context
  alias Kantele.World.Room.CombatEvent
  alias Kalevala.Event

  defp vitals(qi \\ 5000, max_qi \\ 5000, jing \\ 2000, max_jing \\ 2000) do
    %Vitals{qi: qi, max_qi: max_qi, jing: jing, max_jing: max_jing}
  end

  defp player(id, name, pid \\ make_ref()) do
    %Character{
      id: id,
      name: name,
      pid: pid,
      room_id: "test:room",
      meta: %PlayerMeta{
        vitals: vitals(),
        stats: Stats.new(),
        combat: Combat.new(),
        temp: %{}
      },
      attributes: %{"can_speak" => true}
    }
  end

  # npc: id, name, attitude, qi, max_qi, jing, max_jing, engage
  defp npc(
         id,
         name,
         pid \\ make_ref(),
         attitude \\ nil,
         qi \\ 5000,
         max_qi \\ 5000,
         jing \\ 2000,
         max_jing \\ 2000,
         engage \\ nil
       ) do
    %Character{
      id: id,
      name: name,
      pid: pid,
      room_id: "test:room",
      meta: %NonPlayerMeta{
        zone_id: "test",
        vitals: %Vitals{qi: qi, max_qi: max_qi, jing: jing, max_jing: max_jing},
        stats: Stats.new(),
        combat: Combat.new(),
        combat_config: %NPCConfig{attitude: attitude, spawn_room_id: "test:room"},
        guarder: nil,
        engage: engage
      },
      attributes: %{"can_speak" => true}
    }
  end

  defp context(attacker, target, data \\ %{id: "test:room"}) do
    %Context{
      data: data,
      characters: [attacker, target],
      events: [],
      output: []
    }
  end

  defp attack_event(attacker, target_name, type \\ "fight") do
    %Event{
      from_pid: attacker.pid,
      topic: "combat/attack",
      data: %{name: target_name, type: type}
    }
  end

  defp output_texts(ctx) do
    ctx.output
    |> Enum.map(fn
      {_pid, %Kalevala.Character.Conn.Text{data: data}} ->
        data |> IO.iodata_to_binary() |> to_string()

      {_pid, data} when is_binary(data) ->
        data

      _ ->
        nil
    end)
    |> Enum.reject(&is_nil/1)
  end

  defp start_events(ctx) do
    Enum.filter(ctx.events, fn {_pid, e} -> e.topic == "combat/start" end)
  end

  describe "accept_fight 动态判定（LPC inherit/char/npc.c 基类等价）" do
    test "UCL engage.fight.accept: false → 绝对拒绝，不受态度/气血影响" do
      a = player("a", "张三")

      t =
        npc("t", "守卫", make_ref(), "aggressive", 5000, 5000, 2000, 2000, %{
          fight: %{accept: false, msg: "小的不敢！"}
        })

      ctx = context(a, t)

      result = CombatEvent.call(ctx, attack_event(a, "守卫"))

      texts = output_texts(result)
      assert Enum.any?(texts, &String.contains?(&1, "小的不敢"))
      assert start_events(result) == []
    end

    test "UCL accept: true + 气血充足 + aggressive 态度 → 接受开战" do
      a = player("a", "张三")

      t =
        npc("t", "恶人", make_ref(), "aggressive", 5000, 5000, 2000, 2000, %{fight: %{accept: true}})

      ctx = context(a, t)

      result = CombatEvent.call(ctx, attack_event(a, "恶人"))

      assert length(start_events(result)) == 2
    end

    test "UCL accept: true + 气血不足（qi < 75%） → 拒绝，提示疲惫" do
      a = player("a", "张三")
      # qi = 3000/5000 = 60% < 75%
      t =
        npc("t", "疲惫者", make_ref(), "aggressive", 3000, 5000, 2000, 2000, %{
          fight: %{accept: true}
        })

      ctx = context(a, t)

      result = CombatEvent.call(ctx, attack_event(a, "疲惫者"))

      texts = output_texts(result)
      assert Enum.any?(texts, &String.contains?(&1, "疲惫"))
      assert start_events(result) == []
    end

    test "UCL accept: true + friendly 态度 + 气血充足 → 拒战，提示不是对手" do
      a = player("a", "张三")

      t =
        npc("t", "善人", make_ref(), "friendly", 5000, 5000, 2000, 2000, %{fight: %{accept: true}})

      ctx = context(a, t)

      result = CombatEvent.call(ctx, attack_event(a, "善人"))

      texts = output_texts(result)
      assert Enum.any?(texts, &String.contains?(&1, "对手"))
      assert start_events(result) == []
    end

    test "未配置 engage.fight + 气血充足 + peaceful 态度 → 接受开战" do
      a = player("a", "张三")
      t = npc("t", "路人", make_ref(), "peaceful", 5000, 5000, 2000, 2000, nil)
      ctx = context(a, t)

      result = CombatEvent.call(ctx, attack_event(a, "路人"))

      assert length(start_events(result)) == 2
    end

    test "未配置 engage.fight + 气血不足 + peaceful 态度 → 拒绝，提示疲惫" do
      a = player("a", "张三")
      t = npc("t", "路人", make_ref(), "peaceful", 3000, 5000, 2000, 2000, nil)
      ctx = context(a, t)

      result = CombatEvent.call(ctx, attack_event(a, "路人"))

      texts = output_texts(result)
      assert Enum.any?(texts, &String.contains?(&1, "疲惫"))
      assert start_events(result) == []
    end

    test "UCL accept: true + 自定义 msg + 气血充足 + 敌对态度 → 用 UCL msg 开战" do
      a = player("a", "张三")

      t =
        npc("t", "武者", make_ref(), "aggressive", 5000, 5000, 2000, 2000, %{
          fight: %{accept: true, msg: "来的好！咱们就较量一番！"}
        })

      ctx = context(a, t)

      result = CombatEvent.call(ctx, attack_event(a, "武者"))

      texts = output_texts(result)
      assert Enum.any?(texts, &String.contains?(&1, "较量一番"))
      assert length(start_events(result)) == 2
    end

    test "UCL accept: true + 已在战斗中 + 非 heroism → 拒绝，提示以多欺少" do
      a = player("a", "张三")
      # t 已经把 a 列为敌人，模拟已在战斗中
      t_combat = %{Combat.new() | enemies: [%{id: "a", pid: a.pid}]}

      t =
        npc("t", "战斗中者", make_ref(), "aggressive", 5000, 5000, 2000, 2000, %{
          fight: %{accept: true}
        })

      t = %{t | meta: %{t.meta | combat: t_combat}}
      ctx = context(a, t)

      result = CombatEvent.call(ctx, attack_event(a, "战斗中者"))

      texts = output_texts(result)
      assert Enum.any?(texts, &String.contains?(&1, "欺人太甚"))
      assert start_events(result) == []
    end

    test "UCL accept: true + 已在战斗中 + heroism + qi >= 50% → 应战" do
      a = player("a", "张三")
      t_combat = %{Combat.new() | enemies: [%{id: "a", pid: a.pid}]}
      # qi = 3000/5000 = 60% >= 50%，heroism 应战
      t = npc("t", "豪杰", make_ref(), "heroism", 3000, 5000, 2000, 2000, %{fight: %{accept: true}})
      t = %{t | meta: %{t.meta | combat: t_combat}}
      ctx = context(a, t)

      result = CombatEvent.call(ctx, attack_event(a, "豪杰"))

      assert length(start_events(result)) == 2
    end

    test "攻击者 qi 不足（<30% max_qi）→ 前置拒绝，不进入态度判定" do
      # 攻击者 qi = 1000/5000 = 20% < 30%
      a = %Character{
        id: "a",
        name: "张三",
        pid: make_ref(),
        room_id: "test:room",
        meta: %PlayerMeta{
          vitals: %Vitals{qi: 1000, max_qi: 5000, jing: 2000, max_jing: 2000},
          stats: Stats.new(),
          combat: Combat.new(),
          temp: %{}
        },
        attributes: %{"can_speak" => true}
      }

      t =
        npc("t", "守卫", make_ref(), "aggressive", 5000, 5000, 2000, 2000, %{fight: %{accept: true}})

      ctx = context(a, t)

      result = CombatEvent.call(ctx, attack_event(a, "守卫"))

      texts = output_texts(result)
      assert Enum.any?(texts, &String.contains?(&1, "没有力气战斗了"))
      assert start_events(result) == []
    end
  end
end
