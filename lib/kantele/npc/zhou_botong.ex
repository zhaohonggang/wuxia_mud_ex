defmodule Kantele.NPC.ZhouBotong do
  @moduledoc """
  周伯通 `accept_fight`（LPC `kungfu/class/quanzhen/zhou.c:264-304`）。

  LPC 原文门序：

  1. `is_fighting()` → “你先别急，我打完这架就来领教你的。” return -1；
  2. `ob->query("combat_exp") < 500000` → “你还是先把功夫练好了再说吧。” return -1；
  3. `qi<5000 || jing<3000 || neili<6000` → “我现在太累了…” return -1；
  4. 玩家已有 `can_learn/zuoyou-hubo/zhou` → “好，那咱们就再玩玩。” return 1；
  5. 否则 “大喜…来比划比划！” → `competition_with(ob)` return -1。

  ex 的 `EngageRule` 只表达 allow/deny；房间侧在 UCL `competition=true` 时把
  allow 的 fight 转为 duel，双方写 competitor，NPC 倒地由 `CombatEvent` 走
  `competition_lost/3` 发左右互搏奖励。
  """

  alias Kantele.Character.Combat
  alias Kantele.World.Room
  alias Kantele.World.NpcActions.Helpers

  @mark "can_learn/zuoyou-hubo/zhou"

  def engage_decide(npc, attacker, "fight") do
    cond do
      Combat.fighting?(Map.get(npc.meta, :combat) || Combat.new()) ->
        deny(npc, "叫道：你先别急，我打完这架就来领教你的。")

      combat_exp(attacker) < 500_000 ->
        deny(npc, "嘻嘻一笑，对#{attacker.name}道：你还是先把功夫练好了再说吧。")

      tired?(npc) ->
        deny(npc, "摇摇头对#{attacker.name}道：我现在太累了，待我歇会儿再说吧。")

      marked?(attacker) ->
        broadcast(npc, "#{npc.name}对#{attacker.name}道：好，那咱们就再玩玩。\n")
        :allow

      true ->
        broadcast(npc, "#{npc.name}大喜道：好好好！我正手痒痒，咱们来比划比划！\n")
        :allow
    end
  end

  def engage_decide(_npc, _attacker, _type), do: :allow

  defp deny(npc, text) do
    broadcast(npc, "#{npc.name}#{text}\n")
    {:deny, ""}
  end

  defp broadcast(%{room_id: room_id}, text) when is_binary(room_id) do
    Room.tell_room(%Room{id: room_id}, text)
  end

  defp broadcast(_npc, _text), do: :ok

  defp combat_exp(%{meta: %{stats: %{combat_exp: exp}}}) when is_integer(exp), do: exp
  defp combat_exp(_attacker), do: 0

  defp tired?(%{meta: %{vitals: vitals}}) do
    (Map.get(vitals, :qi) || 0) < 5_000 or
      (Map.get(vitals, :jing) || 0) < 3_000 or
      (Map.get(vitals, :neili) || 0) < 6_000
  end

  defp tired?(_npc), do: false

  defp marked?(%{meta: %{marks: marks}}) when is_map(marks) do
    Map.get(marks, @mark) || Map.get(marks, String.to_atom(@mark))
  end

  defp marked?(_attacker), do: false

  # 保留给未来 win() 文案/调试；当前 reward 由 CombatEvent 统一结算。
  def respect(attacker), do: Helpers.respect(attacker)
end
