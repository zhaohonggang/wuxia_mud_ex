defmodule Kantele.Character.CatcherScanEvent do
  @moduledoc """
  NPC 事件路由适配器：`catcher/scan` 必须落到 `Kantele.World.NpcActions.Catcher`。

  `Kalevala.Event.Router.scope/2` 会把 `module/1` 里的别名强行加上 scope 前缀
  （`Kantele.Character.<Name>`），无法直接注册 `Kantele.World.*` 下的模块；
  这里在 `Kantele.Character` 命名空间提供一个薄委托层。
  """

  defdelegate scan_event(conn, event), to: Kantele.World.NpcActions.Catcher
end
