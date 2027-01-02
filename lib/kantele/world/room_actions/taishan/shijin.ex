defmodule Kantele.World.RoomActions.Taishan.Shinjin do
  @moduledoc """
  P5-1b-3 样板：移植自 `d/taishan/shijin.c` 的 `do_study`/`do_du`（石经峪参悟金刚经）。

  LPC 源（已回源核对）：

      int do_study(string arg)
      {
          if (!arg || arg != "stone")
          {
              notify_fail("你要研究什么？\n");
              return 0;
          }
          if ((int)me->query_skill("literate", 1) < 1)
          {
              notify_fail("你是个文盲，先学点文化吧。\n");
              return 0;
          }
          me->receive_damage("jing", 30);
          message_vision("$N对着石坪上的「金刚经」琢磨了一回儿，似乎对禅宗心法略有心得。\n", me);
          if ((int)me->query_skill("buddhism", 1) < 100)
          {
              me->improve_skill("buddhism", 1);
              write("你对佛学有点心得了。\n");
          }
          else
          {
              write("这对你来说太过浅显了。\n");
          }
          return 1;
      }

  ## 移植要点

  - `du` / `study` 两个动词均映射到本 handler（UCL `actions = %{du = "do_study", study = "do_study"}`）。
  - `params.trailing` 对应 LPC `arg`；非 "stone" 时私有提示并视为已处理（不放行全局命令）。
  - `me->query_skill("literate")` → `Stats.skill/2`；`< 1` 时拒绝。
  - `me->receive_damage("jing", 30)` → `Vitals.damage/3`，落盘角色。
  - `message_vision(...)` → `Helpers.broadcast_vision/3` 向 `rooms:taishan:shijin` 广播。
  - `me->improve_skill("buddhism", 1)` → `Stats.improve_skill/2`，等级 < 100 时 +1 并私有提示；
    ≥ 100 时提示「太过浅显」。
  - 该动词不在全局命令表，激活后仅在 `taishan:shijin` 房间生效，不影响任何全局命令（P7）。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Character.Records

  import Kalevala.Character.Conn, only: [put_character: 2]

  @stone_arg "stone"
  @jing_damage 30
  @buddhism_limit 100

  @study_text "$N对着石坪上的「金刚经」琢磨了一回儿，似乎对禅宗心法略有心得。\n"
  @learned_text "你对佛学有点心得了。\n"
  @shallow_text "这对你来说太过浅显了。\n"
  @no_arg_text "你要研究什么？\n"
  @illiterate_text "你是个文盲，先学点文化吧。\n"

  @impl true
  def run(conn, %{room_id: room_id, trailing: trailing}) do
    character = current(conn)
    meta = character.meta || %{}
    stats = Map.get(meta, :stats) || %{}
    vitals = Map.get(meta, :vitals) || %{}
    literate = Stats.skill(stats, "literate")

    cond do
      trailing != @stone_arg ->
        Helpers.render_to_player(conn, @no_arg_text)

      literate < 1 ->
        Helpers.render_to_player(conn, @illiterate_text)

      true ->
        # receive_damage("jing", 30)：降低精力并落盘
        new_vitals = Vitals.damage(vitals, :jing, @jing_damage)
        new_meta = %{meta | vitals: new_vitals}
        new_character = %{character | meta: new_meta}
        Records.save(new_character)
        conn = put_character(conn, new_character)

        # message_vision：房间广播
        conn = Helpers.broadcast_vision(conn, room_id, @study_text)

        # improve_skill("buddhism", 1)：佛学 < 100 时 +1，否则太浅显
        buddhism = Stats.skill(stats, "buddhism")

        cond do
          buddhism < @buddhism_limit ->
            {new_stats, _} = Stats.improve_skill(stats, "buddhism")
            final_meta = %{new_meta | stats: new_stats}
            final_character = %{new_character | meta: final_meta}
            Records.save(final_character)
            conn = put_character(conn, final_character)
            Helpers.render_to_player(conn, @learned_text)

          true ->
            Helpers.render_to_player(conn, @shallow_text)
        end
    end
  end

  # conn.character 取当前角色（与 room_leave_handlers / room_item_init 口径一致）
  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
