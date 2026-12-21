defmodule Kantele.Character.ChineseCommand do
  @moduledoc """
  LPC `cmds/arch/chinese.c` 等价命令。

  查询、设置、删除武功中文名称：`chinese <英文>` / `chinese <英文> to <中文>` / `chinese -d <英文>` / `chinese -dump`。

  LPC 逻辑：
  1. 权限：SECURITY_D->valid_grant(me, "(arch)")，即架构师及以上
  2. 无 arg：显示帮助
  3. `-dump`：CHINESE_D->dump_translate()，转储所有翻译
  4. `-d <key>`：CHINESE_D->remove_translate(key)，输出 "Remove <key>.\n"
  5. `<key> to <chinz>`：CHINESE_D->add_translate(key, chinz)，输出 "<key> == <chinz>\nOk.\n"
  6. 其他：查询翻译，输出 "Now translate <arg> to <中文>.\n"

  EX 端：
  1. EX 暂无 CHINESE_D 翻译系统（LPC cmds/arch/chinese.c），此处提供命令入口、
     权限门控与占位输出，底层翻译逻辑留待后续补齐
  2. 权限：架构师及以上（Access.archwizp/1）
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView

  defp arch?(conn), do: Access.archwizp(conn.character)

  defp deny(conn) do
    conn
    |> render(CommandView, "text", %{text: "你没有架构师的权限。\n"})
  end

  def run(conn, %{"arg" => arg}) do
    cond do
      not arch?(conn) ->
        deny(conn)

      arg == nil or String.trim(arg) == "" ->
        conn
        |> render(CommandView, "text", %{
          text:
            "查询、设置武功中文名称，或删除指定武功的中文名称。\n" <>
              "指令格式：chinese <英文>\n      或  chinese <英文> to <中文>\n      或  chinese -d <英文>\n      如：chinese literate to 读书写字\n"
        })

      true ->
        parts = String.split(arg)

        cond do
          hd(parts) == "-dump" ->
            conn
            |> render(CommandView, "text", %{
              text:
                "EX 暂无 chinese 转储翻译机制（LPC cmds/arch/chinese.c）。\n" <> "底层 CHINESE_D 逻辑留待后续补齐。\n"
            })

          hd(parts) == "-d" ->
            conn
            |> render(CommandView, "text", %{
              text:
                "EX 暂无 chinese 删除翻译机制（LPC cmds/arch/chinese.c）。\n" <> "底层 CHINESE_D 逻辑留待后续补齐。\n"
            })

          "to" in parts ->
            conn
            |> render(CommandView, "text", %{
              text:
                "EX 暂无 chinese 添加翻译机制（LPC cmds/arch/chinese.c）。\n" <> "底层 CHINESE_D 逻辑留待后续补齐。\n"
            })

          true ->
            conn
            |> render(CommandView, "text", %{
              text:
                "EX 暂无 chinese 查询翻译机制（LPC cmds/arch/chinese.c）。\n" <> "底层 CHINESE_D 逻辑留待后续补齐。\n"
            })
        end
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
