defmodule Kantele.NPC.Taishan.Jiang do
  @moduledoc """
  江百胜 `accept_fight` / `checking`（LPC `d/taishan/npc/jiang.c`）。

  LPC 源（已回源核对）：

      int accept_fight(object ob)
      {
          if (me->query("fight_times") >= 10)
          {
              notify_fail("江百胜说道：看来你小子跟我还差着一大截呢，回去练上十年再来吧！\n");
              return 0;
          }
          me->add("fight_times", 1);
          call_out("checking", 1);
          return ::accept_fight(ob);
      }

      void checking()
      {
          object ob;
          if (!present(ob, environment())) return;
          if (me->is_fighting())
          {
              if (me->query("qi") * 100 / me->query("max_qi") <= 80)
              {
                  me->set("qi", me->query("max_qi"));
                  me->set("jing", me->query("max_jing"));
                  me->set("neili", me->query("max_neili"));
                  say("江百胜所述： 魏盟主泽被天下，福济苍生， 他老人家算无遗策，功无不克，克无不胜！\n");
                  say("江百胜所述： 魏盟主一句话，属下办事戳力，勇往直前！ 冰天雪地往里闯，刀山火海就敢去！\n");
                  message_vision("江百胜说完，全身不知打哪里冒出来的一股力气，不但功力尽复，拳力也威猛好多倍！\n", me);
              }
          }
          call_out("checking", 1);
      }

  ## 移植要点

  - UCL `engage.fight.handler = "Kantele.NPC.Taishan.Jiang"`，由
    `Kantele.Npc.EngageRule.decide/5` 调用 `engage_decide/3`。
  - `fight_times` 存于 `npc.meta.temp["fight_times"]`，≥ 10 时拒绝。
  - `checking` 由 `CallOut.schedule/5` 定时投递（LPC 心跳 ≈ 1s/拍），在 NPC 进程
    内运行，可读写 NPC 的 `conn` 与 `meta`。
  - qi ≤ 80% max_qi 时恢复满状态并播报三段文案（say ×2 + message_vision ×1）。
  - `checking` 自身每 1 秒重新调度，形成 LPC `call_out("checking", 1)` 的循环。
  """

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.World.NpcActions.CallOut
  alias Kantele.World.Room
  alias Kantele.Character.Records
  alias Kantele.Character.Vitals

  @fight_times_limit 10
  @qi_restore_pct 0.8

  @deny_msg "江百胜说道：看来你小子跟我还差着一大截呢，回去练上十年再来吧！\n"
  @say_msg1 "江百胜说道： 魏盟主泽被天下，福济苍生， 他老人家算无遗策，功无不克，克无不胜！\n"
  @say_msg2 "江百胜说道： 魏盟主一句话，属下办事戳力，勇往直前！ 冰天雪地往里闯，刀山火海就敢去！\n"
  @vision_msg "江百胜说完，全身不知打哪里冒出来的一股力气，不但功力尽复，拳力也威猛好多倍！\n"

  @doc "返回 `{:deny, msg}` 或 `:allow`（供 Kantele.Npc.EngageRule.decide/5 调用）"
  def engage_decide(npc, _attacker, "fight") do
    fight_times = fight_times_of(npc)

    cond do
      fight_times >= @fight_times_limit ->
        {:deny, @deny_msg}

      true ->
        # LPC `call_out("checking", 1)`：启动 qi 循环恢复定时器
        CallOut.schedule(npc, __MODULE__, :checking, 1, [])
        :allow
    end
  end

  def engage_decide(_npc, _attacker, _type), do: :allow

  @doc "LPC `checking()`：qi ≤ 80% 时恢复满状态，并每 1 秒自行重调度。"
  def checking(conn, _args) do
    npc = conn.character

    # LPC `me->add("fight_times", 1)`：首次 checking 时计入（accept_fight 已放行）
    conn = maybe_increment_fight_times(conn)

    npc = conn.character

    if fighting?(npc) and qi_low?(npc) do
      conn = restore_full_vitals(conn)
      broadcast_jiang(conn)
    end

    # LPC `call_out("checking", 1)`：循环
    CallOut.schedule(conn.character, __MODULE__, :checking, 1, [])
    conn
  end

  # ---- 私有辅助 ----

  defp fight_times_of(%{meta: %{temp: temp}}) when is_map(temp) do
    Map.get(temp, "fight_times", 0)
  end

  defp fight_times_of(_), do: 0

  defp maybe_increment_fight_times(conn) do
    npc = conn.character
    temp = Map.get(npc.meta || %{}, :temp, %{})
    fight_times = Map.get(temp, "fight_times", 0)

    # 仅首次（fight_times == 0）计入，避免 checking 循环中重复累加；
    # accept_fight 的 +1 语义在此体现。
    if fight_times == 0 do
      new_temp = Map.put(temp, "fight_times", 1)
      new_meta = %{npc.meta | temp: new_temp}
      new_npc = %{npc | meta: new_meta}
      Records.save(new_npc)
      put_character(conn, new_npc)
    else
      conn
    end
  end

  defp fighting?(npc) do
    case Map.get(Map.get(npc, :meta, %{}), :combat) do
      %Kantele.Character.Combat{enemies: enemies} when is_list(enemies) ->
        not Enum.empty?(enemies)

      _ ->
        false
    end
  end

  defp qi_low?(npc) do
    vitals = Map.get(npc.meta || %{}, :vitals) || Kantele.Character.Vitals.new()
    qi = Map.get(vitals, :qi, 0)
    max_qi = Map.get(vitals, :max_qi, 0)
    max_qi > 0 and qi <= max_qi * @qi_restore_pct
  end

  defp restore_full_vitals(conn) do
    npc = conn.character
    vitals = Map.get(npc.meta || %{}, :vitals) || Kantele.Character.Vitals.new()
    max_qi = Map.get(vitals, :max_qi, 0)
    max_jing = Map.get(vitals, :max_jing, 0)
    max_neili = Map.get(vitals, :max_neili, 0)

    new_vitals = %Kantele.Character.Vitals{
      vitals
      | qi: max_qi,
        jing: max_jing,
        neili: max_neili
    }

    new_meta = %{npc.meta | vitals: new_vitals}
    new_npc = %{npc | meta: new_meta}
    Records.save(new_npc)
    put_character(conn, new_npc)
  end

  defp broadcast_jiang(conn) do
    npc = conn.character
    room_id = npc.room_id
    text = @say_msg1 <> @say_msg2 <> @vision_msg

    if is_binary(room_id) do
      Room.tell_room(%{id: room_id}, text)
    end

    conn
  end
end
