defmodule Kantele.World.PunishDaemon.Behaviour do
  @moduledoc """
  执法精灵守护进程契約（Behaviour）。

  对应 LPC `adm/daemons/punishd.c`：定时扫描在线玩家，按 `combat/need_punish`
  与 `killer` 条件筛选追杀目标。
  """

  @doc "守护进程提示词"
  @callback prompt() :: String.t()

  @doc "初始化守护进程状态"
  @callback init_state() :: map()

  @doc "立即执行一轮扫描；返回扫描结果"
  @callback scan(state :: map()) :: {:ok, map(), scan_result()}

  @doc "查看守护进程状态"
  @callback status(state :: map()) :: map()

  @type scan_result() :: %{
          punish_targets: list(),
          catch_targets: list(),
          scanned_at: integer()
        }
end
