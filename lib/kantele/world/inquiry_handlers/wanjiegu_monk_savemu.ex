defmodule Kantele.World.InquiryHandlers.WanjieguMonkSavemu do
  @moduledoc """
  万劫谷黄眉大师 `savemu()` 问询（`d/wanjiegu/npc/monk.c`）。

  LPC 原文：

      set("inquiry", ([
          "救人" : (: savemu :),
          "救木婉清" : (: savemu :),
          "help" : (: savemu :),
      ]) );

      int savemu()
      {
          object obj;

          if(obj = present("duan yanqing", environment(this_object()) ) ) {
              command("say 好吧，你拿解药给木姑娘，我来缠住段延庆。\n");
              this_object()->kill_ob(obj);
              obj->kill_ob(this_object());
          } else
              command("say 木姑娘在里面，快拿解药给她。\n");
          return 1;
      }

  `duan yanqing` 即 `duan:duanyq`（UCL `wanjiegu:backyard` 同房的青袍客）。
  命中时经 `npc/call-out` 把 `fight_duan/1` 投回黄眉大师自己的进程，
  由 `NpcAttack.kill_ob/2` 发双向 `combat/start`。
  """

  alias Kalevala.Event
  alias Kantele.World.NpcActions.NpcAttack
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @duan_names ["段延庆", "duan yanqing", "duanyq", "duan:duanyq"]
  @fight_line "黄眉大师说道：好吧，你拿解药给木姑娘，我来缠住段延庆。\n"
  @hint_line "黄眉大师说道：木姑娘在里面，快拿解药给她。\n"

  def run(conn, _config, data) when is_map(data) do
    asker_id = Map.get(data, :asker_id)
    room_id = Map.get(data, :npc_room_id)

    if asker_id == conn.character.id and is_binary(room_id) do
      case find_duan(room_id) do
        nil ->
          Helpers.broadcast_vision(conn, room_id, @hint_line)

        _duan ->
          conn = Helpers.broadcast_vision(conn, room_id, @fight_line)

          case Map.get(data, :npc_pid) do
            pid when is_pid(pid) ->
              send(pid, %Event{
                from_pid: self(),
                topic: "npc/call-out",
                data: %{module: __MODULE__, function: :fight_duan, args: []}
              })

            _ ->
              :ok
          end

          conn
      end
    else
      conn
    end
  end

  def run(conn, _config, _data), do: conn

  @doc "`npc/call-out` 回调（黄眉大师进程内）：`kill_ob(obj); obj->kill_ob(this_object());`"
  def fight_duan(conn) do
    npc = conn.character
    room_id = Map.get(npc, :room_id)

    if is_binary(room_id) do
      case find_duan(room_id) do
        nil -> :ok
        duan -> NpcAttack.kill_ob(npc, duan)
      end
    else
      :ok
    end

    conn
  end

  defp find_duan(room_id) do
    case Room.snapshot(room_id) do
      %{private: %{characters: chars}} when is_list(chars) ->
        Enum.find(chars, fn c ->
          c != nil and
            (Map.get(c, :id) in @duan_names or
               Map.get(c, :name) in @duan_names or
               Enum.any?(List.wrap(get_in(c, [:meta, :aliases])), &(&1 in @duan_names)))
        end)

      _ ->
        nil
    end
  end
end
