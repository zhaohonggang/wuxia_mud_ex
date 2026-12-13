defmodule Kantele.Character.FleeEvent do
  use Kalevala.Character.Event

  def run(conn, %{data: %{exits: []}}), do: conn

  # LPC `GO_CMD->do_flee()` 会读取 me->query_temp("success_flee") 并在成功
  # 逃出时打印。烟雾弹/麝香粉把该文案随事件传来，保持「成功才提示」语义。
  def run(conn, %{data: %{exits: exits, success_flee: text}})
      when is_binary(text) and text != "" and is_list(exits) and exits != [] do
    conn
    |> render(Kantele.Character.CommandView, "text", %{text: text})
    |> request_movement(Enum.random(exits))
  end

  def run(conn, %{data: %{exits: exits}}) do
    exit_name = Enum.random(exits)
    request_movement(conn, exit_name)
  end
end
