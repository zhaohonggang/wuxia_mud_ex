defmodule Kantele.World.ItemActions.XiyuDongbula do
  @moduledoc """
  冬不拉 `do_play`（`d/xiyu/obj/dongbula.c`）：

  ```c
  void init() { add_action("do_play", "play"); }
  int do_play(string arg)
  {
      object me = this_player();
      if (! id(arg)) return notify_fail("你要演奏什么？\\n");
      if (this_object() != me->query_temp("handing"))
          return notify_fail("你必须把冬不拉拿在手中。\\n");
      if (me->is_busy()) return notify_fail("你现在正忙着呢。\\n");
      me->start_busy(1);
      switch(random(3)) { ... 三段歌词的 message_sort ... }
      return 1;
  }
  ```

  LPC `query_temp("handing")` 对应 ex 的 `combat.equipped[:handing]`
  （`Kantele.Character.Commands.HandCommand` 以 `%{name: item.name}` 落槽）。
  `id(arg)` 失败时 `notify_fail` 返回 0 → `:not_handled`（交还分发器）。
  """

  use Kantele.World.ItemAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.Character.Records
  alias Kantele.World.Item
  alias Kantele.World.RoomActions.Helpers

  @not_handing "你必须把冬不拉拿在手中。\n"
  @busy_msg "你现在正忙着呢。\n"

  @songs [
    "{npc}弹起冬不拉，深情地唱道：在那遥远的地方，有位好姑娘。人们经过了她的毡房，总要把她深情地凝望。\n\n",
    "{npc}弹起冬不拉，快乐地唱道：大坂城的石头圆又硬喽西瓜大又甜喽，大坂城的姑娘辫子长喽两只眼睛真漂亮。\n\n",
    "{npc}弹起冬不拉，哀伤地唱道：戈壁滩上的一朵清泉冰山上的一朵雪莲。风暴不会永远不停，何时才能见到你的笑脸。\n\n"
  ]

  @impl true
  def run(conn, %{trailing: arg, item: item, room_id: room_id}) do
    arg = String.trim(arg || "")

    if arg == "" or not Item.matches?(item, arg) do
      :not_handled
    else
      character = Helpers.current(conn)
      combat = character.meta.combat || %Combat{}

      cond do
        not holding?(combat, item) ->
          Helpers.render_to_player(conn, @not_handing)

        Combat.busy?(combat) ->
          Helpers.render_to_player(conn, @busy_msg)

        true ->
          character = %{
            character
            | meta: %{character.meta | combat: Combat.start_busy(combat, 1)}
          }

          Records.save(character)

          conn
          |> put_character(character)
          |> Helpers.broadcast_vision(room_id, Enum.random(@songs))
      end
    end
  end

  def run(_conn, _params), do: :not_handled

  defp holding?(combat, item) do
    case Map.get(combat.equipped || %{}, :handing) do
      %{name: name} when is_binary(name) -> name == item.name or name == "冬不拉"
      %{item_id: item_id} when is_binary(item_id) -> item_id == item.id
      _ -> false
    end
  end
end
