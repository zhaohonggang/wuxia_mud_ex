defmodule Kantele.World.ItemActions.LuoyangHuazhong do
  @moduledoc """
  花种 `do_zhonghua`（`d/luoyang/npc/obj/huazhong.c`）：

  ```c
  int do_zhonghua()
  {
      object me, ob, where;
      me = this_player();
      ob = this_object();
      where = environment(me);
      if ((string)where->query("short") != "苗园")
          return notify_fail("这里似乎不适合种花吧？\\n");
      if (me->query("combat_exp") < 5000)
      {
          tell_object(me, "你的经验尚浅，还是先到处多走动走动吧。\\n");
          return 1;
      }
      if (me->query("combat_exp") > 30000 && me->query("mark/job_zhonghua") > 1000)
      {
          tell_object(me, "以你的身份大概不适合种花了吧。\\n");
          return 1;
      }
      if (me->query_temp("zhonghua") == 1)
      {
          tell_object(me, "种子已经播种了，现在该培育(peiyu)花种了。\\n");
          return 1;
      }
      message_vision("$N用手在地上挖了一个小坑，把花种放了进去。\\n", me);
      tell_object(me, "种子已经播种了，现在该培育(peiyu)花种了。\\n");
      me->add_temp("zhonghua", 1);
      destruct(ob);
      me->add("jing", -50);
      return 1;
  }
  ```

  ## 移植要点

  - `where->query("short") != "苗园"` → `Room.snapshot/1` 的 `attrs["short"]`
    （房间未注册时按 `room_id == "luoyang:miaoyuan"` 兜底，便于单测）。
  - `notify_fail` → 通过 `Helpers.render_to_player/2` 显示文案并拦截全局命令。
  - `destruct(ob)` → 从背包移除触发动作的这一枚花种实例（`params.instance.id`）。
  - `me->add("jing", -50)` → `Vitals.damage(vitals, :jing, 50)`（下限 0）。
  """

  use Kantele.World.ItemAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @miaoyuan_short "苗园"
  @miaoyuan_room "luoyang:miaoyuan"
  @wrong_room "这里似乎不适合种花吧？\n"
  @low_exp "你的经验尚浅，还是先到处多走动走动吧。\n"
  @high_exp "以你的身份大概不适合种花了吧。\n"
  @already "种子已经播种了，现在该培育(peiyu)花种了。\n"
  @vision "$N用手在地上挖了一个小坑，把花种放了进去。\n"

  @impl true
  def run(conn, %{handler: "do_zhonghua", room_id: room_id, instance: instance}) do
    character = Helpers.current(conn)
    meta = character.meta
    stats = meta.stats || Stats.new()

    cond do
      not miaoyuan?(room_id) ->
        Helpers.render_to_player(conn, @wrong_room)

      (stats.combat_exp || 0) < 5000 ->
        Helpers.render_to_player(conn, @low_exp)

      (stats.combat_exp || 0) > 30000 and (PlayerMeta.mark(meta, "job_zhonghua") || 0) > 1000 ->
        Helpers.render_to_player(conn, @high_exp)

      PlayerMeta.get_temp(meta, "zhonghua") == 1 ->
        Helpers.render_to_player(conn, @already)

      true ->
        sow(conn, character, instance)
    end
  end

  def run(_conn, _params), do: :not_handled

  defp miaoyuan?(room_id) when is_binary(room_id) do
    room_short = Room.snapshot(room_id).attrs["short"]
    room_short == @miaoyuan_short or (room_short == room_id and room_id == @miaoyuan_room)
  end

  defp miaoyuan?(_), do: false

  defp sow(conn, character, instance) do
    vitals = character.meta.vitals || Vitals.new()

    meta =
      character.meta
      |> PlayerMeta.add_temp("zhonghua", 1)

    character = %{
      character
      | meta: %{meta | vitals: Vitals.damage(vitals, :jing, 50)},
        inventory: Enum.reject(character.inventory || [], &(&1.id == instance.id))
    }

    Records.save(character)

    conn
    |> put_character(character)
    |> Helpers.broadcast_vision(character.room_id, @vision)
    |> Helpers.render_to_player(@already)
  end
end
