defmodule Kantele.World.RoomActions.Death.Yinyangta18.Fang do
  @moduledoc """
  阴阳塔顶（`d/death/yinyangta18.c`）的 `do_fang`（`add_action("do_fang", "put"/"fang")`）。

  LPC 原文顺序：

      if (me->is_busy())                       return notify_fail("你现在正忙着呢。\\n");
      if (present("zhu que", environment(me))) return notify_fail("朱雀已经现身了，还寻什么呀，赶快战斗吧！\\n");
      if (query("zhuque") < 1)                 return notify_fail("朱雀已经被宰了，你再怎么寻也是寻不到的！\\n");
      if (arg != "qise yingluo")               return notify_fail("你必须放上至宝七色璎珞，才能招引神兽朱雀！\\n");
      if (!objectp(ob = present("qise yingluo", me)))
                                               return notify_fail("你身上没有至宝七色璎珞！\\n");
      destruct(ob);
      message_vision("\\n$N你小心翼翼的将至宝七色璎珞放到供奉台，开始目不转睛的寻找朱雀。\\n", me);
      ob1 = new("/d/death/npc/zhuque"); ob1->move(environment(me));
      message_vision("\\n神兽朱雀受到至宝七色璎珞的招引，突然出现在供奉台，你顿时大喜！\\n", me);

  `notify_fail` 对应 EX `Common.render/2`（私聊错误文案，返回 `conn` 表示已消费输入）。
  `room.state["zhuque"]` 缺省按 LPC `create()` 的 `set("zhuque", 1)` 取 1。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Huashan.Common

  @room_id "death:yinyangta18"
  @item "qise yingluo"
  @npc_id "death:zhuque"

  @msg_busy "你现在正忙着呢。\n"
  @msg_present "朱雀已经现身了，还寻什么呀，赶快战斗吧！\n"
  @msg_slain "朱雀已经被宰了，你再怎么寻也是寻不到的！\n"
  @msg_wrong_arg "你必须放上至宝七色璎珞，才能招引神兽朱雀！\n"
  @msg_no_item "你身上没有至宝七色璎珞！\n"

  @vision_place "\n$N你小心翼翼的将至宝七色璎珞放到供奉台，开始目不转睛的寻找朱雀。\n"
  @vision_spawn "\n神兽朱雀受到至宝七色璎珞的招引，突然出现在供奉台，你顿时大喜！\n"

  @zhuque_identifiers ["death:zhuque", "zhu que", "zhuque", "朱雀"]

  @impl true
  def run(conn, %{verb: verb, trailing: arg, room_id: @room_id})
      when verb in ["put", "fang"] do
    cond do
      Common.busy?(Common.current(conn)) ->
        Common.render(conn, @msg_busy)

      zhuque_present?(conn) ->
        Common.render(conn, @msg_present)

      not zhuque_available?(conn) ->
        Common.render(conn, @msg_slain)

      String.trim(arg) != @item ->
        Common.render(conn, @msg_wrong_arg)

      not Helpers.carries?(Common.current(conn), @item) ->
        Common.render(conn, @msg_no_item)

      true ->
        summon(conn)
    end
  end

  def run(_conn, _params), do: :not_handled

  def zhuque_available?(conn) do
    value =
      case Map.get(conn.private, :zhuque_state) do
        nil -> Room.get_state_by_id(@room_id, "zhuque")
        override -> override
      end

    case value do
      nil -> true
      v when is_integer(v) -> v >= 1
      _ -> true
    end
  end

  def zhuque_present?(conn) do
    chars = Room.characters_for_conn(conn)
    chars = if chars == [], do: Room.npc_characters_by_id(@room_id), else: chars

    Enum.any?(chars, fn c ->
      meta = Map.get(c, :meta) || %{}
      aliases = Map.get(meta, :aliases) || Map.get(c, :aliases) || []
      values = [Map.get(c, :id), Map.get(c, :name)] ++ List.wrap(aliases)
      Enum.any?(values, &(&1 in @zhuque_identifiers))
    end)
  end

  defp summon(conn) do
    {_removed, conn} = Helpers.take_item(conn, @item)

    conn
    |> Common.vision(@room_id, @vision_place)
    |> spawn_zhuque()
    |> Common.vision(@room_id, @vision_spawn)
  end

  defp spawn_zhuque(conn) do
    zone_id = "death"

    with %Kalevala.Character{} = proto <- Kantele.World.find_npc_definition(@npc_id),
         sup when is_pid(sup) <-
           GenServer.whereis(Kalevala.World.CharacterSupervisor.global_name(zone_id)),
         npc = %{
           proto
           | id: Kalevala.Character.generate_id(),
             room_id: @room_id,
             meta: %{
               proto.meta
               | zone_id: zone_id,
                 combat: Kantele.Character.Combat.new(),
                 combat_config: %Kantele.Character.NPCConfig{spawn_room_id: @room_id}
             }
         },
         {:ok, _pid} <-
           Kalevala.World.start_character(npc,
             supervisor_name: sup,
             communication_module: Kantele.Communication,
             initial_controller: Kantele.Character.SpawnController,
             quit_view: {Kantele.Character.QuitView, "disconnected"}
           ) do
      conn
    else
      _ -> conn
    end
  rescue
    _ -> conn
  catch
    _, _ -> conn
  end
end
