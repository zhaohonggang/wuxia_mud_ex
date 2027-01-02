defmodule Kantele.Character.PiqueCommand do
  @moduledoc """
  激怒设置命令：`pique` / `jianu`（LPC `cmds/skill/pique.c`，`jianu.alias` → `pique`）

  设定「每一击投入几点愤怒值伤敌」。愤怒值由 `Kantele.Combat.Craze` 管理：
  实际消耗发生在 `combatd.c:684-696` 的命中结算（`Kantele.Combat.Engine`）。

  ## 上限公式（逐行照抄 pique.c:8-12）

      if (me->query("special_skill/wrath"))
          max = me->query_max_craze() / 70;
      else
          max = me->query_max_craze() / 100;

  `max < 1`（非「光明磊落/心狠手辣/国士无双」三种人格）直接拒绝。

  ## 存储

  `me->set("jianu", pts)` 是 **dbase 顶层键**，落盘。EX 对应 `meta.env[:jianu]`
  （`records.ex save` 写 `env: meta.env`），读写统一走 `Craze.jianu/1` /
  `Craze.put_jianu/2` / `Craze.delete_jianu/1`。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.Combat.Craze

  def run(conn, params) do
    character = conn.character
    arg = params["arg"] || ""
    max_pts = Craze.pique_max(character)

    # pique.c:13-14：人格不合（三种人格之外，query_max_craze()==0）直接拒绝
    if max_pts < 1 do
      fail(conn, "你的性格不合，无法使用愤怒攻击。\n")
    else
      do_run(conn, character, arg, max_pts)
    end
  end

  def run_bare(conn, %{}) do
    run(conn, %{})
  end

  defp do_run(conn, character, arg, max_pts) do
    case parse_arg(arg) do
      {:ok, :none} ->
        do_set(conn, character, 0)

      {:ok, :max} ->
        do_set(conn, character, max_pts)

      {:ok, :half} ->
        do_set(conn, character, div(max_pts, 2))

      {:ok, pts} when is_integer(pts) and pts < 0 ->
        # pique.c:35-38
        fail(conn, "你只能用 none 表示不用愤怒，或数字表示每一击用几点愤怒值。\n")

      {:ok, pts} when is_integer(pts) ->
        if pts > max_pts do
          # pique.c:40-41
          fail(conn, "你最多只能用#{chinese_number(max_pts)}点愤怒值伤敌。\n")
        else
          do_set(conn, character, pts)
        end

      :error ->
        # pique.c:17-24
        fail(
          conn,
          "指令格式：pique|jianu <使出几点愤怒值伤敌>|max|half|none\n" <>
            "你现在最多能用#{chinese_number(max_pts)}点愤怒值伤敌。\n"
        )
    end
  end

  defp parse_arg("none"), do: {:ok, :none}
  defp parse_arg("max"), do: {:ok, :max}
  defp parse_arg("half"), do: {:ok, :half}

  defp parse_arg(arg) when is_binary(arg) do
    case Integer.parse(String.trim(arg)) do
      {pts, _} -> {:ok, pts}
      :error -> :error
    end
  end

  defp parse_arg(_), do: :error

  # pique.c:47-50：`if (!me->query("jianu")) write(...放弃...)`
  defp do_set(conn, character, 0) do
    character = Craze.delete_jianu(character)
    new_conn = put_character(conn, character)

    new_conn
    |> render(CommandView, "text", %{text: "你决定放弃使用愤怒值伤敌。\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  defp do_set(conn, character, pts) do
    character = Craze.put_jianu(character, pts)
    new_conn = put_character(conn, character)

    new_conn
    |> render(CommandView, "text", %{text: "你决定用#{chinese_number(pts)}点愤怒值伤敌。\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  defp fail(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  # LPC `chinese_number()`：愤怒值上限只有 40–85 量级（5000/100=50 起），
  # 只需覆盖 0..99 的常用读法；超出范围回落阿拉伯数字（不引入新依赖）。
  defp chinese_number(n) when is_integer(n) and n >= 0 and n < 10, do: digits(n)
  defp chinese_number(n) when is_integer(n) and n >= 10 and n < 20, do: "十" <> teen(n)

  defp chinese_number(n) when is_integer(n) and n >= 20 and n < 100 do
    case rem(n, 10) do
      0 -> digits(div(n, 10)) <> "十"
      r -> digits(div(n, 10)) <> "十" <> digits(r)
    end
  end

  defp chinese_number(n), do: to_string(n)

  defp digits(0), do: "零"
  defp digits(1), do: "一"
  defp digits(2), do: "二"
  defp digits(3), do: "三"
  defp digits(4), do: "四"
  defp digits(5), do: "五"
  defp digits(6), do: "六"
  defp digits(7), do: "七"
  defp digits(8), do: "八"
  defp digits(9), do: "九"

  defp teen(0), do: ""
  defp teen(n), do: digits(n)
end
