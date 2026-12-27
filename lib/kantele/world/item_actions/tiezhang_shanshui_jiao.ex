defmodule Kantele.World.ItemActions.TiezhangShanshuiJiao do
  @moduledoc """
  铁掌帮山水画（`tiezhang:shanshui`）的 `do_jiao`（`add_action("do_jiao","jiao")` +
  `add_action("do_jiao","water")`）。

  LPC 原文（`d/tiezhang/obj/shanshui.c`）：

      int do_jiao(string arg)
      {
          object me=this_player();
          object* inv;
          int i, remaining;

          if (!id(arg)) return 0;
          inv = all_inventory(me);
          for (i = 0; i < sizeof(inv); i++) {
              if (mapp(inv[i]->query("liquid"))) {
                  if ((remaining = inv[i]->query("liquid/remaining")) > 0) {
                      write("你从" + inv[i]->query("name") + "里倒出些" + inv[i]->query("liquid/name") + "来，涂在画上。\\n");
                      write("忽见画的右下角依稀露出几行字迹：“..穆遗书，..铁掌..，中....峰，第二..节。”\\n");
                      me->set_temp("wumu_shanshui", 1);
                      remaining--;
                      inv[i]->set("liquid/remaining",remaining);
                      return 1;
                  }
                  else {
                      write("你的" + inv[i]->query("name") + "已经空了，再也挤不出一滴" + inv[i]->query("liquid/name") + "了！\\n");
                      return 1;
                  }
              }
          }
          write("你的身上没有带盛水的器具！\\n");
          return 1;
      }

  ## 移植要点

  - 背包按序找**第一件带 liquid 定义**的容器：remaining > 0 倒一滴（remaining-1、
    置 `wumu_shanshui` temp=1、两行 write）；remaining <= 0 直接输出「已经空了」。
  - 全部没有液体容器 → 「你的身上没有带盛水的器具！」。
  - 液体状态走 `Kantele.World.Item.Liquid.state/2` / `put_state/2`（实例级状态）。
  """

  use Kantele.World.ItemAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.World.Item
  alias Kantele.World.Item.Liquid
  alias Kantele.World.RoomActions.Helpers

  @pour_text "你从{container}里倒出些{liquid_name}来，涂在画上。\n"
  @reveal_text "忽见画的右下角依稀露出几行字迹：“..穆遗书，..铁掌..，中....峰，第二..节。”\n"
  @empty_text "你的{container}已经空了，再也挤不出一滴{liquid_name}了！\n"
  @no_container "你的身上没有带盛水的器具！\n"

  @impl true
  def run(conn, %{trailing: arg, item: item}) do
    if is_binary(arg) and String.trim(arg) != "" and Item.matches?(item, arg) do
      pour(conn)
    else
      :not_handled
    end
  end

  def run(_conn, _params), do: :not_handled

  defp pour(conn) do
    character = Helpers.current(conn)
    inventory = List.wrap(character.inventory)

    case Enum.find(inventory, fn inst ->
           Liquid.definition(Item.instance_item(inst)) != nil
         end) do
      nil ->
        Helpers.render_to_player(conn, @no_container)

      inst ->
        item_def = Item.instance_item(inst)
        liquid = Liquid.state(item_def, inst)
        container_name = item_def.name
        liquid_name = Map.get(liquid, :name) || "液体"

        if (liquid.remaining || 0) > 0 do
          pour_one(conn, character, inst, liquid, container_name, liquid_name)
        else
          Helpers.render_to_player(
            conn,
            String.replace(@empty_text, "{container}", to_string(container_name))
            |> String.replace("{liquid_name}", to_string(liquid_name))
          )
        end
    end
  end

  defp pour_one(conn, character, inst, liquid, container_name, liquid_name) do
    new_inst = Liquid.put_state(inst, %{liquid | remaining: liquid.remaining - 1})

    inventory =
      Enum.map(List.wrap(character.inventory), fn i ->
        if i.id == inst.id, do: new_inst, else: i
      end)

    meta = PlayerMeta.put_temp(character.meta, "wumu_shanshui", 1)
    character = %{character | inventory: inventory, meta: meta}
    Records.save(character)

    conn
    |> put_character(character)
    |> Helpers.render_to_player(
      String.replace(@pour_text, "{container}", to_string(container_name))
      |> String.replace("{liquid_name}", to_string(liquid_name))
    )
    |> Helpers.render_to_player(@reveal_text)
  end
end
