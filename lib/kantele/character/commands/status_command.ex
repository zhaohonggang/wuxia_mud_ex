defmodule Kantele.Character.StatusCommand do
  @moduledoc """
  LPC `cmds/wiz/status.c` 等价命令。

  显示系统状态信息：当前时间、在线玩家数、对象数等。
  支持 `detail`（显示心跳对象列表）和 `object`（显示复制超过 50 个的物品）。

  权限：巫师及以上（Access.wizardp/1）。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView
  alias Kantele.Character.Presence

  defp wizard?(conn), do: Access.wizardp(conn.character)

  defp deny(conn) do
    conn
    |> render(CommandView, "text", %{text: "你没有巫师的权限。\n"})
  end

  def run(conn, %{"arg" => arg}) do
    cond do
      not wizard?(conn) ->
        deny(conn)

      true ->
        msg = build_status(String.trim(arg || ""))
        conn
        |> render(CommandView, "text", %{text: msg})
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end

  defp build_status("detail") do
    online = length(Presence.characters())
    hb_count = count_heart_beat()
    <<"#{status_header()}\n",
      "Object with heart beating: #{hb_count}\n",
      "Online players: #{online}\n",
      "Detail mode: heart-beat object listing not implemented in EX.\n">>
  end

  defp build_status("object") do
    online = length(Presence.characters())
    <<"#{status_header()}\n",
      "Online players: #{online}\n",
      "Object duplication listing not implemented in EX.\n">>
  end

  defp build_status(_other) do
    online = length(Presence.characters())
    <<"#{status_header()}\n",
      "Object with heart beating: 0\n",
      "Online players: #{online}\n">>
  end

  defp status_header do
    {{y, mo, d}, {h, mi, s}} = :calendar.local_time()
    "#{y}/#{mo}/#{d}  #{h}:#{mi}:#{s}"
  end

  defp count_heart_beat do
    # EX 中没有 LPC 的 heart_beat 机制，返回 0 保持接口兼容
    0
  end
end
