defmodule Kantele.Character.RightCommand do
  @moduledoc """
  答应命令：`right <玩家>`
  
  对应 LPC cmds/std/right.c
  答应对方提出的结拜请求。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta

  def run(conn, %{"arg" => arg}) do
    arg = String.trim(arg || "")

    if arg == "" do
      conn
      |> render(CommandView, "text", %{text: "你要答应谁？\n"})
      |> prompt(CommandView, "prompt", %{})
    else
      reply(conn, "right", arg)
    end
  end

  def run(conn, %{}) do
    conn
    |> render(CommandView, "text", %{text: "你要答应谁？\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  defp reply(conn, answer, name) do
    character = conn.character

    # LPC team/swear.c 双向确认：`pending/team_swear_from` 是队伍结义邀请，
    # 优先于个人结拜（两者可并存）。清自身标记后交房间层转发队长累积 accept。
    case PlayerMeta.get_temp(character.meta, "pending/team_swear_from") do
      %{name: leader_name} ->
        meta =
          character.meta
          |> PlayerMeta.delete_temp("pending/team_swear_from")
          |> PlayerMeta.delete_temp("pending/team_doing")

        conn
        |> put_character(%{character | meta: meta})
        |> save()
        |> event("team_swear/answer", %{answer: answer, target_name: leader_name})
        |> assign(:prompt, false)

      nil ->
        personal_reply(conn, character, answer, name)
    end
  end

  defp personal_reply(conn, character, answer, name) do
    requester_id = PlayerMeta.get_temp(character.meta, "pending/swear_from_id")

    cond do
      is_nil(requester_id) ->
        conn
        |> render(CommandView, "text", %{text: "这人没有向你提出什么要求啊？\n"})
        |> prompt(CommandView, "prompt", %{})

      true ->
        conn
        |> event("swear/answer", %{answer: answer, target_name: name})
        |> assign(:prompt, false)
    end
  end

  defp save(conn) do
    Kantele.Character.Records.save(conn.private.update_character || conn.character)
    conn
  end
end
