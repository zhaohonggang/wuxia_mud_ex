defmodule Kantele.Character.AcceptCommand do
  @moduledoc """
  接受命令：`accept`

  对应 LPC cmds/std/accept.c
  接受「神秘挑战者」的挑战：若当前房间有摆擂的挑战者，则报名应战并立即开打
  （走房间 `combat/attack` 真实战斗）。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.Combat
  alias Kantele.Character.CommandView
  alias Kantele.World.Story.Challenger

  def run(conn, _params) do
    character = conn.character

    cond do
      Combat.fighting?(character.meta.combat) ->
        conn
        |> render(CommandView, "text", %{text: "你正在与人过招，还是专心对敌吧。\n"})
        |> prompt(CommandView, "prompt", %{})

      true ->
        case Challenger.current(character.room_id) do
          nil ->
            conn
            |> render(CommandView, "text", %{text: "现在没有人来挑战。\n"})
            |> prompt(CommandView, "prompt", %{})

          challenger ->
            stats = character.meta.stats
            combat_exp = if stats, do: stats.combat_exp, else: 0

            family =
              case Map.get(character.meta, :family) do
                %{name: name} when is_binary(name) -> name
                %{"name" => name} when is_binary(name) -> name
                _ -> nil
              end

            env = character.meta.env || %{}
            gender = Map.get(env, :gender) || Map.get(env, "gender")

            case Challenger.accept(%{
                   id: character.id,
                   name: character.name,
                   combat_exp: combat_exp,
                   family_name: family,
                   gender: gender,
                   respect_title: Kantele.World.NpcActions.Helpers.respect(character),
                   room_id: character.room_id,
                   weiwang: Map.get(character.meta.stats, :weiwang, 0) || 0
                 }) do
              :ok ->
                # LPC `cob->competition_with(me)`：ex 的 combat/attack "duel" 会
                # 双方互记 competitor，并走决斗胜负结算，等价于 LPC 竞赛关系。
                conn
                |> event("combat/attack", %{name: challenger.name, type: "duel"})
                |> prompt(CommandView, "prompt", %{})

              {:error, :no_challenger, msg} ->
                conn
                |> render(CommandView, "text", %{text: msg})
                |> prompt(CommandView, "prompt", %{})

              {:error, :already_accepting, msg} ->
                conn
                |> render(CommandView, "text", %{text: msg})
                |> prompt(CommandView, "prompt", %{})

              {:error, :accepted_by_other, msg} ->
                conn
                |> render(CommandView, "text", %{text: msg})
                |> prompt(CommandView, "prompt", %{})

              {:error, :not_waiting, msg} ->
                conn
                |> render(CommandView, "text", %{text: msg})
                |> prompt(CommandView, "prompt", %{})

              {:error, :not_qualified, msg} ->
                conn
                |> render(CommandView, "text", %{text: msg})
                |> prompt(CommandView, "prompt", %{})

              {:error, :finished, msg} ->
                conn
                |> render(CommandView, "text", %{text: msg})
                |> prompt(CommandView, "prompt", %{})
            end
        end
    end
  end
end
