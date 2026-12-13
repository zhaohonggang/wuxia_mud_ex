defmodule Kantele.Character.VoteEvent do
  @moduledoc """
  `vote` / 巫师 `chblk` `unchblk` 在**被投票者进程**里的落地（S3 跨角色写范式）。

  对应 LPC：

  * `cmds/std/vote/chblk.c:94` `victim->set("chblk_on", 1)`
  * `cmds/std/vote/unchblk.c:98` `victim->delete("chblk_on")`（**不删 `chblk_by`**）
  * `cmds/wiz/chblk.c` `set("chblk_on",1)` + `set("chblk_by", geteuid(me))`
    + `tell_object(ob, me->name(1) + "关闭了你的频道。\\n")`
  * `cmds/wiz/unchblk.c` 两个属性都删 + 对应提示
  * `kungfu/condition/vote_clear.c:13` 到期提示「因为响应的人不多，对你的投票取消了。」

  env 键全部是 atom，保证 `Records.save/1` → `atomize_env_keys/1` 往返后仍在。
  """

  use Kalevala.Character.Event

  import Kalevala.Character.Conn

  alias Kantele.Character.CommandView
  alias Kantele.Character.Records
  alias Kantele.Character.VoteRules

  def block(conn, %{data: data}) do
    by = Map.get(data, :by)

    conn
    |> write_character(VoteRules.block_channel(conn.character, by))
    |> maybe_notice(Map.get(data, :notice))
  end

  def unblock(conn, %{data: data}) do
    clear_by? = Map.get(data, :clear_by, false)

    conn
    |> write_character(VoteRules.unblock_channel(conn.character, clear_by?))
    |> maybe_notice(Map.get(data, :notice))
  end

  def notice(conn, %{data: %{text: text}}) when is_binary(text) do
    render(conn, CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  def notice(conn, _event), do: conn

  def expired(conn, _event) do
    render(conn, CommandView, "text", %{text: "因为响应的人不多，对你的投票取消了。\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  defp maybe_notice(conn, nil), do: conn
  defp maybe_notice(conn, text) when is_binary(text), do: notice(conn, %{data: %{text: text}})

  defp write_character(conn, character) do
    Records.save(character)
    put_character(conn, character)
  end
end
