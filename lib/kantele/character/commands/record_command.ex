defmodule Kantele.Character.RecordCommand do
  @moduledoc """
  游戏记录命令：对应 LPC `cmds/usr/record.c`。

  - 无参：查看自己。
  - 带参：仅巫师（`Access.wizardp/1` + wizard grant 等价门）可查看他人，
    按 LPC 顺序先在当前房间 `present(arg)`，再 `find_player(arg)`，再 `find_living(arg)`。
  - 未出生（无 `born`）拒绝；非巫师查看他人拒绝。
  """

  use Kalevala.Character.Command

  import Kalevala.Character.Conn, only: [render: 4]

  alias Kantele.Admin.Access
  alias Kantele.Character.{CommandView, Presence, Record}

  @doc false
  def run(conn, %{"name" => name}) when is_binary(name) and name != "" do
    me = conn.character

    if Access.wizardp(me) do
      resolve_target(conn, me, name)
    else
      reject(conn, "只有天神能察看别人的状态。\n")
    end
  end

  def run(conn, _params), do: show(conn, conn.character, true)

  # 无参 run（命令路由 bare）
  def bare(conn, _params), do: show(conn, conn.character, true)

  defp resolve_target(conn, me, name) do
    case find_in_room(conn, name) || find_player(name) do
      nil -> reject(conn, "你要察看谁的状态？\n")
      target -> show(conn, target, target.id == me.id)
    end
  end

  # LPC `present(arg, environment(me))`：同房间先按名字/id 命中。
  defp find_in_room(conn, name) do
    characters =
      case Map.get(conn, :private) do
        %{room: %{characters: chars}} when is_list(chars) -> chars
        _ -> []
      end

    key = String.downcase(String.trim(name))

    Enum.find(characters, fn c ->
      cname = to_string(c.name || "") |> String.downcase()
      cid = to_string(c.id || "") |> String.downcase()
      cname == key or cid == key
    end)
  end

  defp find_player(name) do
    key = String.downcase(String.trim(name))

    characters =
      try do
        Presence.characters()
      rescue
        _ -> []
      end

    Enum.find(characters, fn c ->
      to_string(c.name || "") |> String.downcase() == key
    end)
  end

  defp show(conn, target, self?) do
    # LPC `-born` 判定：playerp(ob) && !stringp(my["born"])
    if born?(target) do
      text = Record.build(target, conn.character, self?) <> Record.tail()

      conn
      |> render(CommandView, "text", %{text: text})
    else
      reject(conn, "还没有出生呐，察看什么？\n")
    end
  end

  defp born?(character) do
    env = Map.get(character.meta || %{}, :env) || %{}

    case Map.get(env, :born) || Map.get(env, "born") do
      value when is_binary(value) -> true
      _ -> false
    end
  end

  defp reject(conn, text), do: render(conn, CommandView, "text", %{text: text})
end
