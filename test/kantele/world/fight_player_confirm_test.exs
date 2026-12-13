defmodule Kantele.World.FightPlayerConfirmTest do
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

  defp vitals(qi \\ 5000, max_qi \\ 5000) do
    %Vitals{qi: qi, max_qi: max_qi, jing: 2000, max_jing: 2000}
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

  defp npc(id, name, pid \\ make_ref()) do
    %Character{
      id: id,
      name: name,
      pid: pid,
      room_id: "test:room",
      meta: %NonPlayerMeta{
        zone_id: "test",
        vitals: vitals(),
        stats: Stats.new(),
        combat: Combat.new(),
        combat_config: %NPCConfig{attitude: nil, spawn_room_id: "test:room"},
        guarder: nil,
        engage: nil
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

  describe "玩家对玩家双向确认" do
    test "第一次 fight：拒绝，提示等待同意，不开战" do
      a = player("a", "张三")
      b = player("b", "李四")
      ctx = context(a, b)

      result = CombatEvent.call(ctx, attack_event(a, "李四"))

      # 挑战者收到提示
      assert Enum.any?(output_texts(result), &String.contains?(&1, "必须等对方同意"))
      # 被挑战方收到提示
      assert Enum.any?(output_texts(result), &String.contains?(&1, "请你也对张三下一次 fight 指令"))
      # 不应发送 combat/start
      assert start_events(result) == []
      # pending/fight 已记录：a -> b
      assert Map.get(result.data, "pending/fight", %{})["a"] == "b"
    end

    test "第二次 fight（双向确认）：接受，双方入战" do
      a = player("a", "张三")
      b = player("b", "李四")

      # 第一次：a 挑战 b，b 还没对 a 下 fight → 被拒绝，记录 a -> b
      ctx1 = context(a, b, %{id: "test:room"})
      result1 = CombatEvent.call(ctx1, attack_event(a, "李四"))
      assert start_events(result1) == []
      assert Map.get(result1.data, "pending/fight", %{})["a"] == "b"

      # 第二次：b 挑战 a，此时 a 和 b 互为 pending/fight → 双向确认通过
      ctx2 = context(b, a, %{"id" => "test:room", "pending/fight" => %{"a" => "b", "b" => "a"}})
      result2 = CombatEvent.call(ctx2, attack_event(b, "张三"))

      # 双向确认通过，应发送 2 个 combat/start（双方入战）
      assert length(start_events(result2)) == 2
      # b 的 pending/fight 条目已清理
      assert Map.get(result2.data, "pending/fight", %{})["b"] == nil
    end

    test "旧 pending 取消通知：a 先挑战 b，再挑战 c，b 收到取消通知" do
      a = player("a", "张三")
      b = player("b", "李四")
      c = player("c", "王五")

      # a 已经挑战过 b：context.data 中有 a -> b
      ctx1 = context(a, b, %{"id" => "test:room", "pending/fight" => %{"a" => "b"}})
      result1 = CombatEvent.call(ctx1, attack_event(a, "李四"))
      assert start_events(result1) == []

      # a 再挑战 c：context.data 中已有 a -> b，应通知 b 取消
      ctx2 = %{context(a, c, result1.data) | characters: [a, b, c]}
      result2 = CombatEvent.call(ctx2, attack_event(a, "王五"))

      # b 应收到取消通知
      b_texts = Enum.filter(result2.output, fn {pid, _} -> pid == b.pid end)

      assert Enum.any?(b_texts, fn
               {_pid, %Kalevala.Character.Conn.Text{data: data}} ->
                 String.contains?(IO.iodata_to_binary(data), "取消了和你比试的念头")

               _ ->
                 false
             end)

      # pending/fight 现在应是 a -> c
      assert Map.get(result2.data, "pending/fight", %{})["a"] == "c"
    end

    test "玩家对 NPC fight：不受双向确认影响，走现有决策" do
      a = player("a", "张三")
      t = npc("t", "李四")
      ctx = context(a, t)

      result = CombatEvent.call(ctx, attack_event(a, "李四"))

      # NPC 没有 attitude，decide_fight(nil) -> engage
      assert length(start_events(result)) == 2
    end

    test "can_speak=false 目标：直接 kill 语义，不受双向确认影响" do
      a = player("a", "张三")

      t = %Character{
        id: "t",
        name: "石人",
        pid: make_ref(),
        room_id: "test:room",
        meta: %NonPlayerMeta{
          zone_id: "test",
          vitals: vitals(),
          stats: Stats.new(),
          combat: Combat.new(),
          combat_config: %NPCConfig{attitude: nil, spawn_room_id: "test:room"},
          guarder: nil,
          engage: nil
        },
        attributes: %{"can_speak" => false}
      }

      ctx = context(a, t)

      result = CombatEvent.call(ctx, attack_event(a, "石人"))

      # 不应有挑战文案，直接 combat/start
      refute Enum.any?(output_texts(result), &String.contains?(&1, "领教"))
      assert Enum.any?(result.events, fn {_pid, e} -> e.topic == "combat/start" end)
    end
  end
end
