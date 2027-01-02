defmodule Kantele.World.RoomActions.Shenfeng.Feicui1.ClothWet do
  @moduledoc """
  `inherit/armor/cloth.c::washed(int n)` 的 ex 等价（供 `feicui1.c::do_jump("pool")` 使用）。

  LPC 原文：

      int washed(int n)
      {
          switch (query("material")) {
          case "cloth":  n += n * 3 / 10; break;
          case "leather": break;
          case "silk":   n -= n * 3 / 10; break;
          case "bamboo": n -= n * 5 / 10; break;
          case "steel":  n -= n * 7 / 10; break;
          }
          set_temp("no_wear", "现在" + name() + "还是湿乎乎的，你没法穿。\\n");
          delete_temp("daub");
          remove_call_out("dry_cloth");
          if (n) call_out("dry_cloth", n);
          return n;
      }

  ## 与 LPC 的差异

  ex 的装备槽 `combat.equipped[:cloth]` 只是快照、没有独立衣物进程与 temp，
  故把 `no_wear` 与 `dry_cloth` 定时记在玩家 `meta.temp` 下
  （`"armor/cloth/no_wear"`），并同步清 `"daub"`；`dry_cloth` 用
  `:timer.apply_after/4` 在延时后向玩家 pid 发 `{:dry_cloth, key}` 消息清除。
  """

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Records

  @temp_key "armor/cloth/no_wear"

  @doc """
  按 LPC `cloth->washed(120 + random(120))` 结算沾湿。

  返回 `{conn, message_or_nil}`：无穿衣（或衣物无材质名）时 `{conn, nil}`。
  `roll` 可在单测注入以固定 `120 + random(120)` 的值。
  """
  def wash(conn, roll \\ nil) do
    character = current(conn)
    cloth = equipped_cloth(character)

    case cloth do
      nil ->
        {conn, nil}

      _ ->
        name = cloth_name(cloth, character)
        material = cloth_material(cloth)
        n = adjusted_seconds(raw_seconds(roll), material)

        conn = apply_wet(conn, name, n)

        {conn, "你身上的" <> name <> "全湿透了。\n"}
    end
  end

  @doc "`:timer.apply_after` 回调：向玩家进程发送干燥通知（LPC `dry_cloth`）。"
  def fire_dry(pid) when is_pid(pid) do
    send(pid, {:dry_cloth, @temp_key})
    :ok
  end

  def fire_dry(_), do: :ok

  defp raw_seconds(roll) when is_integer(roll), do: 120 + rem(max(roll, 0), 120)
  defp raw_seconds(_), do: 120 + :rand.uniform(120) - 1

  defp adjusted_seconds(n, "cloth"), do: n + div(n * 3, 10)
  defp adjusted_seconds(n, "silk"), do: n - div(n * 3, 10)
  defp adjusted_seconds(n, "bamboo"), do: n - div(n * 5, 10)
  defp adjusted_seconds(n, "steel"), do: n - div(n * 7, 10)
  defp adjusted_seconds(n, _), do: n

  defp apply_wet(conn, name, n) do
    if n > 0 do
      character = current(conn)
      meta = character.meta || %{}
      temp = Map.get(meta, :temp) || %{}

      temp =
        temp
        |> Map.put(@temp_key, "现在" <> name <> "还是湿乎乎的，你没法穿。\n")
        |> Map.delete("daub")

      character = %{character | meta: %{meta | temp: temp}}
      Records.save(character)
      schedule_dry(character.pid, n)

      put_character(conn, character)
    else
      conn
    end
  end

  defp schedule_dry(pid, seconds) when is_pid(pid) and is_integer(seconds) and seconds > 0 do
    :timer.apply_after(seconds * 1000, __MODULE__, :fire_dry, [pid])
  end

  defp schedule_dry(_pid, _seconds), do: :ok

  defp equipped_cloth(character) do
    meta = character.meta || %{}
    combat = Map.get(meta, :combat) || %{}
    equipped = Map.get(combat, :equipped) || %{}
    cloth = Map.get(equipped, :cloth)

    cond do
      is_map(cloth) and map_size(cloth) > 0 -> cloth
      true -> Map.get(Map.get(meta, :temp) || %{}, "armor/cloth")
    end
  end

  defp cloth_name(cloth, character) do
    case Map.get(cloth, :name) || Map.get(cloth, "name") do
      name when is_binary(name) and name != "" ->
        name

      _ ->
        case Map.get(cloth, :item_id) || Map.get(cloth, "item_id") do
          item_id when is_binary(item_id) ->
            case Kantele.World.Items.get(item_id) do
              {:ok, item} -> Map.get(item, :name) || "衣服"
              _ -> "衣服"
            end

          _ ->
            case Map.get(Map.get(character.meta || %{}, :temp) || %{}, "armor/cloth/name") do
              name when is_binary(name) -> name
              _ -> "衣服"
            end
        end
    end
  end

  defp cloth_material(cloth) do
    case Map.get(cloth, :material) || Map.get(cloth, "material") do
      material when is_binary(material) ->
        material

      _ ->
        case Map.get(cloth, :item_id) || Map.get(cloth, "item_id") do
          item_id when is_binary(item_id) ->
            case Kantele.World.Items.get(item_id) do
              {:ok, item} ->
                Map.get(item.meta || %{}, :material) || Map.get(item.meta || %{}, "material")

              _ ->
                nil
            end

          _ ->
            nil
        end
    end
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
