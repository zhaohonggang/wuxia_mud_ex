defmodule Kantele.Character.DriveCommand do
  @moduledoc """
  驾车命令：`drive <车辆> <方向>`

  对应 LPC `cmds/std/drive.c`。守卫顺序按 LPC：参数 → 房间内车辆 →
  `can_drive_by` → 方向 → 战斗 → 忙 → 驾车失败率。真正的移动交给
  `Kantele.Character.MoveCommand`（等价 LPC `GO_CMD->main`），所以
  `valid_leave` / 门 / 守卫 / 陷阱等全部沿用现有移动链；大车在移动成功后
  由 `Kantele.Character.MoveEvent` 跟随玩家过门，避免绕过任何移动门槛。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.Character.Combat
  alias Kantele.Character.MoveCommand
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.World.Item
  alias Kantele.World.Room

  @direction_map %{
    "n" => "north",
    "s" => "south",
    "e" => "east",
    "w" => "west",
    "nu" => "northup",
    "su" => "southup",
    "eu" => "eastup",
    "wu" => "westup",
    "nd" => "northdown",
    "sd" => "southdown",
    "ed" => "eastdown",
    "wd" => "westdown",
    "ne" => "northeast",
    "nw" => "northwest",
    "se" => "southeast",
    "sw" => "southwest"
  }

  def run(conn, %{"vehicle" => vehicle, "direction" => direction})
      when is_binary(vehicle) and is_binary(direction) do
    cond do
      vehicle == "" -> fail(conn, "你要赶什么？\n")
      direction == "" -> fail(conn, "你要往哪个方向赶？\n")
      true -> do_drive(conn, vehicle, direction)
    end
  end

  def run(conn, %{"vehicle" => vehicle}) when is_binary(vehicle) do
    if vehicle == "",
      do: fail(conn, "你要赶什么？\n"),
      else: fail(conn, "你要往哪个方向赶？\n")
  end

  def run(conn, _params), do: fail(conn, "你要赶什么？\n")

  defp do_drive(conn, vehicle_name, direction_input) do
    character = conn.character

    case find_vehicle(character, vehicle_name) do
      {:error, reason} ->
        fail(conn, reason)

      {:ok, item, instance} ->
        case can_drive(character, instance) do
          {:error, reason} ->
            fail(conn, reason)

          :ok ->
            case normalize_direction(direction_input) do
              nil ->
                fail(conn, "你不能往这个方向赶车。\n")

              direction ->
                cond do
                  Combat.fighting?(character.meta.combat || %Combat{}) ->
                    fail(conn, "你现在正在和人家动手，没空赶车。\n")

                  Combat.busy?(character.meta.combat || %Combat{}) ->
                    fail(conn, "你上一个动作还没有完成，先等等吧。\n")

                  true ->
                    attempt_drive(conn, character, item, instance, direction)
                end
            end
        end
    end
  end

  # LPC `present(arg, environment(me))`：只看房间实例，不翻背包。
  defp find_vehicle(character, name) do
    match =
      character.room_id
      |> Room.item_instances_by_id()
      |> Enum.find(fn instance -> Item.matches?(Item.instance_item(instance), name) end)

    case match do
      nil -> {:error, "这里没有这样东西让你赶啊！"}
      instance -> {:ok, Item.instance_item(instance), instance}
    end
  end

  # LPC `feature/transport.c::can_drive_by`：无主 / 车主是我 / 车主不在同房间都放行；
  # 车主本人就在同房间时给出带车主姓名的拒绝语。
  defp can_drive(character, instance) do
    owner_id = Map.get(instance.meta, "owner_id")

    cond do
      is_nil(owner_id) or owner_id == character.id ->
        :ok

      true ->
        case Enum.find(Room.npc_characters_by_id(character.room_id), &(&1.id == owner_id)) do
          nil -> :ok
          owner -> {:error, "这是#{owner.name}的车，你乱动什么？\n"}
        end
    end
  end

  defp attempt_drive(conn, character, item, instance, direction) do
    skill = Stats.skill(character.meta.stats || %Stats{}, "driving")
    rng = drive_rng()

    if lpc_random_lt?(rng, skill + 100, 50) do
      conn
      |> announce_fail(character, item)
      |> start_busy(character, 1)
    else
      pending = %{
        "instance_id" => instance.id,
        "vehicle" => item.name,
        "direction" => direction,
        "busy_on_success" => lpc_random_lt?(rng, skill + 100, 30)
      }

      temp = (character.meta.temp || %{}) |> Map.put("drive/pending", pending)
      character = %{character | meta: %{character.meta | temp: temp}}

      conn
      |> put_character(character)
      |> MoveCommand.go(%{"direction" => direction})
      |> save()
    end
  end

  defp announce_fail(conn, character, item) do
    Room.tell_room(
      %{id: character.room_id},
      "#{character.name}手忙脚乱的折腾了半天，可是#{item.name}一动不动。\n"
    )

    conn
  end

  defp start_busy(conn, character, rounds) do
    combat = character.meta.combat || %Combat{}
    combat = Combat.start_busy(combat, rounds)
    character = %{character | meta: Map.put(character.meta, :combat, combat)}

    conn
    |> put_character(character)
    |> prompt(CommandView, "prompt", %{})
    |> save()
  end

  defp normalize_direction(input) do
    cond do
      @direction_map[input] -> @direction_map[input]
      input in Map.values(@direction_map) -> input
      true -> nil
    end
  end

  # LPC `random(N)` 返回 0..N-1；Elixir `:rand.uniform/1` 返回 1..N，故 `<=`。
  defp lpc_random_lt?(rng, span, threshold) when is_integer(span) and span > 0 do
    rng.(span) <= threshold
  end

  defp lpc_random_lt?(_rng, _span, _threshold), do: false

  defp drive_rng do
    Application.get_env(:ex_venture, :drive_rng, &:rand.uniform/1)
  end

  defp fail(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp save(conn) do
    Records.save(conn.private.update_character || conn.character)
    conn
  end
end
