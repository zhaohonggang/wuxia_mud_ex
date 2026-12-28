defmodule Kantele.NPC.HengyangTian do
  @moduledoc """
  田伯光（`d/hengyang/npc/tian.c`）的 `accept_fight`（拒绝女性挑战者）。

  LPC 原文：

      int accept_fight(object ob)
      {
          if ((string)ob->query("gender") == "女性") {
              write(CYN "田伯光笑道：花姑娘？杀了太可惜了的。\\n" NOR);
              return 0;
          }
          return 1;
      }

  与 `Kantele.NPC.OuyangKe` 同型：女性返回 `{:deny, msg}`，其余 `:allow`
  继续走 `engage.fight` 的普通判定。
  """

  @doc "返回 `{:deny, msg}` 或 `:allow`（供 `Kantele.Npc.EngageRule.decide/5` 调用）"
  def engage_decide(_npc, attacker, "fight") do
    if gender_of(attacker) == "女性" do
      {:deny, "田伯光笑道：花姑娘？杀了太可惜了的。\n"}
    else
      :allow
    end
  end

  def engage_decide(_npc, _attacker, _type), do: :allow

  defp gender_of(%{meta: %{env: env}}) when is_map(env) do
    Map.get(env, "gender") || Map.get(env, :gender)
  end

  defp gender_of(%{meta: %{gender: gender}}) when is_binary(gender), do: gender
  defp gender_of(_character), do: nil
end
