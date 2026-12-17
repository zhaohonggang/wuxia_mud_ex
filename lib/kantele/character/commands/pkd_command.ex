defmodule Kantele.Character.PkdCommand do
  @moduledoc """
  屠人场命令：`pkd`

  对应 LPC `cmds/usr/pkd.c`。

  用法：
  - `pkd`：显示赛事状态与全部竞争者
  - `pkd join`：报名参加屠人大赛（需 state == :ready）
  - `pkd quit`：退赛

  依赖 `Kantele.Character.Pkd` daemon（PK_D）。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.Character.Pkd
  alias Kantele.Util.ChineseNumber

  @subcommands ~w[join quit]

  def run(conn, %{"rest" => rest}) when is_binary(rest) do
    rest = String.trim(rest)

    case String.split(rest, " ") do
      [subcommand] when subcommand in @subcommands ->
        Pkd.ensure!()
        handle_subcommand(conn, subcommand)

      [] ->
        show_status(conn)

      _ ->
        conn
        |> render(CommandView, "text", %{text: "指令格式：pkd | pkd join | pkd quit\n"})
        |> prompt(CommandView, "prompt", %{})
    end
  end

  def run(conn, %{"command" => "pkd"}) do
    show_status(conn)
  end

  def run(conn, %{}) do
    show_status(conn)
  end

  # ---- 显示赛事状态（LPC cmds/usr/pkd.c:7-49）----

  defp show_status(conn) do
    Pkd.ensure!()

    text =
      if Pkd.is_ready() do
        "现在正在报名呢，等会儿再说。\n"
      else
        competitor_status(conn, Pkd.query_all_competitor())
      end

    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp competitor_status(_conn, competitors) when competitors == [] do
    if Pkd.is_pking() do
      "无法和 PK DAEMON 进行正常的联系。\n"
    else
      "现在屠人场内并没有什么人。\n"
    end
  end

  defp competitor_status(conn, competitors) do
    case Enum.reject(competitors, &(&1.id == conn.character.id)) do
      [] -> "现在屠人场中只有你一个人了。\n"
      others -> format_competitors(others)
    end
  end

  defp format_competitors(others) do
    header =
      "现在屠人场中除了你还剩下#{ChineseNumber.to_chinese(length(others))}人，他们是：\n" <>
        "≡----------------------------------------------------------------------≡\n"

    rows =
      others
      |> Enum.with_index()
      |> Enum.map_join(fn {competitor, index} ->
        "#{String.pad_trailing("#{competitor.name}(#{competitor.id})", 20)}" <>
          if(rem(index + 1, 4) == 0, do: "\n", else: "")
      end)

    tail = if rem(length(others), 4) == 0, do: "", else: "\n"

    header <>
      rows <> tail <> "≡----------------------------------------------------------------------≡\n"
  end

  # ---- 子命令处理 ----

  defp handle_subcommand(conn, "join") do
    character = conn.character

    case Pkd.reject_join(character) do
      nil ->
        case Pkd.join(character) do
          {:ok, :joined} ->
            conn
            |> render(CommandView, "text", %{text: "你已成功报名屠人大赛，请耐心等待比赛开始。\n"})
            |> prompt(CommandView, "prompt", %{})

          {:error, msg} ->
            conn
            |> render(CommandView, "text", %{text: "#{msg}\n"})
            |> prompt(CommandView, "prompt", %{})
        end

      msg ->
        conn
        |> render(CommandView, "text", %{text: "#{msg}\n"})
        |> prompt(CommandView, "prompt", %{})
    end
  end

  defp handle_subcommand(conn, "quit") do
    character = conn.character

    case Pkd.quit(character) do
      {:ok, :quit} ->
        conn
        |> render(CommandView, "text", %{text: "你已退出屠人大赛报名。\n"})
        |> prompt(CommandView, "prompt", %{})
    end
  end
end
