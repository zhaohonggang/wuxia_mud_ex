defmodule Kantele.World.RoomActions.Shenfeng.DarkCave do
  @moduledoc """
  `d/shenfeng/shishi.c` 与 `d/shenfeng/yongdao1.c` 共用的「黑暗山洞点 fire / 跳下」原语。

  两房结构几乎一致：

  - `use fire`：须持 `fire`、`mark/light` 未置；按房播一段 vision，写房间 `"long"`
    覆盖与 `"mark/light"` = `me->query("id")`；`shishi` 还把 `item_desc["wall"]`
    换成「只见石壁上有一大裂缝……」（UCL 用 `room_temp_tiers` 按 `mark/light` 切换）。
  - `jump|tiao down`：须 `mark/light` 存在且 `arg == "down"`；先播犹豫一跳，
    若持火折者正是点灯人则清 `mark/light`、恢复黑暗房述并旧房广播「径自拿着火折
    跳了下去，洞内随即又是一片漆黑。」；随后按 `query_skill("dodge",1) < 150`
    分「坠下受伤昏厥」/「稳稳跳下」两支，均 `me->move()` 到目标房并在新房广播
    （排除行动者）；`yongdao1` 两支都 `destruct(present("fire", me))`，成功支
    另播「手一松，火折子不知掉到哪里去了。」。

  ## 与 LPC 的差异

  `present("fire", me)` 用 `Helpers.take_item/2` 从背包移除第一件匹配 `fire` 的物品
  实例（LPC `destruct(ob)`）；`mark/light`/`long` 落房间进程 `data.state`。
  """

  alias Kantele.Character.Stats
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers

  @dark_long "这个山洞里伸手不见五指，黑沉沉的甚么也瞧不见。\n"
  @light_key "mark/light"
  @long_key "long"
  @dodge_min 150
  @already_lit "你已经点着火折了。\n"
  @no_light "洞里一片漆黑，你根本探不清方向。\n"
  @what "你要往哪跳？\n"
  @jump_vision "\n$N豫了一下，鼓气勇气，跳了下去。\n\n"
  @dark_vision_tail "径自拿着火折跳了下去，洞内随即又是一片漆黑。\n"
  @fall_vision "\n突然听得「砰」的一声，只见一个人从上面的山峰上坠了下来，真是壮观。\n"
  @drop_fire_vision "\n突然间$N手一松，火折子不知掉到哪里去了。\n"

  @doc "`use fire` 入口；配置见各房模块。"
  def use_fire(conn, %{trailing: arg, room_id: room_id}, config) do
    arg = String.trim(arg || "")

    cond do
      arg == "" ->
        :not_handled

      !Helpers.carries?(current(conn), "fire") ->
        :not_handled

      lit?(room_id) ->
        Helpers.render_to_player(conn, @already_lit)

      arg == "fire" ->
        conn
        |> Helpers.broadcast_vision(room_id, Map.fetch!(config, :use_vision))
        |> write_lit(room_id, config)

      true ->
        :not_handled
    end
  end

  @doc "`jump|tiao down` 入口；配置见各房模块。"
  def tiao_down(conn, %{trailing: arg, room_id: room_id}, config) do
    light = Room.get_state_by_id(room_id, @light_key)

    cond do
      !truthy?(light) ->
        Helpers.render_to_player(conn, @no_light)

      String.trim(arg || "") != "down" ->
        Helpers.render_to_player(conn, @what)

      true ->
        character = current(conn)
        dest = Map.fetch!(config, :dest_room)
        destroy_fire? = Map.get(config, :destroy_fire, false)

        conn =
          conn
          |> Helpers.broadcast_vision(room_id, @jump_vision)
          |> maybe_darken(room_id, light, character.name)

        if Stats.skill(Map.get(character.meta, :stats) || %{}, "dodge") < @dodge_min do
          conn
          |> Helpers.move_to(dest)
          |> Break.wound_qi(300)
          |> Break.unconcious()
          |> Helpers.broadcast_vision(dest, @fall_vision, exclude_actor: true)
          |> maybe_destroy_fire(destroy_fire?, false)
        else
          conn
          |> Helpers.move_to(dest)
          |> Helpers.broadcast_vision(dest, "#{character.name}从上面跳了下来。\n",
            exclude_actor: true
          )
          |> maybe_destroy_fire(destroy_fire?, true)
        end
    end
  end

  defp write_lit(conn, room_id, config) do
    Room.put_state_by_id(room_id, @long_key, Map.fetch!(config, :lit_long))
    Room.put_state_by_id(room_id, @light_key, current(conn).id)
    conn
  end

  defp maybe_darken(conn, room_id, light, name) do
    if light == current(conn).id do
      Room.delete_state_by_id(room_id, @light_key)
      Room.put_state_by_id(room_id, @long_key, @dark_long)

      Helpers.broadcast_vision(
        conn,
        room_id,
        name <> @dark_vision_tail,
        exclude_actor: true
      )
    else
      conn
    end
  end

  defp maybe_destroy_fire(conn, true, success?) do
    {removed?, conn} = Helpers.take_item(conn, "fire")

    if removed? and success? do
      Helpers.broadcast_vision(conn, current(conn).room_id, @drop_fire_vision)
    else
      conn
    end
  end

  defp maybe_destroy_fire(conn, false, _success?), do: conn

  defp lit?(room_id), do: truthy?(Room.get_state_by_id(room_id, @light_key))

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(""), do: false
  defp truthy?(_), do: true

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
