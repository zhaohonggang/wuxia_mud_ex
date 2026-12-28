defmodule Kantele.World.DaliXiaoerAccept do
  @moduledoc """
  #58 大理喜州客店店小二 `accept_object/2`（`d/dali/npc/xiaoer.c`）。

  LPC 原文与 `d/hangzhou/npc/xiaoer.c` 完全一致：

      if (ob->query("money_id") && ob->value() >= 500)
      {
              tell_object(who, "小二一哈腰，说道：多谢您老，客官请上楼歇息。\\n");
              who->set_temp("rent_paid",1);
              return 1;
      }
      return 0;

  直接复用 `Kantele.World.HangzhouXiaoerAccept` 的四道钱币判定与 `temp_set`，
  对齐 `dali:kedian` 的 `rent_paid` 上楼/西出门禁与 `dali:kedian2` 的 `out` 离房清除。
  """

  def handle(conn, npc, item_instance, data, from_name) do
    Kantele.World.HangzhouXiaoerAccept.handle(conn, npc, item_instance, data, from_name)
  end
end
