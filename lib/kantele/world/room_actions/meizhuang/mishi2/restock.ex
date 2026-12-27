defmodule Kantele.World.RoomActions.Meizhuang.Mishi2.Restock do
  @moduledoc """
  `d/meizhuang/mishi2.c::reset` 的灌木补给（柳园 `guanmu` 内的「无忧红花 + 朱果」）。

  LPC 原文：

      void reset()
      {
              object *inv;
              object con, item, guanmu;
              ::reset();
              guanmu= present("guanmu", this_object());
              inv = all_inventory(guanmu);
              if( !sizeof(inv)) {
              con = new(__DIR__"obj/honghua");
              item = new(__DIR__"obj/zhuguo");
              item->move(con);
              con->move(guanmu);
              }
      }

  ## 移植要点

  - LPC 驱动周期调用房间 `reset()`；ex 以模块加载时启动的 5 分钟定时器
    （`@on_load`）等价实现，与 `xiaoyao/shantang/order.ex` 同套路。
  - `guanmu` 与 `honghua` 均为容器（`is_container = true`，`max_encumbrance`
    8000 / 80），`zhuguo` 装在 `honghua` 内、`honghua` 装在 `guanmu` 内。
    `Container.place_contents/2` 双写嵌入层与实例层，保证 `take`/`put` 一致。
  - 仅当 `guanmu` 当前内容为空才补给（对应 `if (!sizeof(inv))`）。
  """
  alias Kalevala.World.Item.Instance, as: ItemInstance
  alias Kantele.World.Container
  alias Kantele.World.Room

  @room_id "meizhuang:mishi2"
  @guanmu_id "meizhuang:guanmu"
  @honghua_id "meizhuang:honghua"
  @zhuguo_id "meizhuang:zhuguo"
  @reset_interval_ms 300_000

  @on_load :init_restock_timer

  @doc "模块加载时启动周期补给定时器（对应 LPC reset() 周期）。"
  def init_restock_timer do
    :timer.send_interval(@reset_interval_ms, __MODULE__, :restock)
    :ok
  end

  @doc "LPC mishi2.c::reset 等价：灌木内容为空时补一朵无忧红花（内装一颗朱果）。"
  def restock do
    case Room.item_instances_by_id(@room_id) do
      instances when is_list(instances) ->
        case Enum.find(instances, &(&1.item_id == @guanmu_id)) do
          nil -> :ok
          guanmu -> restock_guanmu(guanmu)
        end

      _ ->
        :ok
    end
  end

  defp restock_guanmu(guanmu) do
    if Container.contents(guanmu) == [] do
      zhuguo = %ItemInstance{
        id: ItemInstance.generate_id(),
        item_id: @zhuguo_id,
        created_at: DateTime.utc_now()
      }

      honghua =
        %ItemInstance{
          id: ItemInstance.generate_id(),
          item_id: @honghua_id,
          created_at: DateTime.utc_now()
        }
        |> Container.place_contents([zhuguo])

      Room.put_into_room_item(@room_id, guanmu.id, [honghua], fn contents ->
        if contents == [], do: {:ok, :empty}, else: :full
      end)
    else
      :ok
    end
  end
end
