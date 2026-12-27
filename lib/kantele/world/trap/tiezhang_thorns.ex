defmodule Kantele.World.Trap.TiezhangThorns do
  @moduledoc """
  铁掌山荒草路（hclu/hclu_2/hclu_3/hclu_4）荆棘陷阱。

  LPC 原文（逐房同形）：

      if (dir == "northwest") {   // hclu_2
          write("你的双腿被荆棘刺破，鲜血流了出来。\\n");
          me->receive_damage("qi", 50);
      }
      if (dir == "southdown") {   // hclu_2
          write("你的双腿被荆棘刺破，鲜血流了出来。\\n");
          me->receive_damage("qi", 50);
      }

  hclu_3：northup / southeast；hclu_4：northup / southdown；hclu：northup / southeast。
  四间房的全部已声明出口均带荆棘，不拦移动，只扣 qi 50 并给玩家文案。

  与 LPC 的差异：

  * `write(...)` → `{:text, ...}`（仅行动者可见，由 TrapEvent 渲染）
  * `receive_damage("qi", 50)` → `{:damage, :qi, 50}`（由 TrapEvent 落地）
  * 不阻塞移动：返回 `{:allow, effects}`，玩家照常进入目标房间
  """

  @damage_text "你的双腿被荆棘刺破，鲜血流了出来。\n"

  @doc """
  mover（完整角色）+ 方向 -> `{:allow, effects}`。

  四间荒草路房间的全部出口方向均触发荆棘扣血；其它方向原样放行。
  """
  def evaluate(_mover, dir, _room) do
    effects = [{:text, @damage_text}, {:damage, :qi, 50}]
    {:allow, effects}
  end
end
