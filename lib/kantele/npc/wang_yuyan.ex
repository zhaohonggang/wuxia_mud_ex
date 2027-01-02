defmodule Kantele.NPC.WangYuyan do
  @moduledoc """
  王语嫣 `accept_kill`（LPC d/xiaoyao/npc/wangyuyan.c）。

  LPC 原文：

      int accept_kill(object ob)
      {
          if (ob->is_killing(this_object())) return 0;
          if (living(this_object()))
              command("chat 不好啦！这位" + RANK_D->query_respect(ob) + "要行凶杀人啊！");
          if (duan = present("duan yu", environment(me)))
              duan->help_girl(ob);
          return 1;
      }

  ex 中：`engage.kill.accept = true` 已在 UCL 中配置。本模块作为 `EngageRule`
  动态 handler（`engage.kill.handler = "Kantele.NPC.WangYuyan"`），负责：

  1. 向房间广播聊天警告（使用 `Helpers.respect/1` 计算敬称）；
  2. 查找房间内段誉，若在场则广播“段誉冲上前来保护”文案。
     `help_girl` 的战斗接入（段誉对攻击者发起 combat）留待后续补齐。

  handler 返回 `:allow`，交由 `do_decide/3` 按 `accept = true` 放行。
  """

  alias Kantele.World.Room
  alias Kantele.World.NpcActions.Helpers

  @npc_name "王语嫣"
  @duan_name "段誉"

  def engage_decide(npc, attacker, "kill") do
    # LPC: command('chat 不好啦！这位<respect>要行凶杀人啊！')
    respect = Helpers.respect(attacker)

    Room.tell_room(
      %Room{id: npc.room_id},
      "#{@npc_name}惊叫道：不好啦！这位#{respect}要行凶杀人啊！\n"
    )

    # LPC: if (duan = present("duan yu", environment(me))) duan->help_girl(ob);
    duan = find_duan_yu(npc.room_id)

    if duan do
      Room.tell_room(
        %Room{id: npc.room_id},
        "#{@duan_name}大叫一声，冲上前来保护#{@npc_name}。\n"
      )
    end

    :allow
  end

  def engage_decide(_npc, _attacker, _type), do: :allow

  defp find_duan_yu(room_id) do
    Room.npc_characters_by_id(room_id)
    |> Enum.find(fn c ->
      name = to_string(Map.get(c, :name) || "") |> String.downcase()
      name == "段誉" or String.contains?(name, "duan yu")
    end)
  end
end
