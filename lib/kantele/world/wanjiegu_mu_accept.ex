defmodule Kantele.World.WanjieguMuAccept do
  @moduledoc """
  万劫谷木婉清 `accept_object` / `do_give`（`d/wanjiegu/npc/mu.c`）。

  LPC 原文：

      int accept_object(object who, object ob)
      {
          if (ob->name() == "绝情花") {
             message_vision("$N拿出一朵绝情花给木婉清。\\n",who);
             call_out("do_give", 1, who );
             return 1;
          }
          return 0;
      }

      void do_give(object me)
      {
          message_vision("木婉清将绝情花吃了下去，她中的「阴阳合和散」的药性解除了！\\n",me);
          command("say 太谢谢了，我这就要离开这是非之地，后会有期！");
          message_vision("木婉清取出一根彩菱往外一抛，身影如风一般飞了出去。\\n",me);
          message_vision("只听外面脚步声渐渐远去，又有人追了过去。\\n", me);
          me->add("combat_exp",random(60)+ 20 );
          me->add("potential",random(30) + 20);
          destruct( this_object() );
      }

  由 `Kantele.Character.GiveEvent.handle_accept_give/5` 在木婉清进程内调用：
  - 非绝情花 → 拒收，回执 `ok: false`（LPC `give.c` 的 `$n不肯要$N的…`）
  - 绝情花 → 播报接受句，1 秒后经 `CallOut.schedule` 回调 `do_give/2`：
    四段播报、给赠予者加 `combat_exp` 与 `potential`（经 `trap/effect`），
    并从房间移除木婉清实例（对应 `destruct(this_object())`）。
  """

  alias Kalevala.Event
  alias Kantele.World.NpcActions.CallOut
  alias Kantele.World.RoomActions.Helpers

  @flower_id "wanjiegu:flower"
  @flower_name "绝情花"
  @accept_vision "$N拿出一朵绝情花给木婉清。\n"
  @eat_line "木婉清将绝情花吃了下去，她中的「阴阳合和散」的药性解除了！\n"
  @say_line "木婉清说道：太谢谢了，我这就要离开这是非之地，后会有期！\n"
  @fly_line "木婉清取出一根彩菱往外一抛，身影如风一般飞了出去。\n"
  @away_line "只听外面脚步声渐渐远去，又有人追了过去。\n"

  def handle(conn, npc, item_instance, data, from_name) do
    room_id = Map.get(data, :npc_room_id) || Map.get(npc, :room_id)
    from_name = from_name || Map.get(data, :from_name) || "你"
    reply_to = Map.get(data, :reply_to)

    if item_instance.item_id == @flower_id or item_name_matches?(item_instance) do
      conn =
        Helpers.broadcast_vision(
          conn,
          room_id,
          String.replace(@accept_vision, "$N", from_name)
        )

      player_ref = %{
        id: Map.get(data, :from_id),
        pid: reply_to,
        name: from_name
      }

      CallOut.schedule(npc, __MODULE__, :do_give, 1, [player_ref])

      if is_pid(reply_to) do
        send(reply_to, %Event{
          from_pid: self(),
          topic: "give_character_object/result",
          data: %{
            ok: true,
            instance_id: item_instance.id,
            message: ""
          }
        })
      end

      conn
    else
      if is_pid(reply_to) do
        send(reply_to, %Event{
          from_pid: self(),
          topic: "give_character_object/result",
          data: %{ok: false, reason: "木婉清不肯要。"}
        })
      end

      conn
    end
  end

  @doc "`call_out(\"do_give\", 1, who)` 回调（木婉清进程内）。"
  def do_give(conn, player_ref) do
    npc = conn.character
    room_id = Map.get(npc, :room_id) || Map.get(Map.get(conn.private, :room) || %{}, :id)

    conn =
      Enum.reduce([@eat_line, @say_line, @fly_line, @away_line], conn, fn line, acc ->
        Helpers.broadcast_vision(acc, room_id, line)
      end)

    if is_pid(Map.get(player_ref, :pid)) do
      exp = :rand.uniform(60) + 20
      potential = :rand.uniform(30) + 20

      send(Map.get(player_ref, :pid), %Event{
        from_pid: self(),
        topic: "trap/effect",
        data: %{
          effects: [
            {:add, :combat_exp, exp},
            {:add, :potential, potential}
          ]
        }
      })
    end

    destruct_npc(room_id, npc)
    conn
  end

  defp destruct_npc(room_id, npc) when is_binary(room_id) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        :sys.replace_state(pid, fn state ->
          private = Map.get(state, :private, %{}) || %{}
          characters = Map.get(private, :characters, []) || []
          %{state | private: %{private | characters: Enum.reject(characters, &(&1.id == npc.id))}}
        end)

        if is_pid(Map.get(npc, :pid)), do: Process.exit(Map.get(npc, :pid), :shutdown)
        :ok

      _ ->
        :ok
    end
  end

  defp destruct_npc(_room_id, _npc), do: :ok

  defp item_name_matches?(%{item_id: item_id}) do
    case Kantele.World.Items.get(item_id) do
      {:ok, item} -> Map.get(item, :name) == @flower_name
      _ -> false
    end
  end
end
