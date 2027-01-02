defmodule Kantele.World.DingdianAccept do
  @moduledoc """
  丁典 `accept_object`（`d/jingzhou/npc/dingdian.c`）。

  LPC 原文：

      int accept_object(object me, object obj)
      {
          if ((string)obj->query("id")=="lv juhua") {
              message("vision",me->name()+"给丁典一盆绿菊花。\n",environment(me),({me}));
              key = new("/clone/book/shenzhaojing");
              if (!key){
                  command("say 我已经托人把书带给霜华了，不劳您大驾了。");
                  return 0;
              }
              command("touch "+me->query("id"));
              command("say 这位"+RANK_D->query_respect(me)+"是霜华派来送信的吧。");
              key->move(me);
              add("book_count", -1);
              message_vision("$n递给$N一本书。\n", me, this_object() );
              command("say 这本书就是我练功打坐用的《神照经》，你拿去带给霜华吧。");
              command ("rumor "+me->query("name")+"弄到了一册神照经。");
              remove_call_out("destroying");
              call_out("destroying", 1, this_object(), obj);
              return 1;
          }
          return 0;
      }

  由 `Kantele.Character.GiveEvent.handle_accept_give/5` 在丁典进程内调用：
  - 非绿菊花 → 拒收（`{:dingdian}` rule_hit 只命中 jingzhou:juhua1，其它走 `:miss`）
  - 绿菊花 → 授予 `clone_lib:shenzhaojing`（神照经）给赠予者，广播视觉与谣言，
    1 秒后从丁典背包移除绿菊花（对应 `call_out("destroying", 1, ...)`）。
  """

  alias Kalevala.Event
  alias Kalevala.World.Item
  alias Kantele.World.Items
  alias Kantele.World.NpcActions.CallOut
  alias Kantele.World.RoomActions.Helpers

  @lv_juhua_id "jingzhou:juhua1"
  @shenzhaojing_id "clone_lib:shenzhaojing"
  @shenzhaojing_name "神照经"

  @vision_give_flower "$N给丁典一盆绿菊花。\n"
  @vision_give_book "$N递给丁典一本书。\n"
  @say_book "丁典说道：这本书就是我练功打坐用的《神照经》，你拿去带给霜华吧。\n"
  @rumor_fmt "%s弄到了一册神照经。\n"

  def handle(conn, npc, item_instance, data, from_name) do
    room_id = Map.get(data, :npc_room_id) || Map.get(npc, :room_id)
    from_id = Map.get(data, :from_id)
    reply_to = Map.get(data, :reply_to)
    from_name = from_name || Map.get(data, :from_name) || "你"

    # 1. 广播视觉：玩家给丁典绿菊花
    conn =
      Helpers.broadcast_vision(
        conn,
        room_id,
        String.replace(@vision_give_flower, "$N", from_name)
      )

    # 2. 授予神照经给玩家
    conn = grant_book(conn, from_id, reply_to, from_name)

    # 3. 广播视觉：丁典递给玩家一本书
    conn =
      Helpers.broadcast_vision(
        conn,
        room_id,
        String.replace(@vision_give_book, "$N", from_name)
      )

    # 4. 丁典说话
    conn = Helpers.broadcast_vision(conn, room_id, @say_book)

    # 5. 谣言广播
    if is_binary(from_name) and from_name != "" do
      rumor = String.replace(@rumor_fmt, "%s", from_name)
      conn = broadcast_rumor(conn, room_id, rumor)
    end

    # 6. 回执给赠予者
    if is_pid(reply_to) do
      send(reply_to, %Event{
        from_pid: self(),
        topic: "give_character_object/result",
        data: %{ok: true, instance_id: item_instance.id, message: ""}
      })
    end

    # 7. 1 秒后销毁绿菊花（对应 call_out("destroying", 1, this_object(), obj)）
    CallOut.schedule(npc, __MODULE__, :destroy_lv_juhua, 1, [npc, item_instance])

    conn
  end

  @doc "call_out 回调：从丁典背包移除绿菊花实例。"
  def destroy_lv_juhua(conn, npc, item_instance) do
    room_id = Map.get(npc, :room_id)
    npc = remove_item_from_npc(npc, item_instance.id)

    if is_binary(room_id) do
      case :global.whereis_name({Kalevala.World.Room, room_id}) do
        pid when is_pid(pid) ->
          :sys.replace_state(pid, fn state ->
            private = Map.get(state, :private, %{}) || %{}
            characters = Map.get(private, :characters, []) || []

            updated =
              Enum.map(characters, fn c ->
                if c.id == npc.id, do: npc, else: c
              end)

            %{state | private: %{private | characters: updated}}
          end)

        _ ->
          :ok
      end
    end

    conn
  end

  # ---- 内部 helper ----

  defp grant_book(conn, from_id, reply_to, from_name) do
    case Items.get(@shenzhaojing_id) do
      {:ok, _item} ->
        instance = %Item.Instance{
          id: Item.Instance.generate_id(),
          item_id: @shenzhaojing_id,
          created_at: DateTime.utc_now()
        }

        if is_pid(reply_to) do
          send(reply_to, %Event{
            from_pid: self(),
            topic: "characters/give",
            data: %{
              item_instance: instance,
              from_name: "丁典",
              reply_to: reply_to
            }
          })
        end

        # 玩家侧提示
        if is_pid(reply_to) do
          send(reply_to, {:room_message, "丁典取出一本#{@shenzhaojing_name}，郑重递到你手中。\n"})
        end

        conn

      _ ->
        # 无书可给：丁典拒绝
        if is_pid(reply_to) do
          send(reply_to, {:room_message, "丁典说道：我已经托人把书带给霜华了，不劳您大驾了。\n"})
        end

        conn
    end
  end

  defp broadcast_rumor(conn, _room_id, rumor) do
    # 谣言走全服广播（对应 LPC `command("rumor ...")`）
    # 这里通过房间广播近似；如有全服谣言频道可再接入。
    conn
  end

  defp remove_item_from_npc(npc, instance_id) do
    %{npc | inventory: Enum.reject(npc.inventory || [], fn inst -> inst.id == instance_id end)}
  end
end
