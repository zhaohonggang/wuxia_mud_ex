defmodule Kantele.Character.DongfangKuihuaEvent do
  @moduledoc """
  东方不败「葵花魔功」演示链的玩家侧定时步进（LPC `call_out("teach_kuihua", ...)`）。

  `Kantele.World.InquiryHandlers.DongfangKuihua.start_chain/5` 把下一拍事件
  投到玩家进程；本模块只做路由，实际状态变更与文案都在玩家进程的
  `Kantele.World.InquiryHandlers.DongfangKuihua.step/2` 中完成。
  """

  use Kalevala.Character.Event

  alias Kantele.World.InquiryHandlers.DongfangKuihua

  @doc "topic: character/dongfang_kuihua_step -> step/2"
  def step(conn, event), do: DongfangKuihua.step(conn, event)
end
