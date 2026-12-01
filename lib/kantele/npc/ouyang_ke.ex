defmodule Kantele.NPC.OuyangKe do
  @moduledoc """
  欧阳克 `accept_fight`（LPC `kungfu/class/ouyang/ouyangke.c:162-172`）
  与 `do_back` 定时回调（同文件 `325-341`）。

  LPC 原文：

      int accept_fight(object ob)
      {
          if ((string)ob->query("gender") == "女性")
          {
              message_vision(CYN "欧阳克摆摆手说道：这位" +
                             RANK_D->query_respect(ob) +
                             CYN "，我怎能欺负女孩子呢！\\n" NOR, ob);
              return 0;
          }
          return ::accept_fight(ob);
      }

  女性挑战者由本模块直接拒绝；男性返回 `:allow`，继续走 `engage.fight`
  的普通 `accept=true` 与 NPC attitude 分支（等价于 LPC `::accept_fight(ob)`）。

  `do_back` 由 `Kantele.World.OuyangkeAccept.schedule_do_back/2` 定时投递
  `npc/ouyangke_do_back`，本模块只做事件入口转发（逻辑在 OuyangkeAccept 里，
  与 accept_object 同源，便于一处维护）。
  """

  alias Kantele.World.NpcActions.Helpers

  @doc "返回 `{:deny, msg}` 或 `:allow`（供 Kantele.Npc.EngageRule.decide/5 调用）"
  def engage_decide(_npc, attacker, "fight") do
    if gender_of(attacker) == "女性" do
      {:deny, "欧阳克摆摆手说道：这位#{Helpers.respect(attacker)}，我怎能欺负女孩子呢！\n"}
    else
      :allow
    end
  end

  def engage_decide(_npc, _attacker, _type), do: :allow

  @doc "`npc/ouyangke_do_back` 事件入口（LPC `do_back()`）。"
  def do_back(conn, _event), do: Kantele.World.OuyangkeAccept.do_back(conn)

  defp gender_of(%{meta: %{env: env}}) when is_map(env) do
    Map.get(env, "gender") || Map.get(env, :gender)
  end

  defp gender_of(%{meta: %{gender: gender}}) when is_binary(gender), do: gender
  defp gender_of(_character), do: nil
end
