defmodule Kantele.World.Trap.QuanzhouXijieGuard do
  @moduledoc """
  泉州西街 `valid_leave`（`d/quanzhou/xijie.c`）：男玩家非巫师不得向西进杂货铺。

  ```c
  if (dir == "west" && ((string)me->query("gender") == "男性") && !wizardp(me))
      return notify_fail("你个大老爷们儿去那干嘛！！\\n");
  ```

  原 UCL 内联条件含 `(string)me->query('gender')` 与 `wizardp(me)`，
  `LpcCondition` 无法求值；改为 trap 函数引用，由本模块完整判定。
  """

  alias Kantele.Admin.Access

  @block_msg "你个大老爷们儿去那干嘛！！\n"

  def evaluate(%{meta: meta} = mover, dir) do
    env = Map.get(meta, :env) || %{}
    gender = env[:gender] || env["gender"]

    cond do
      dir != "west" -> {:allow, []}
      gender != "男性" -> {:allow, []}
      Access.wizardp(mover) -> {:allow, []}
      true -> {:block, @block_msg, []}
    end
  end

  def evaluate(_, _), do: {:allow, []}
end
