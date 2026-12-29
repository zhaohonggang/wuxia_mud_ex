defmodule Kantele.World.RoomActions.Changan.Huozhan.Work do
  @moduledoc """
  `d/changan/huozhan.c` 的 `do_work` / `reset_work`（`add_action("do_work", "work")`）。

  LPC 原文：

      int do_work(string arg)
      {
          object ob, me;
          me = this_player();
          if (! me->query_temp("working_in_huozhan"))
          {
              if (me->query("qi") < 25 || me->query("jing") < 25)
                  return notify_fail("你可是累坏了，干不动了。\n");
              message_vision("$N从车上卸下一袋袋的大米，又垒在墙边，累的腰酸腿疼！\n", me);
              me->receive_damage("qi", 20);
              me->receive_damage("jing", 20);
              ob = new("/clone/money/coin");
              ob->set_amount(10);
              ob->move(me);
              message_vision("梁老板笑眯眯地对$N说：辛苦啦，这是你的工钱。\n", me);
              me->set_temp("working_in_huozhan", 1);
              remove_call_out("reset_work");
              call_out("reset_work", 2 + random(3), me);
          } else
          {
              message_vision("梁老板赶紧把$N扶起来：先歇一会儿。\n", me);
          }
          return 1;
      }

  ## 移植要点

  - `query("qi") < 25 || query("jing") < 25` 用 `vitals.qi` / `vitals.jing` 判定；
    扣减走 `Vitals.damage/3`（与 `receive_damage` 同义），不伤上限。
  - `new("/clone/money/coin")->set_amount(10)` 映射为扁平铜钱 `meta.coins + 10`
    （与 `City.Bet` 一致，不额外造货币实例）。
  - `working_in_huozhan` 会话 temp 由 `PlayerMeta.put_temp/3` 写入；
    `reset_work` 由 `:timer.apply_after/4` 在 2~4 秒后通过 `trap/effect` 事件
    的 `{:delete_temp, "working_in_huozhan"}` 清除（与其余 `call_out` 移植同口径）。
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kalevala.Event
  alias Kantele.Character.{PlayerMeta, Records, Vitals}
  alias Kantele.World.RoomActions.Helpers

  @room_id "changan:huozhan"
  @temp_key "working_in_huozhan"
  @too_tired "你可是累坏了，干不动了。\n"
  @unload "$N从车上卸下一袋袋的大米，又垒在墙边，累的腰酸腿疼！\n"
  @paid "梁老板笑眯眯地对$N说：辛苦啦，这是你的工钱。\n"
  @rest "梁老板赶紧把$N扶起来：先歇一会儿。\n"
  @wage 10
  @cost 20
  @min_vital 25

  @impl true
  def run(conn, %{room_id: @room_id}) do
    character = Helpers.current(conn)
    meta = character.meta || %PlayerMeta{}
    vitals = meta.vitals || %Vitals{}

    cond do
      PlayerMeta.get_temp(meta, @temp_key) ->
        Helpers.broadcast_vision(conn, @room_id, @rest)

      vitals.qi < @min_vital or vitals.jing < @min_vital ->
        Helpers.render_to_player(conn, @too_tired)

      true ->
        work(conn, character, meta, vitals)
    end
  end

  def run(_conn, _params), do: :not_handled

  defp work(conn, character, meta, vitals) do
    vitals = vitals |> Vitals.damage(:qi, @cost) |> Vitals.damage(:jing, @cost)
    meta = %{meta | vitals: vitals, coins: (meta.coins || 0) + @wage}
    meta = PlayerMeta.put_temp(meta, @temp_key, 1)
    character = %{character | meta: meta}
    Records.save(character)

    conn =
      conn
      |> put_character(character)
      |> Helpers.broadcast_vision(@room_id, @unload)
      |> Helpers.broadcast_vision(@room_id, @paid)

    schedule_reset(character.pid)
    conn
  end

  @doc "排定 `call_out(\"reset_work\", 2 + random(3), me)` 的等价定时清理。"
  def schedule_reset(pid) when is_pid(pid) do
    delay_ms = (2 + :rand.uniform(3)) * 1_000
    :timer.apply_after(delay_ms, __MODULE__, :fire_reset, [pid])
    :ok
  end

  def schedule_reset(_pid), do: :ok

  @doc "`:timer.apply_after/4` 回调：向角色进程下发 `delete_temp` 副作用。"
  def fire_reset(pid) when is_pid(pid) do
    send(pid, %Event{
      from_pid: self(),
      topic: "trap/effect",
      data: %{effects: [{:delete_temp, @temp_key}]}
    })

    :ok
  end

  def fire_reset(_pid), do: :ok
end
