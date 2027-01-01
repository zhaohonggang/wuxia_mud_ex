defmodule Kantele.World.NpcActions.TiandihuiJoin do
  @moduledoc """
  NPC 私有动作：`join`（天地会入会，`d/kungfu/class/yunlong/tiandihui.h::do_join`）。

  LPC `do_join` 第 1 行即 `return notify_fail("天地会正在清理叛徒，不对外招人。\n");`，
  入会被禁用，后续威望/正邪/帮派/随机堂口等全部不可达。EX 如实复现：
  玩家在任一天地会 NPC 处输入 `join`，均得到「天地会正在清理叛徒，不对外招人。」

  批量注册 8 房间（N5–N10, N19）：
    beijing:qingmu_dating   — 陈近南（总舵主）
    beijing:qingmu_dayuan   — 玄贞道长
    beijing:qingmu_fang1    — 徐天川
    beijing:qingmu_fang2    — 关安基
    beijing:qingmu_fang3    — 樊纲 / 祁彪清 / 风际中
    city:beimen             — 马超兴
    city:duchang            — 胖头陀
    wuguan:guofu_gate       — 武敦儒
  """

  use Kantele.World.NpcAction

  import Kalevala.Character.Conn, only: [render: 4]

  alias Kantele.Character.CommandView

  @not_recruiting "天地会正在清理叛徒，不对外招人。\n"

  @rooms [
    "beijing:qingmu_dating",
    "beijing:qingmu_dayuan",
    "beijing:qingmu_fang1",
    "beijing:qingmu_fang2",
    "beijing:qingmu_fang3",
    "city:beimen",
    "city:duchang",
    "wuguan:guofu_gate"
  ]

  @impl true
  def run(conn, %{room_id: room_id}) when is_binary(room_id) do
    if room_id in @rooms, do: do_join(conn), else: :not_handled
  end

  def run(_conn, _params), do: :not_handled

  defp do_join(conn) do
    notify_fail(conn, @not_recruiting)
  end

  defp notify_fail(conn, text) do
    render(conn, CommandView, "text", %{text: text})
  end
end
