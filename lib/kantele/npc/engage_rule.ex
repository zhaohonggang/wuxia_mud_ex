defmodule Kantele.Npc.EngageRule do
  alias Kantele.World.NpcActions.Helpers

  @moduledoc """
  NPC 开战接受规则（accept_fight / accept_hit / accept_kill）

  由 converter 从 LPC 函数体抽取为 `meta.engage`，结构：

      %{
        fight: %{accept: bool, msg: 台词 | nil, retaliate: bool, spawn: [id]},
        hit:   %{...},
        kill:  %{...}
      }

  `decide/2`：按战斗类型取规则，返回
    - `{:deny, msg}`  明确拒绝（accept=false）
    - `:allow`        无规则或缺省放行
  纯函数，供房间侧 combat/attack 事件接线（room.ex）。
  """

  @doc "战斗类型是否命中拒绝规则；返回 {:deny, msg} 或 :allow"
  def decide(meta, type, name \\ nil) when is_map(meta) do
    do_decide(meta, type, name)
  end

  @doc """
  带 NPC 与攻击者的动态判定（ultra 大宗师 `accept_fight` 按 ask 次数/状态放拒）。

  `handler` 由 UCL `engage.fight.handler` 指定；目前仅
  `Kantele.NPC.Ultra` 实现了 `engage_decide/3`。未配置时与 `decide/3` 完全一致。
  """
  def decide(meta, type, name, npc, attacker) when is_map(meta) do
    case engage_rule(meta, type) do
      %{handler: handler} when is_binary(handler) and not is_nil(npc) and not is_nil(attacker) ->
        case dynamic_decide(handler, npc, attacker, type) do
          {:deny, _} = deny -> deny
          _ -> do_decide(meta, type, name, attacker)
        end

      _ ->
        do_decide(meta, type, name, attacker)
    end
  end

  def decide(_meta, _type, _name, _npc, _attacker), do: :allow

  defp do_decide(meta, type, name, attacker \\ nil) do
    case engage_rule(meta, type) do
      %{accept: false} -> {:deny, deny_msg(meta, type, name, attacker)}
      _ -> :allow
    end
  end

  defp dynamic_decide("Kantele.NPC.Ultra", npc, attacker, type) do
    Kantele.NPC.Ultra.engage_decide(npc, attacker, type)
  end

  # #816 阿紫 accept_kill 六分支状态机（swmuding 标记 / 同门 / 全局原型 / 给鼎）。
  defp dynamic_decide("Kantele.NPC.XingXiuAzi", npc, attacker, type) do
    Kantele.NPC.XingXiuAzi.engage_decide(npc, attacker, type)
  end

  # #963 欧阳克 accept_fight：女性挑战者直接拒绝，男性回落 ::accept_fight。
  defp dynamic_decide("Kantele.NPC.OuyangKe", npc, attacker, type) do
    Kantele.NPC.OuyangKe.engage_decide(npc, attacker, type)
  end

  # #60 田伯光 accept_fight：女性挑战者直接拒绝，男性放行。
  defp dynamic_decide("Kantele.NPC.HengyangTian", npc, attacker, type) do
    Kantele.NPC.HengyangTian.engage_decide(npc, attacker, type)
  end

  # #968 周伯通 accept_fight：四道门 + competition_with（房间侧转 duel）。
  defp dynamic_decide("Kantele.NPC.ZhouBotong", npc, attacker, type) do
    Kantele.NPC.ZhouBotong.engage_decide(npc, attacker, type)
  end

  # 泰山江百胜 accept_fight：fight_times >= 10 拒绝，< 10 放行并启动 checking 循环。
  defp dynamic_decide("Kantele.NPC.Taishan.Jiang", npc, attacker, type) do
    Kantele.NPC.Taishan.Jiang.engage_decide(npc, attacker, type)
  end

  # #9xx 王语嫣 accept_kill：聊天警告 + 段誉 help_girl（返回 :allow，放行至 do_decide）。
  defp dynamic_decide("Kantele.NPC.WangYuyan", npc, attacker, type) do
    Kantele.NPC.WangYuyan.engage_decide(npc, attacker, type)
  end

  # #52 白驼山舞蛇人 / 教练 accept_fight 动态门。
  defp dynamic_decide("Kantele.NPC.BaituoSnaker", npc, attacker, type) do
    Kantele.NPC.BaituoSnaker.engage_decide(npc, attacker, type)
  end

  defp dynamic_decide("Kantele.NPC.BaituoTrainer", npc, attacker, type) do
    Kantele.NPC.BaituoTrainer.engage_decide(npc, attacker, type)
  end

  # #57 全真官兵 accept_fight：接受切磋时播报「大爷我正想找人杀呐…」再 kill_ob。
  defp dynamic_decide("Kantele.NPC.QuanzhenBing", npc, attacker, type) do
    Kantele.NPC.QuanzhenBing.engage_decide(npc, attacker, type)
  end

  # #58 大理士兵 accept_fight：与全真官兵同文案。
  defp dynamic_decide("Kantele.NPC.DaliBing", npc, attacker, type) do
    Kantele.NPC.DaliBing.engage_decide(npc, attacker, type)
  end

  # #58 大理镇南王府段无畏/管家/家丁 accept_fight + checking。
  defp dynamic_decide("Kantele.NPC.DaliDuanFamily", npc, attacker, type) do
    Kantele.NPC.DaliDuanFamily.engage_decide(npc, attacker, type)
  end

  defp dynamic_decide(_, _npc, _attacker, _type), do: :allow

  @doc "是否为 competition 型接受规则（#968 周伯通 accept_fight）"
  def competition?(meta, type) do
    case engage_rule(meta, type) do
      %{accept: true, competition: true} -> true
      _ -> false
    end
  end

  @doc "取战斗类型对应的 engage 规则（fight/hit/kill → engage[type]）"
  def engage_rule(meta, type) do
    case Map.get(meta, :engage) do
      %{} = engage when map_size(engage) > 0 -> Map.get(engage, String.to_atom(type))
      _ -> nil
    end
  end

  defp deny_msg(meta, type, name, attacker \\ nil) do
    case engage_rule(meta, type) do
      %{msg: msg} when is_binary(msg) and msg != "" ->
        respect_title = Helpers.respect(attacker)

        (msg
         |> String.replace("{respect}", respect_title)
         |> String.replace("{nl}", "\n")) <> "\n"

      _ ->
        default_deny_msg(name, type)
    end
  end

  defp default_deny_msg(name, type) do
    name = name || "对方"

    case type do
      "kill" -> "#{name}摇了摇头，道：“你要杀我？”\n"
      "hit" -> "#{name}避开你的攻击，喝道：动什么手！\n"
      _ -> "#{name}摇了摇头，拒绝与你切磋。\n"
    end
  end
end
