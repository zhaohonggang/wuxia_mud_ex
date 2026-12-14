defmodule Kantele.Character.AdminKickoutEvent do
  @moduledoc """
  LPC `cmds/arch/kickout.c` 的目标侧执行端。

  命令进程只发 `admin/kickout` 事件；目标在自己的 Foreman 进程内落盘、
  写审计日志、收到 LPC 文案并断线，避免跨进程直接终止别人的连接。
  """

  use Kalevala.Character.Event

  import Kalevala.Character.Conn, only: [halt: 1, render: 4]

  alias Kantele.Character.{CommandView, Records}

  @log_file "data/logs/kickout_player.log"

  def run(conn, %{data: data}) do
    from = Map.get(data, :from) || "未知巫师"
    target = conn.character

    Records.save(target)
    log_path = Map.get(conn.private || %{}, :kickout_log_file, @log_file)
    log_kickout(log_path, from, target)

    conn
    |> render(CommandView, "text", %{text: "你被#{from}踢了出去。\n"})
    |> halt()
  end

  defp log_kickout(path, from, target) do
    File.mkdir_p!(Path.dirname(path))

    line =
      "#{DateTime.utc_now() |> DateTime.to_iso8601()} #{from} kickout #{target.name} (#{target.id})\n"

    File.write(path, line, [:append])
  rescue
    _ -> :ok
  end
end
