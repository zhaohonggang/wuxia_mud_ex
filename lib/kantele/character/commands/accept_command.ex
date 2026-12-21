defmodule Kantele.Character.AcceptCommand do
  @moduledoc """
  接受命令：`accept`

  对应 LPC cmds/std/accept.c
  接受「神秘挑战者」的挑战：若当前房间有摆擂的挑战者，则报名应战并立即开打
  （走房间 `combat/attack` 真实战斗）。
  """

  use Kalevala.Character.Command

  alias Kalevala.Event
  alias Kantele.Character.Combat
  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.NPC.Yanluo
  alias Kantele.Scheduler
  alias Kantele.World.Room
  alias Kantele.World.Story.Challenger

  def run(conn, _params) do
    case maybe_yanluo_quest(conn) do
      {:ok, conn} -> conn
      :passthrough -> challenger_run(conn)
    end
  end

  # LPC yanluo.c::add_action("do_accept", "accept")：阎罗问询后 accept 优先于
  # 神秘挑战者的 accept（挑战者路径保持原样）。
  defp maybe_yanluo_quest(conn) do
    character = conn.character

    case PlayerMeta.get_temp(character.meta, :yanluo_quest) do
      %{npc_id: "death:yanluo"} = session ->
        if character.room_id == Map.get(session, :room_id) do
          accept_yanluo_quest(conn, character, session)
        else
          :passthrough
        end

      _ ->
        :passthrough
    end
  end

  defp accept_yanluo_quest(conn, character, session) do
    room_id = Map.get(session, :room_id) || character.room_id

    case Yanluo.accept_quest(character) do
      {:ok, accepted} ->
        Records.save(accepted)

        if is_pid(accepted.pid) do
          send(
            accepted.pid,
            {:room_message, "\n你决定帮助十殿阎罗寻找锁阳丹的四种原料。\n"}
          )
        end

        Room.tell_room(%{id: room_id}, "\n十殿阎罗「哈哈哈」大笑几声。\n")

        Room.tell_room(
          %{id: room_id},
          "十殿阎罗对#{accepted.name}说道：那老夫就多谢谢你了。\n"
        )

        # LPC call_out("give_gold", 2, me)：10,000,000 铜钱 = 一千两黄金
        if is_pid(accepted.pid) do
          Scheduler.schedule_once(2_000, fn ->
            send(
              accepted.pid,
              {:room_message,
               "\n十殿阎罗随手一挥，登时变出一大堆金子，递给你。\n" <>
                 "十殿阎罗说道：你阳间的武器在这里召唤不回来，这里的黄金足够你购买武具。\n" <>
                 "\n你获得了一千两黄金。\n"}
            )

            # casino/payout 是已注册的「角色进程加扁平铜钱」通用事件
            send(accepted.pid, %Event{
              from_pid: self(),
              topic: "casino/payout",
              data: %{amount: 10_000_000}
            })
          end)
        end

        {:ok,
         conn
         |> put_character(accepted)
         |> prompt(CommandView, "prompt", %{})}

      {:error, reason} ->
        {:ok,
         conn
         |> render(CommandView, "text", %{text: "你暂时无法接受这桩差事：#{inspect(reason)}\n"})
         |> prompt(CommandView, "prompt", %{})}
    end
  end

  defp challenger_run(conn) do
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
