defmodule Kantele.NPC.QuanzhenBing do
  @moduledoc """
  全真官兵（`d/quanzhen/npc/bing.c::accept_fight`）的接受切磋播报。

  LPC 原文：

      int accept_fight(object me)
      {
              command("say 大爷我正想找人杀呐，今天算你倒霉。\n");
              kill_ob(me);
              return 1;
      }

  UCL `engage.fight.handler = "Kantele.NPC.QuanzhenBing"` 触发本模块，
  向房间广播原句后返回 `:allow`，由上层 `EngageRule.decide/5` 走标准开战链。
  """

  alias Kantele.World.Room

  @accept_line "大爷我正想找人杀呐，今天算你倒霉。"

  def engage_decide(npc, _attacker, "fight") do
    room = %Room{id: Map.get(npc, :room_id)}
    Room.tell_room(room, @accept_line <> "\n")
    :allow
  end

  def engage_decide(_npc, _attacker, _type), do: :allow
end
