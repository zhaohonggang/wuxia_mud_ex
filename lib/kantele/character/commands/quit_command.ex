defmodule Kantele.Character.QuitCommand do
  use Kalevala.Character.Command

  alias Kantele.Character.Pkd
  alias Kantele.Character.QuitView

  def run(conn, _params) do
    # LPC PK_D override("quit", PK_D->check_quit)：比赛中退出按临阵脱逃处理。
    _ = Pkd.check_quit(conn.character)

    conn
    |> assign(:prompt, false)
    |> render(QuitView, "goodbye")
    |> halt()
  end
end
