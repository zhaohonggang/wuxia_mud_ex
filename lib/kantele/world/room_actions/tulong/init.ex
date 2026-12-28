defmodule Kantele.World.RoomActions.Tulong.Init do
  @moduledoc """
  屠龙区房间 `init()` 分支（经 `Kantele.World.RoomItemInit.on_enter/2` 分发，`#63`）：

  - `huichang` / `huichang_back`：常金鹏 `put()` 五秒后把屠龙宝刀掷入铜鼎
    （`d/tulong/tulong/npc/chang.c::put`），房间 state `dao_in_ding` 播种一次，
    并把 `tulong:tulongdao` 实例放进 `ding` 容器；同时广播掷刀文案。
    供 `haigang` 邀请与 `Bi` 会场四关溯源。
  - `haigang`：屠龙刀已在鼎中、白龟寿尚未领人、玩家 `combat_exp > 1000000`
    且 `weiwang > 100000` 时，播报天鹰教邀请并置 `to_wang` temp
    （`d/tulong/tulong/haigang.c::init`）。
  - `road1`：`init()` 播报夜深提示并置 `want_leave = 1`，3 拍后 `mes()` 提示
    `leave` 离开万安寺（`d/tulong/yitian/road1.c`）。
  - `was_damen`：`init()` 若玩家携倚天剑，1 拍后韦一笑现身夺剑
    （`d/tulong/yitian/was_damen.c::yixiao_rob`，按 `parry < 400` 分流）。
  """

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kalevala.World.Item.Instance, as: ItemInstance
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.World.Container
  alias Kantele.World.Item
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Tulong.Schedule

  @dao_in_ding "dao_in_ding"
  @bai_go "bai_go"
  @to_wang "to_wang"
  @want_leave "want_leave"

  @dao_vision "\n常金鹏哈哈一笑，手一挥，将那屠龙宝刀掷进了烈焰冲天的大铁鼎中。\n\n"
  @haigang_ships "\n只见岸边上泊满了海船，所有的海船全部标记着天鹰教的标志。\n"
  @haigang_invite "\n白龟寿对你说道：此次我天鹰教得到了屠龙宝刀，这位武林同道可愿意参加扬刀立威大会，选出此刀该为何人所有？\n"
  @haigang_accept "\n你愿意参加(accept)王盘山岛扬刀立威大会吗？\n"
  @road1_init "夜已经深了，翻过南边的小高岗可以由小路返回京城。\n"
  @road1_mes "你是否愿意离开(leave)万安寺？\n"
  @yixiao_appear "\n只听一声诡异的长笑，一条青影向$N直扑而来，你定睛一看，原来是明教四大护教法王之一的「青翼蝠王」韦一笑。\n\n"
  @yixiao_robbed "$N只见对方来势汹涌，连忙抽身抵挡，顿时只觉手中一轻，倚天剑已被韦一笑夺了过去！\n\n"
  @yixiao_repelled "$N见对方来势汹涌，当即纵身跃起，半空中拔出倚天剑，划出一道美丽的寒芒直贯韦一笑，只听韦一笑一声惨嚎，鲜血飞溅。\n\n"
  @yixiao_shout "\n【倚天屠龙】韦一笑：嘿嘿，多谢你将倚天剑取回，咱们后会有期。\n"
  @yixiao_leave "韦一笑长啸一声，施展绝世轻功，飞身飘然而起，扬起一路尘埃，已不见了踪影......\n"

  def on_enter(conn, "tulong:huichang"), do: ensure_blade_in_ding(conn, "tulong:huichang")

  def on_enter(conn, "tulong:huichang_back"),
    do: ensure_blade_in_ding(conn, "tulong:huichang_back")

  def on_enter(conn, "tulong:haigang"), do: haigang_invite(conn)
  def on_enter(conn, "tulong:road1"), do: road1_init(conn)
  def on_enter(conn, "tulong:was_damen"), do: was_damen_init(conn)
  def on_enter(conn, _room_id), do: conn

  # ---- chang.c::put() ----
  defp ensure_blade_in_ding(conn, room_id) do
    if Room.get_state_by_id(room_id, @dao_in_ding) do
      conn
    else
      Room.put_state_by_id(room_id, @dao_in_ding, 1)

      case Enum.find(Room.item_instances_by_id(room_id), &(&1.item_id == "tulong:ding")) do
        nil ->
          conn

        ding ->
          contents = Container.contents(ding)

          if Enum.any?(contents, &(Map.get(&1, :item_id) == "tulong:tulongdao")) do
            conn
          else
            blade = %ItemInstance{
              id: ItemInstance.generate_id(),
              item_id: "tulong:tulongdao",
              created_at: DateTime.utc_now()
            }

            Room.update_item(room_id, ding.id, fn inst ->
              Container.place_contents(inst, contents ++ [blade])
            end)

            Helpers.broadcast_vision(conn, room_id, @dao_vision)
          end
      end
    end
  end

  # ---- haigang.c::init() ----
  defp haigang_invite(conn) do
    char = Helpers.current(conn)
    stats = char.meta.stats || Stats.new()

    cond do
      is_nil(Room.get_state_by_id("tulong:huichang", @dao_in_ding)) and
          is_nil(Room.get_state_by_id("tulong:huichang_back", @dao_in_ding)) ->
        conn

      Room.get_state_by_id("tulong:daobian", @bai_go) ->
        conn

      truthy?(PlayerMeta.get_temp(char.meta, @to_wang)) ->
        conn

      (stats.combat_exp || 0) <= 1_000_000 or (stats.weiwang || 0) <= 100_000 ->
        conn

      true ->
        char = %{char | meta: PlayerMeta.put_temp(char.meta, @to_wang, 1)}
        Records.save(char)

        conn
        |> put_character(char)
        |> Helpers.render_to_player(@haigang_ships)
        |> Helpers.render_to_player(@haigang_invite)
        |> Helpers.render_to_player(@haigang_accept)
    end
  end

  # ---- road1.c::init() + mes() ----
  defp road1_init(conn) do
    char = Helpers.current(conn)
    char = %{char | meta: PlayerMeta.put_temp(char.meta, @want_leave, 1)}
    Records.save(char)

    Schedule.send_effects(
      char.pid,
      [{:text_if_in, "tulong:road1", @road1_mes}],
      3_000
    )

    conn
    |> put_character(char)
    |> Helpers.broadcast_vision("tulong:road1", @road1_init)
  end

  # ---- was_damen.c::init() + yixiao_rob() ----
  defp was_damen_init(conn) do
    char = Helpers.current(conn)

    cond do
      not has_yitian_sword?(char) ->
        conn

      true ->
        stats = char.meta.stats || Stats.new()
        parry = Stats.skill(stats, "parry")

        effects =
          [{:vision, @yixiao_appear}] ++
            if parry < 400 do
              [
                {:vision, @yixiao_robbed},
                {:delete_item, "yitian sword"},
                {:text, @yixiao_shout},
                {:text, @yixiao_leave}
              ]
            else
              [{:vision, @yixiao_repelled}, {:text, @yixiao_leave}]
            end

        Schedule.send_effects(char.pid, effects, 1_000)
        conn
    end
  end

  defp has_yitian_sword?(char) do
    Enum.any?(char.inventory || [], fn inst ->
      Item.matches?(Item.instance_item(inst), "yitian sword")
    end)
  end

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(""), do: false
  defp truthy?(_), do: true
end
