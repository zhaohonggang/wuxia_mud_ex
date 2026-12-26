defmodule Kantele.Character.FreeCommand do
  @moduledoc """
  LPC `cmds/arch/free.c` 等价命令 + `user.c::leave_prison` / `d/register/prison.c::free_ob`。

  释放被禁闭的玩家：`free <玩家ID>`（可选 `<减刑分钟>`）。

  LPC 逻辑：
  1. 权限：SECURITY_D->valid_grant(me, "(arch)")，即架构师及以上
  2. 无 arg → "你要把谁带出地狱？\\n"
  3. `find_player(arg)` → 在线玩家，否则 "没有这个玩家。\\n"
  4. `!ob->is_in_prison()` → "这个玩家现在没有被禁闭。\\n"
  5. `ob->leave_prison(me, time)` → `prison->free_ob(me)`：
     三段文案 + 鬼魂/活人落点分流（`death:gate` / `city:wumiao`）+
     `startroom` 落盘 + 到达视讯

  EX 端：
  - 在线查找走 `Presence.characters()`（按 id 或姓名，忽略大小写）
  - 刑期由 `Kantele.Admin.Prison` 持有；释放时先 `Prison.release/1`，
    再发 `npc/init/effects` 事件 `{:free_prison, name}` 给目标进程，
    由 `Kantele.Character.NpcInitEvent` 在目标进程内完成文案/落点/落盘
  - `time` 减刑参数对应 LPC `leave_prison(me, time)`；EX 刑期无中途部分扣减
    语义（到期时间与剩余分钟直接清除），故仅解析接受，不产生额外效果
  """

  use Kalevala.Character.Command

  alias Kalevala.Event
  alias Kantele.Admin.Access
  alias Kantele.Admin.Prison
  alias Kantele.Character.CommandView
  alias Kantele.Character.Presence

  defp arch?(conn), do: Access.archwizp(conn.character)

  defp deny(conn) do
    conn
    |> render(CommandView, "text", %{text: "你没有架构师的权限。\n"})
  end

  def run(conn, %{"arg" => arg}) do
    cond do
      not arch?(conn) ->
        deny(conn)

      true ->
        arg = String.trim(arg || "")

        cond do
          arg == "" ->
            reply(conn, "你要把谁带出地狱？")

          true ->
            {name, _minutes} = parse_target(arg)

            case find_online(name) do
              nil ->
                reply(conn, "没有这个玩家。")

              target ->
                if not Prison.in_prison?(to_string(target.name)) do
                  reply(conn, "这个玩家现在没有被禁闭。")
                else
                  release(conn, target)
                end
            end
        end
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end

  defp parse_target(arg) do
    case String.split(arg, ~r/\s+/, parts: 2) do
      [name, rest] ->
        minutes =
          case Integer.parse(String.trim(rest)) do
            {n, ""} -> n
            _ -> 0
          end

        {name, minutes}

      [name] ->
        {name, 0}
    end
  end

  defp find_online(name) do
    key = String.downcase(name)

    safe_characters()
    |> Enum.find(fn character ->
      to_string(character.id) |> String.downcase() == key or
        to_string(character.name) |> String.downcase() == key
    end)
  end

  defp safe_characters do
    Presence.characters()
  rescue
    _ -> []
  catch
    :exit, _ -> []
  end

  defp release(conn, target) do
    name = to_string(target.name)
    :ok = Prison.release(name)

    if is_pid(Map.get(target, :pid)) do
      send(target.pid, %Event{
        from_pid: self(),
        topic: "npc/init/effects",
        data: %{effects: [{:free_prison, name}]}
      })
    end

    reply(conn, "你把 #{name} 带出了地狱。")
  end

  defp reply(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text <> "\n"})
    |> prompt(CommandView, "prompt", %{})
  end
end
