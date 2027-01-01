defmodule Kantele.World.NpcActions.ShenlongFlatter do
  @moduledoc """
  NPC 私有动作：`flatter`（洪安通吹捧，`kungfu/class/shenlong/hong.c:106-132`）

  LPC `do_flatter(string arg)`：

  1. 无 `pending/flatter` → `command("say 你想嚷嚷什么，吵得我心烦意乱的。")`，return 0
  2. 无 arg → `return notify_fail("你说我什么？\n")`
  3. 清 `pending/flatter`（set_temp 0）
  4. `message_vision "$N大声说道：<arg>\n"`
  5. arg **同时**含 "万年不老"+"永享仙福"+"寿与天齐"+"文武仁圣" →
     `command("smile")` + `command("say 这还差不多。")` + `command("recruit <id>")`
  6. 否则 → `command("say 你如此不把我放在眼里，我又怎能容你？!")` + `kill_ob(this_player())`
  7. return 1

  注册于 `shenlong:dating` 的 `flatter`（洪安通）。`attempt_apprentice` 已禁用，
  `pending/flatter` 现实中不会被设置，handler 仍忠实复现 LPC 逻辑。

  与 `Kantele.World.NpcActions.XingxiuFlatter` 对比：
  - 无 pending 时 Hong 会说话，丁春秋则静默放行（`:not_handled`）
  - 成功需四句全中，丁春秋只需称号+任一颂词
  - 失败时 Hong 发起 `kill_ob`，丁春秋只播拒绝文案
  """

  use Kantele.World.NpcAction

  alias Kalevala.Event
  alias Kantele.Character.FamilyEvent
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.NpcActions.Helpers
  alias Kantele.World.NpcActions.NpcAttack

  @room_id "shenlong:dating"
  @npc_name "洪安通"
  @npc_aliases ["洪安通", "hong antong", "hong"]
  @default_pending_key "pending/flatter"

  @praise_words ["万年不老", "永享仙福", "寿与天齐", "文武仁圣"]

  @no_pending_msg "你想嚷嚷什么，吵得我心烦意乱的。\n"
  @no_arg_msg "你说我什么？\n"
  @accept_msg "这还差不多。\n"
  @reject_msg "你如此不把我放在眼里，我又怎能容你？!\n"

  @impl true
  def run(conn, %{room_id: room_id, trailing: trailing, npc: npc}) when is_binary(room_id) do
    cond do
      room_id != @room_id or not hongantong?(npc) ->
        :not_handled

      not pending?(conn) ->
        say_no_pending(conn, npc)

      true ->
        do_flatter(conn, trailing || "", npc)
    end
  end

  def run(_conn, _params), do: :not_handled

  defp hongantong?(%{name: name, meta: meta}) do
    name == @npc_name or Enum.any?(aliases(meta), &(&1 in @npc_aliases))
  end

  defp hongantong?(_npc), do: false

  defp aliases(%{aliases: aliases}) when is_list(aliases), do: aliases
  defp aliases(_meta), do: []

  defp pending?(conn) do
    character = current(conn)
    meta = character.meta || %PlayerMeta{}
    truthy?(PlayerMeta.get_temp(meta, @default_pending_key))
  end

  # LPC: command("say 你想嚷嚷什么，吵得我心烦意乱的。") —— 房间广播（NPC 说话）
  defp say_no_pending(conn, npc) do
    conn
    |> Helpers.say(@room_id, npc_name(npc), String.trim_trailing(@no_pending_msg))
  end

  defp do_flatter(conn, arg, npc) do
    character = current(conn)

    cond do
      arg == "" ->
        # LPC: return notify_fail("你说我什么？\n") —— 私发，pending 保留
        Helpers.render(conn, @no_arg_msg)

      true ->
        conn =
          conn
          |> Helpers.delete_temp(@default_pending_key)
          |> Helpers.broadcast(@room_id, "$N大声说道：#{arg}\n")

        if all_praised?(arg) do
          conn
          |> Helpers.broadcast(@room_id, smile_text(npc))
          |> Helpers.say(@room_id, npc_name(npc), String.trim_trailing(@accept_msg))
          |> recruit(npc)
        else
          conn
          |> Helpers.say(@room_id, npc_name(npc), String.trim_trailing(@reject_msg))
          |> maybe_kill_ob(npc, character)
        end
    end
  end

  defp all_praised?(arg) do
    Enum.all?(@praise_words, &String.contains?(arg, &1))
  end

  defp smile_text(%{name: name}) when is_binary(name) and byte_size(name) > 0,
    do: "#{name}愉快地微笑着。\n"

  defp smile_text(_npc), do: "洪安通愉快地微笑着。\n"

  defp recruit(conn, npc) do
    character = current(conn)
    teach = teach(npc)
    family = teach && Map.get(teach, :family)

    # FamilyEvent 从 conn.character 取快照；先把当前角色同步过去，
    # 避免收徒落盘时把已清的 pending/flatter 又写回来。
    conn = %{conn | character: character}

    if is_binary(family) and byte_size(family) > 0 do
      apprentice =
        apprentice(npc)
        |> Map.delete(:pending_recruit)
        |> Map.delete(:accept_msg)

      FamilyEvent.result(
        conn,
        %Event{
          topic: "family/result",
          data: %{
            ok: true,
            family: family,
            master_id: Map.get(npc, :id),
            master_name: npc_name(npc),
            student_name: character.name,
            teach: teach,
            apprentice: apprentice
          }
        }
      )
    else
      conn
    end
  end

  # LPC: kill_ob(this_player()) —— 互相开战，双方各收 combat/start。
  # 测试环境 npc 可能无真实 pid，NpcAttack.kill_ob 会返回 {:error, :no_process}，此处忽略错误。
  defp maybe_kill_ob(conn, npc, character) do
    case NpcAttack.kill_ob(npc, character) do
      :ok -> conn
      {:error, _} -> conn
    end
  end

  defp apprentice(%{meta: %{apprentice: apprentice}}) when is_map(apprentice), do: apprentice
  defp apprentice(_npc), do: %{}
  defp teach(%{meta: %{teach: teach}}) when is_map(teach), do: teach
  defp teach(_npc), do: nil

  defp npc_name(%{name: name}) when is_binary(name) and byte_size(name) > 0, do: name
  defp npc_name(_npc), do: @npc_name

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(""), do: false
  defp truthy?(_), do: true

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character
end
