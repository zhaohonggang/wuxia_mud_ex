defmodule Kantele.World.RoomActions.Huashan.Jushi do
  @moduledoc """
  岳夫人寝室 `move|push tai` 与 `pick|zhai sword`（`#64`：`d/huashan/jushi.c`）。

  两次互动均要求岳夫人（`huashan_yue_wife`）在场、玩家 `family/master_id`
  为岳夫人、且 `combat_exp >= 20000`；房间 state `had_yunu` / `had_sword`
  控制只出一次，分别放 `clone_lib:shunv_book` 于地面与 `huashan:longquan` 于背包。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Huashan.Common

  @room_id "huashan:jushi"
  @yue_id "huashan_yue_wife"

  @impl true
  def run(conn, %{verb: verb, trailing: arg, room_id: @room_id})
      when verb in ["do_move", "do_pick"] do
    arg = String.trim(to_string(arg || ""))

    case {verb, arg} do
      {"do_move", "tai"} ->
        interact(conn, "had_yunu", "瞎翻什么？", "$N轻轻的拉开抽屉，可是里面啥都没有...\n")

      {"do_pick", "sword"} ->
        interact(
          conn,
          "had_sword",
          "乱动什么？",
          "$N伸手去摘宝剑，才发现只剩剑鞘了，宝剑早就被别人取走了...。\n"
        )

      _ ->
        :not_handled
    end
  end

  def run(_conn, _params), do: :not_handled

  defp interact(conn, flag, scold, repeat_text) do
    character = Common.current(conn)
    family = (character.meta && character.meta.family) || %{}

    cond do
      not yue_present?() ->
        :not_handled

      Map.get(family, :master_id) != @yue_id ->
        Common.render(
          conn,
          "岳夫人喝道：这位少侠，你不能随便翻人家东西。\n"
        )

      Common.combat_exp(character) < 20_000 ->
        Common.render(conn, "岳夫人看了看你，皱眉道：“你好好给我练功去，#{scold}”\n")

      Common.truthy?(Common.get_room_state(@room_id, flag)) ->
        Common.vision(conn, @room_id, repeat_text)

      true ->
        Common.put_room_state(@room_id, flag, 1)

        case flag do
          "had_yunu" ->
            Common.spawn_room_item(@room_id, "clone_lib:shunv_book")
            Common.vision(conn, @room_id, "$N轻轻的拉开抽屉，发现里面有一本书...。\n")

          _ ->
            Common.vision(conn, @room_id, "$N轻轻的摘下宝剑，哈哈，真开心...\n")
            Helpers.give_item(conn, "huashan:longquan")
        end
    end
  end

  defp yue_present? do
    @room_id
    |> Kantele.World.Room.npc_characters_by_id()
    |> List.wrap()
    |> Enum.any?(fn char ->
      Map.get(char, :id) == @yue_id or
        "yue wife" in (get_in(char, [:meta, :aliases]) || [])
    end)
  end
end
