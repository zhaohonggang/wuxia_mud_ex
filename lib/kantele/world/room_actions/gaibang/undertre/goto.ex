defmodule Kantele.World.RoomActions.Gaibang.Undertre.Goto do
  @moduledoc """
  `d/gaibang/undertre.c` 的 `do_goto` / `arrival` / `look_map`
  （`add_action("do_goto", "goto")`；丐帮密道直达 15 座城市）。

  ## LPC 原文（`d/gaibang/undertre.c:39-185`）

      if (me->query("family/family_name") != "丐帮")
          return notify_fail("\\n你朝密道走去，突闻一股恶臭从洞内传出，使你连忙止步。\\n");
      if (! arg || arg == "") return notify_fail("你要去哪里？\\n");
      switch (arg) { ... 15 个城市，中文名与拼音名并列 ...
          default: return notify_fail("没有通向那个方向的密道。\\n"); }
      arrive = find_object(room) || load_object(room);
      message_vision("$N耸了耸肩，朝" + name + "密道内走去。\\n", me);
      midao = new(__DIR__"midao");
      me->move(midao);
      me->start_call_out((: call_other, __FILE__, "arrival", me, midao, arrive :), 3);
      // arrival: tell_object(me, "\\n你在漆黑的密道中穿梭着，突然眼前一亮。\\n\\n"); me->move(arrive);

  ## ex 对应

  - `family/family_name` → `MoveStone.family_name/1`
  - `switch` 表 → `@destinations`（中文名 + 拼音名 → `{目标房间 id, 城市名}`），
    15 个目标房间均在对应 zone UCL 中存在
  - `look_map()` 的静态路线图 → `data/world/gaibang.ucl` 的 `rooms.undertre.item_desc.map`，
    `look map` / `l map` 走 `item_desc` 通道展示（文案逐行对齐）
  - `message_vision` → `Helpers.broadcast_vision/3`（`$N` 归一为 `{npc}`）
  - `me->move(midao)` + `call_out("arrival", 3)`：ex 不建临时「密道容器对象」，
    改用 `:timer.apply_after(3000, ...)` + `trap/effect` 事件把 `:text` 与
    `:force_move` 按玩家 pid 下发，3 秒后落到目标房间；对应 `midao.c`
    临时副本 10 秒后 `destruct_me()` 的清理机制在 ex 中无需存在（无临时对象）。
  """
  use Kantele.World.RoomAction

  alias Kalevala.Event
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.MoveStone

  @family "丐帮"
  @delay_ms 3_000

  @wrong_family "\n你朝密道走去，突闻一股恶臭从洞内传出，使你连忙止步。\n"
  @what "你要去哪里？\n"
  @no_tunnel "没有通向那个方向的密道。\n"
  @departure "$N耸了耸肩，朝%{name}密道内走去。\n"
  @arrival "\n你在漆黑的密道中穿梭着，突然眼前一亮。\n\n"

  # LPC undertre.c:52-147 switch(arg) 全 15 个目的地（中文 + 拼音）
  @destinations %{
    "fuzhou" => {"fuzhou:yushan", "福州"},
    "福州" => {"fuzhou:yushan", "福州"},
    "xiangyang" => {"xiangyang:xiaorong1", "襄阳"},
    "襄阳" => {"xiangyang:xiaorong1", "襄阳"},
    "suzhou" => {"suzhou:chitang", "苏州"},
    "苏州" => {"suzhou:chitang", "苏州"},
    "hangzhou" => {"hangzhou:yuhuangshan", "杭州"},
    "杭州" => {"hangzhou:yuhuangshan", "杭州"},
    "chengdu" => {"chengdu:wuhouci", "成都"},
    "成都" => {"chengdu:wuhouci", "成都"},
    "jingzhou" => {"jingzhou:xxend", "荆州"},
    "荆州" => {"jingzhou:xxend", "荆州"},
    "nanyang" => {"shaolin:ruzhou", "南阳"},
    "南阳" => {"shaolin:ruzhou", "南阳"},
    "foshan" => {"foshan:youtiaopu", "佛山"},
    "佛山" => {"foshan:youtiaopu", "佛山"},
    "dali" => {"dali:dahejieeast", "大理"},
    "大理" => {"dali:dahejieeast", "大理"},
    "hengyang" => {"hengyang:hengyang1", "衡阳"},
    "衡阳" => {"hengyang:hengyang1", "衡阳"},
    "changan" => {"changan:minju3", "长安"},
    "长安" => {"changan:minju3", "长安"},
    "beijing" => {"beijing:minju_y", "北京"},
    "北京" => {"beijing:minju_y", "北京"},
    "kaifeng" => {"kaifeng:jiaomen", "开封"},
    "开封" => {"kaifeng:jiaomen", "开封"},
    "zhongzhou" => {"zhongzhou:inpomiao", "中州"},
    "中州" => {"zhongzhou:inpomiao", "中州"},
    "luoyang" => {"luoyang:nantou", "洛阳"},
    "洛阳" => {"luoyang:nantou", "洛阳"}
  }

  @impl true
  def run(conn, %{verb: "goto", trailing: arg, room_id: room_id}) do
    do_goto(conn, room_id, String.trim(arg))
  end

  def run(conn, _params), do: conn

  defp do_goto(conn, room_id, arg) do
    cond do
      MoveStone.family_name(current(conn)) != @family ->
        Helpers.render_to_player(conn, @wrong_family)

      arg == "" ->
        Helpers.render_to_player(conn, @what)

      true ->
        case Map.get(@destinations, arg) do
          nil ->
            Helpers.render_to_player(conn, @no_tunnel)

          {target_room_id, name} ->
            conn
            |> Helpers.broadcast_vision(
              room_id,
              String.replace(@departure, "%{name}", name)
            )
            |> schedule_arrival(current(conn).pid, target_room_id)
        end
    end
  end

  defp schedule_arrival(conn, pid, target_room_id) when is_pid(pid) do
    :timer.apply_after(@delay_ms, __MODULE__, :fire_arrival, [pid, target_room_id])
    conn
  end

  defp schedule_arrival(conn, _pid, _target_room_id), do: conn

  # LPC `arrival(me, midao, arrive)` 的延时回调：按 pid 下发私有文案 + 强制移动。
  def fire_arrival(pid, target_room_id) when is_pid(pid) do
    send(pid, %Event{
      from_pid: self(),
      topic: "trap/effect",
      data: %{
        effects: [
          {:text, @arrival},
          {:force_move, target_room_id}
        ]
      }
    })

    :ok
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
