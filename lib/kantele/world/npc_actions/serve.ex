defmodule Kantele.World.NpcActions.Serve do
  @moduledoc """
  P5-1c NPC 私有动词 `serve`（向厨师要吃的）。

  对应 LPC `d/meizhuang/npc/chushi.c`、`d/wuguan/npc/chushi.c` 与
  `d/songshan/npc/chushi.c` 的 `do_serve()`。前两份 LPC 实现逐字相同，复用一份
  handler；嵩山厨房的 `do_serve` 逻辑不同（门派门控 + 馒头/清水 + ricewater 计数），
  故在 `do_serve/3` 内按 `room_id` 分派。

  注册于：

  - `meizhuang:chufang`（梅庄厨房）—— 饭 + 茶
  - `wuguan:guofu_fanting`（郭府饭厅）—— 饭 + 茶
  - `songshan:songshan_chufang`（嵩山派厨房）—— 馒头 + 清水，仅嵩山派弟子

  ## 语义（meizhuang / wuguan）

  - 玩家身上同时有饭(`rice`)和茶(`tea`) → notify_fail「你身上不是还有么？」
  - 房间地上同时有饭和茶 → notify_fail「这周围不是还有么？」
  - 否则 message_vision「厨师将热气腾腾的饭菜递到$N手中」并发饭 + 茶各一件。

  ## 语义（songshan）

  - 玩家门派 !=「嵩山派」 → notify_fail 拒绝
  - 玩家身上已有馒头(`mantou`) → notify_fail 拒绝
  - 房间地上已有清水(`water`) → notify_fail 拒绝
  - 否则房间 `ricewater` 计数 > 0 → message_vision 发馒头 + 清水，计数 -1
  - 否则「没了」

  与 `Yao` 同约定：LPC `notify_fail` 渲染提示后即消耗本次输入（无同名
  二次命令，不会再落到默认「什么？」）。
  """
  use Kantele.World.NpcAction

  alias Kantele.World.NpcActions.Helpers
  alias Kantele.World.Room

  # LPC `new("/d/wuguan/obj/rice")` / `new("/d/wuguan/obj/tea")`
  @rice "wuguan:rice"
  @tea "wuguan:tea"

  # LPC `new("/d/room/obj/mantou")` / `new("/d/clone/obj/water")`
  @mantou "room:mantou"
  @water "clone_lib:water"

  @impl true
  def run(conn, %{room_id: room_id}) do
    if is_binary(room_id) and room_id != "" do
      do_serve(conn, room_id)
    else
      :not_handled
    end
  end

  defp do_serve(conn, room_id) do
    cond do
      # --- 嵩山派厨房：门控 + 馒头/清水 + ricewater 计数 ---
      room_id == "songshan:songshan_chufang" ->
        do_songshan_serve(conn, room_id, conn.character)

      # --- 梅庄/郭府厨房：饭 + 茶（原有逻辑） ---
      true ->
        do_meizhuang_wuguan_serve(conn, room_id, conn.character)
    end
  end

  defp do_meizhuang_wuguan_serve(conn, room_id, character) do
    cond do
      # LPC present("rice", me) && present("tea", me)
      Helpers.carries?(character, "rice") and Helpers.carries?(character, "tea") ->
        Helpers.render(conn, "厨师道：你身上不是还有么？吃完了再拿，别浪费食物。\n")

      # LPC present("rice", environment(me)) && present("tea", environment(me))
      Helpers.room_has_item?(room_id, "rice") and Helpers.room_has_item?(room_id, "tea") ->
        Helpers.render(conn, "厨师道：这周围不是还有么？吃完了再拿，别浪费食物。\n")

      true ->
        conn
        |> Helpers.broadcast(room_id, "\n厨师将热气腾腾的饭菜递到$N手中，笑道：你慢用。\n\n")
        |> Helpers.give_item(@rice)
        |> Helpers.give_item(@tea)
    end
  end

  defp do_songshan_serve(conn, room_id, character) do
    cond do
      # LPC: if (me->query("family/family_name") != "嵩山派") return notify_fail(...);
      Helpers.family_name(character) != "嵩山派" ->
        Helpers.render(conn, "厨师道：你不是嵩山派的弟子，没资格在这里要吃的。\n")
        conn

      # LPC: if (present("man tou", me)) return notify_fail(...);
      Helpers.carries?(character, "mantou") ->
        Helpers.render(conn, "厨师道：你身上不是还有馒头么？吃完了再来。\n")
        conn

      # LPC: if (present("water", environment(me))) return notify_fail(...);
      Helpers.room_has_item?(room_id, "water") ->
        Helpers.render(conn, "厨师道：这周围不是还有清水么？喝完了再来。\n")
        conn

      true ->
        # LPC: if (query("ricewater") > 0) { 给馒头 + 清水；add("ricewater", -1); }
        #      else { tell_object(me, "没了"); }
        case Room.get_state_by_id(room_id, "ricewater") do
          nil -> 0
          n when is_integer(n) -> n
          _ -> 0
        end
        |> then(fn remaining ->
          if remaining > 0 do
            conn
            |> Helpers.broadcast(room_id, "\n厨师将一个馒头和一碗清水递到$N手中，笑道：你慢用。\n\n")
            |> Helpers.give_item(@mantou)
            |> Helpers.give_item(@water)
            |> (fn c ->
                  Room.put_state_by_id(room_id, "ricewater", remaining - 1)
                  c
                end).()
          else
            Helpers.render(conn, "厨师道：没了，下次再来吧。\n")
            conn
          end
        end)
    end
  end
end
