defmodule Kantele.Character.InputCommand do
  @moduledoc """
  LPC `cmds/chat/input.c` 等价命令。

  处理处于输入模式的玩家文本；`input <消息>`；无需特殊权限。

  LPC 逻辑：
  1. 若 `me->is_input()` 为假（未处于输入模式），静默忽略（return 1）
  2. 若处于输入模式，调用 `me->receive_input(info[MESSAGE])` 交给输入处理器

  EX 端：
  1. 从 `character.meta.temp` 中读取 `:input_handler` 临时状态
  2. 若无，静默忽略（等价 LPC 未在输入模式）
  3. 若有，将输入文本传给处理器，底层处理器逻辑留待后续补齐
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView

  def run(conn, %{"arg" => arg}) do
    character = conn.character
    temp = character.meta.temp || %{}

    case temp[:input_handler] do
      nil ->
        # 未处于输入模式，静默忽略（等价 LPC !me->is_input()）
        conn

      handler ->
        # 处于输入模式，将输入文本交给处理器
        # LPC me->receive_input(info[MESSAGE])，EX 侧处理器逻辑留待后续补齐
        conn
        |> render(CommandView, "text", %{text: "输入已接收：#{arg}\n（底层输入处理器留待后续补齐）\n"})
        |> prompt(CommandView, "prompt", %{})
    end
  end

  def run(conn, _params) do
    run(conn, %{"arg" => ""})
  end
end
