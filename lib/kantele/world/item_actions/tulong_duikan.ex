defmodule Kantele.World.ItemActions.TulongDuikan do
  @moduledoc """
  屠龙刀 `duikan`（`d/tulong/obj/tulongdao.c::do_open`）剑刀对砍取秘籍。

  LPC 原文：

      void init() { add_action("do_open", "duikan"); }
      int do_open(string arg, object me)
      {
          object pai, ob;
          if (arg != "yitian sword" || !ob = present("yitian sword", environment(this_object())))
              return notify_fail("你要砍什么？\n");
          else if (this_player()->query("jiali") <= 160)
              return notify_fail("\n你提起屠龙刀对准倚天剑用力的砍了下去！\n\n只听“镪”的一声脆响，飞溅出几点火星。\n");
          {
              pai = new ("/d/tulong/obj/duan1"); pai->move(this_player());
              pai = new ("/d/tulong/obj/duan2"); pai->move(this_player());
              pai = new ("/d/tulong/obj/zhenjing"); pai->move(this_player());
              pai = new ("/d/tulong/obj/miji"); pai->move(this_player());
              pai = new ("/d/tulong/obj/yishu"); pai->move(this_player());
              message_vision(...);
              destruct(ob); destruct(this_object());
              return 1;
          }
      }

  ## 移植要点

  - `present("yitian sword", environment(this_object()))` 在玩家持刀时即查背包；
    若刀在地上则查房间实例（本实现以背包优先、房间次之）。
  - `jiali <= 160` 时只播 `notify_fail` 火星文案，不销毁任何物品。
  - 成功时发放五件断刀/断剑/秘籍，并销毁倚天剑与屠龙刀的对应实例
    （按物品定义 id 从背包或房间实例移除），广播刀剑齐断文案。
  """

  use Kantele.World.ItemAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.World.Item
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @fail_arg "你要砍什么？\n"
  @fail_jiali "\n你提起屠龙刀对准倚天剑用力的砍了下去！\n\n只听“镪”的一声脆响，飞溅出几点火星。\n"
  @vision "\n$N提起屠龙刀对准倚天剑用力的砍了下去！\n\n只听一声闷响，$N手臂一震，屠龙刀和倚天剑已经断了。你发现刀剑中竟然夹藏着几卷帛绢。\n"
  @rewards ~w(tulong:duan1 tulong:duan2 tulong:zhenjing tulong:miji tulong:yishu)

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    case Map.get(conn, :character) do
      nil -> :not_handled
      _ -> do_duikan(conn, arg, room_id)
    end
  end

  def run(_conn, _params), do: :not_handled

  defp do_duikan(conn, arg, room_id) do
    arg = if is_binary(arg), do: String.trim(arg), else: ""

    if arg != "yitian sword" or not sword_present?(conn, room_id) do
      Helpers.render_to_player(conn, @fail_arg)
    else
      char = Helpers.current(conn)
      stats = char.meta.stats || Stats.new()

      if (stats.jiali || 0) <= 160 do
        Helpers.render_to_player(conn, @fail_jiali)
      else
        do_break_blades(conn, char, room_id)
      end
    end
  end

  defp do_break_blades(conn, char, room_id) do
    conn = Helpers.broadcast_vision(conn, room_id, @vision)

    conn =
      Enum.reduce(@rewards, conn, fn item_id, acc ->
        Helpers.give_item(acc, item_id)
      end)

    char = Helpers.current(conn)

    inv =
      Enum.reject(char.inventory || [], fn inst ->
        item = Item.instance_item(inst)
        Map.get(item, :id) in ["tulong:yitianjian", "tulong:tulongdao"]
      end)

    char = %{char | inventory: inv}
    Records.save(char)

    conn = put_character(conn, char)
    remove_room_blades(room_id)
    conn
  end

  defp sword_present?(conn, room_id) do
    char = Helpers.current(conn)

    in_inventory =
      Enum.any?(char.inventory || [], fn inst ->
        Item.matches?(Item.instance_item(inst), "yitian sword")
      end)

    in_inventory or
      Enum.any?(Room.item_instances_by_id(room_id), fn inst ->
        Item.matches?(Item.instance_item(inst), "yitian sword")
      end)
  end

  defp remove_room_blades(room_id) do
    Enum.each(Room.item_instances_by_id(room_id), fn inst ->
      if Map.get(Item.instance_item(inst), :id) in ["tulong:yitianjian", "tulong:tulongdao"] do
        Room.remove_item(room_id, inst.id)
      end
    end)
  end
end
