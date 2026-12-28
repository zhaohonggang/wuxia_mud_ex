defmodule Kantele.World.InquiryHandlers.MingjiaoHuHeal do
  @moduledoc """
  胡青牛 `ask_me()` / `recover()`（`d/mingjiao/npc/hu.c`）：

  - 非明教弟子 → 「你不是我明尊座下弟子，我不可以为你疗伤。」
  - 满血 → 「你没有受任何伤啊？」
  - 受伤 → 服药视觉 + 2 秒后回满 qi/jing，播报「你的伤势已经全好了,可以走啦。」

  UCL：`characters.hu.inquiries` 中 `"疗伤"` 绑定 `{ kind = "mingjiao_hu_heal" }`。
  """

  import Kalevala.Character.Conn, only: [render: 4]

  alias Kalevala.Character.CommandView
  alias Kalevala.Event
  alias Kantele.World.NpcActions.Helpers, as: NpcHelpers
  alias Kantele.World.RoomActions.Helpers, as: RoomHelpers

  @deny "你不是我明尊座下弟子，我不可以为你疗伤。\n"
  @full "胡青牛说道：你没有受任何伤啊？\n"
  @heal "胡青牛喂$N服下一颗药丸,然后盘膝坐下，双掌贴着$N的背心。\n"
  @recover_vision "大约过了一盅茶的时份，胡青牛慢慢地站了起来。\n"
  @recover_say "胡青牛说道：你的伤势已经全好了,可以走啦。\n"

  def run(conn, _config, %{asker_id: asker_id}) do
    character = current(conn)

    if asker_id != character.id do
      conn
    else
      cond do
        NpcHelpers.family_name(character) != "明教" ->
          NpcHelpers.render(conn, @deny)

        not wounded?(character) ->
          notify_effects(character, [{:vision, @full}])

        true ->
          conn
          |> RoomHelpers.broadcast_vision(character.room_id, @heal)
          |> then(fn c ->
            :timer.apply_after(2000, __MODULE__, :recover, [
              Map.get(character, :pid),
              character.room_id
            ])

            c
          end)
          |> render(CommandView, "text", %{text: ""})
      end
    end
  end

  def run(conn, _config, _data), do: conn

  @doc "LPC `call_out(\"recover\", 2, ob)`：2 秒后回满气血/精气并播报。"
  def recover(pid, _room_id) when is_pid(pid) do
    send(pid, %Event{
      from_pid: self(),
      topic: "npc/init/effects",
      data: %{
        effects: [
          {:heal_full},
          {:vision, @recover_vision},
          {:vision, @recover_say}
        ]
      }
    })

    :ok
  end

  def recover(_pid, _room_id), do: :ok

  defp wounded?(character) do
    vitals = Map.get(Map.get(character, :meta, %{}), :vitals) || %{}
    qi = Map.get(vitals, :qi) || 0
    max_qi = Map.get(vitals, :max_qi) || 0
    qi < max_qi
  end

  defp notify_effects(character, effects) do
    if pid = Map.get(character, :pid) do
      send(pid, %Event{from_pid: self(), topic: "npc/init/effects", data: %{effects: effects}})
    end
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
