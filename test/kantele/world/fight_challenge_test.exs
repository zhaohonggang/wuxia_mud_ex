defmodule Kantele.World.FightChallengeTest do
  use ExUnit.Case, async: true

  alias Kantele.Character.Combat
  alias Kantele.Character.NPCConfig
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kalevala.Character
  alias Kalevala.World.Room.Context
  alias Kantele.World.Room.CombatEvent
  alias Kalevala.Event

  defp vitals(qi \\ 5000, max_qi \\ 5000, jing \\ 2000, max_jing \\ 2000) do
    %Vitals{qi: qi, max_qi: max_qi, jing: jing, max_jing: max_jing}
  end

  defp player(id, name, qi \\ 5000, max_qi \\ 5000, pid \\ self()) do
    %Character{
      id: id,
      name: name,
      pid: pid,
      room_id: "test:room",
      meta: %NonPlayerMeta{
        zone_id: "test",
        vitals: vitals(qi, max_qi),
        stats: Stats.new(),
        combat: Combat.new()
      },
      attributes: %{"can_speak" => true}
    }
  end

  defp npc(id, name, attitude \\ nil, qi \\ 5000, max_qi \\ 5000, pid \\ make_ref()) do
    %Character{
      id: id,
      name: name,
      pid: pid,
      room_id: "test:room",
      meta: %NonPlayerMeta{
        zone_id: "test",
        vitals: vitals(qi, max_qi),
        stats: Stats.new(),
        combat: Combat.new(),
        combat_config: %NPCConfig{attitude: attitude, spawn_room_id: "test:room"},
        guarder: nil,
        engage: nil
      },
      attributes: %{"can_speak" => true}
    }
  end

  defp context(attacker, target) do
    %Context{
      data: %{id: "test:room"},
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
    |> Enum.filter(fn {_pid, _event} -> true end)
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

  describe "fight 前置检查" do
    test "qi 不足（<30% max_qi）拒绝开战" do
      # qi 20% < 30%
      a = player("a", "张三", 1000, 5000)
      t = npc("t", "李四")
      ctx = context(a, t)

      result = CombatEvent.call(ctx, attack_event(a, "李四"))

      assert output_texts(result) == ["你现在没有力气战斗了。\n"]
      # 不应发送 combat/start 事件
      start_events = Enum.filter(result.events, fn {_pid, e} -> e.topic == "combat/start" end)
      assert start_events == []
    end

    test "qi 正好 30% 不拒绝（边界值）" do
      # qi 30% = 30%，不小于 30%
      a = player("a", "张三", 1500, 5000)
      t = npc("t", "李四")
      ctx = context(a, t)

      result = CombatEvent.call(ctx, attack_event(a, "李四"))

      # 应该继续进入 cond（无 qi 不足错误），由于 target 没有 attitude，decide_fight(nil) -> engage
      assert Enum.any?(result.events, fn {_pid, e} -> e.topic == "combat/start" end)
    end

    test "攻击自己 -> 拒绝，提示不能攻击自己" do
      a = player("a", "张三", 5000, 5000)
      ctx = context(a, a)

      result = CombatEvent.call(ctx, attack_event(a, "张三"))

      assert output_texts(result) == ["你不能攻击自己。\n"]
      start_events = Enum.filter(result.events, fn {_pid, e} -> e.topic == "combat/start" end)
      assert start_events == []
    end

    test "目标已在攻击者战斗列表中 -> 加油加油加油" do
      a = player("a", "张三", 5000, 5000)
      t = npc("t", "李四")
      # 将 target 加入 attacker 的 combat.enemies
      {a_combat, _added} =
        Combat.add_enemy(a.meta.combat, %{
          id: t.id,
          pid: t.pid,
          name: t.name,
          room_id: t.room_id
        })

      a = %{a | meta: %{a.meta | combat: a_combat}}
      ctx = context(a, t)

      result = CombatEvent.call(ctx, attack_event(a, "李四"))

      assert output_texts(result) == ["加油！加油！加油！\n"]
      start_events = Enum.filter(result.events, fn {_pid, e} -> e.topic == "combat/start" end)
      assert start_events == []
    end
  end

  describe "fight 挑战文案广播" do
    test "can_speak=true 目标，广播挑战文案并进入战斗" do
      a = player("a", "张三", 5000, 5000)
      # 无 attitude，decide_fight(nil) -> engage
      t = npc("t", "李四", nil, 5000, 5000)
      ctx = context(a, t)

      result = CombatEvent.call(ctx, attack_event(a, "李四"))

      texts = output_texts(result)
      # 挑战文案应包含 "$N对著$n" 替换后的内容
      assert Enum.any?(texts, &String.contains?(&1, "对著"))
      assert Enum.any?(texts, &String.contains?(&1, "领教"))
      assert Enum.any?(texts, &String.contains?(&1, "高招"))

      # 应发送 combat/start 事件（双方入战）
      start_events = Enum.filter(result.events, fn {_pid, e} -> e.topic == "combat/start" end)
      assert length(start_events) == 2
    end

    test "挑战文案对攻击者视角：$N->你" do
      a = player("a", "张三", 5000, 5000)
      t = npc("t", "李四", nil, 5000, 5000)
      ctx = context(a, t)

      result = CombatEvent.call(ctx, attack_event(a, "李四"))

      # 攻击者收到的文案中，$N 应替换为 "你"
      attacker_texts = Enum.filter(result.output, fn {pid, _} -> pid == a.pid end)

      assert Enum.any?(attacker_texts, fn
               {_pid, %Kalevala.Character.Conn.Text{data: data}} ->
                 String.contains?(IO.iodata_to_binary(data), "你对著")

               _ ->
                 false
             end)
    end

    test "挑战文案对目标视角：$n->你" do
      a = player("a", "张三", 5000, 5000)
      t = npc("t", "李四", nil, 5000, 5000)
      ctx = context(a, t)

      result = CombatEvent.call(ctx, attack_event(a, "李四"))

      target_texts = Enum.filter(result.output, fn {pid, _} -> pid == t.pid end)

      assert Enum.any?(target_texts, fn
               {_pid, %Kalevala.Character.Conn.Text{data: data}} ->
                 String.contains?(IO.iodata_to_binary(data), "对著你")

               _ ->
                 false
             end)
    end
  end

  describe "can_speak=false 目标" do
    test "不会说话的目标直接 kill 语义开战（跳过挑战）" do
      a = player("a", "张三", 5000, 5000)

      t = %Character{
        id: "t",
        name: "石人",
        pid: make_ref(),
        room_id: "test:room",
        meta: %NonPlayerMeta{
          zone_id: "test",
          vitals: vitals(),
          stats: Stats.new(),
          combat: Combat.new()
        },
        attributes: %{"can_speak" => false}
      }

      ctx = context(a, t)

      result = CombatEvent.call(ctx, attack_event(a, "石人"))

      # 不应有挑战文案，直接 combat/start（kill 语义）
      refute Enum.any?(output_texts(result), &String.contains?(&1, "领教"))
      assert Enum.any?(result.events, fn {_pid, e} -> e.topic == "combat/start" end)
    end
  end

  describe "guarder 拒绝 fight" do
    test "守卫对外门派 fight 拒绝，不开战" do
      a = player("a", "张三", 5000, 5000)

      t = %Character{
        id: "t",
        name: "门卫",
        pid: make_ref(),
        room_id: "test:room",
        meta: %NonPlayerMeta{
          zone_id: "test",
          vitals: vitals(),
          stats: Stats.new(),
          combat: Combat.new(),
          combat_config: %NPCConfig{attitude: "aggressive", spawn_room_id: "test:room"},
          guarder: %{family: "少林派", msgs: %{refuse_fight: "我现在没空。"}},
          engage: nil
        },
        attributes: %{"can_speak" => true}
      }

      # 攻击者不是少林派
      a = %{a | meta: %{a.meta | family: %{name: "丐帮"}}}
      ctx = context(a, t)

      result = CombatEvent.call(ctx, attack_event(a, "门卫"))

      # guarder 应拒绝，输出拒绝文案，不发 combat/start
      assert Enum.any?(output_texts(result), &String.contains?(&1, "没空"))
      start_events = Enum.filter(result.events, fn {_pid, e} -> e.topic == "combat/start" end)
      assert start_events == []
    end
  end
end
