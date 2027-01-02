defmodule Kantele.Character.TongjiCommand do
  @moduledoc """
  LPC `cmds/adm/tongji.c` 等价命令。

  统计在线玩家中掌握指定技能的人员列表，显示姓名、年龄、门派、技能等级。
  `tongji <技能ID>`；需要 admin 授权且 wiz_level >= 4。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView
  alias Kantele.Character.Age
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Presence
  alias Kantele.Combat.Skills

  @sep "-------------------------------------------------------------------------\n"

  defp admin_and_level4?(conn) do
    Access.adminp(conn.character) and
      Map.get(conn.character.attributes, "wiz_level", 0) >= 4
  end

  defp deny(conn) do
    conn
    |> render(CommandView, "text", %{text: "你没有管理员的权限。\n"})
  end

  def run(conn, %{"arg" => arg}) do
    cond do
      not admin_and_level4?(conn) ->
        deny(conn)

      arg == nil or String.trim(arg) == "" ->
        conn
        |> render(CommandView, "text", %{text: "你要统计什么技能？\n"})

      true ->
        do_tongji(conn, String.trim(arg))
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end

  defp do_tongji(conn, skill_id) do
    cond do
      not Skills.known?(skill_id) ->
        conn
        |> render(CommandView, "text", %{text: "没有这个技能存在！\n"})

      true ->
        chars = Presence.characters()

        skilled =
          Enum.filter(chars, fn char ->
            match?(%PlayerMeta{}, char.meta) and
              Stats.skill(char.meta.stats, skill_id) > 0
          end)

        output = build_output(skill_id, skilled)

        conn
        |> render(CommandView, "text", %{text: output})
    end
  end

  defp build_output(skill_id, skilled) do
    count = length(skilled)

    lines =
      [
        "\n以下为本MUD中掌握 #{skill_id} 的在线玩家。\n",
        @sep
      ] ++
        Enum.map(skilled, fn char ->
          age = Age.age(char)

          family_name =
            char.meta.family
            |> Map.get(:name)
            |> case do
              nil -> "无门派"
              name -> name
            end

          level = Stats.skill(char.meta.stats, skill_id)

          "#{char.name}(#{char.id}) \t\t年龄：#{age}\t所属门派：#{family_name}\t等级：#{level}\n"
        end) ++
        [
          "\n总共 #{count} 位玩家掌握#{skill_id}\n",
          @sep
        ]

    Enum.join(lines, "")
  end
end
