defmodule Kantele.World.RoomActions.Shenfeng.Feicui1.Skeleton3 do
  @moduledoc """
  `d/shenfeng/obj/skeleton3.c::create()` 的「骸骨内藏飞驼金甲」分支。

  LPC 原文：

      if (clonep()) {
          set_default_object(__FILE__);
          ob = find_object(FEITUO);
          if (! ob) ob = load_object(FEITUO);
          if (! environment(ob))
                  ob->move(this_object());
      }

  `skeleton3` 在 UCL 中以 `room_items "feicui1"` 摆放（故对应 LPC `clonep()`），
  `/clone/lonely/feituo` 是全服单件；首次进入 `shenfeng:feicui1` 时把
  `clone_lib:feituo` 装进 `skeleton3` 容器（幂等，由 `SingletonItems.claim/2`
  保证全服唯一），玩家即可 `get feituo from skeleton`。
  """

  alias Kalevala.World.Item.Instance, as: ItemInstance
  alias Kantele.World.Container
  alias Kantele.World.Room
  alias Kantele.World.SingletonItems

  @room_id "shenfeng:feicui1"
  @skeleton3_id "shenfeng:skeleton3"
  @feituo_id "clone_lib:feituo"

  @doc "进入翡翠池时确保飞驼金甲装在骸骨内（幂等）。"
  def ensure_feituo(room_id \\ @room_id) do
    case Enum.find(Room.item_instances_by_id(room_id), &(&1.item_id == @skeleton3_id)) do
      nil ->
        :ok

      skeleton ->
        if Container.contents(skeleton) != [] do
          :ok
        else
          case SingletonItems.claim(@feituo_id, %{kind: :room, id: room_id}) do
            :ok ->
              feituo = %ItemInstance{
                id: ItemInstance.generate_id(),
                item_id: @feituo_id,
                created_at: DateTime.utc_now()
              }

              Room.put_into_room_item(room_id, skeleton.id, [feituo], fn contents ->
                if contents == [], do: {:ok, :empty}, else: :full
              end)

            {:error, :taken} ->
              :ok
          end
        end
    end
  end
end
