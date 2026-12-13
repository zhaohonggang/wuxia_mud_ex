defmodule Kantele.Character.FindwpCommand do
  @moduledoc """
  寻找自制物品：`findwp <物品ID>`（LPC `cmds/usr/findwp.c`）。

  LPC 语义：

  - 无参数：列出 `can_summon` 中**已经 load 出来**的物品（`get_object()`），
    跳过加载不到的登记；空登记回「你要寻找什么物品？」。
  - 带参数：`can_summon/<id>` 必须是字符串，否则拒绝；鬼魂拒绝；
    然后按 `environment(ob)` 分三支：自己身上 / 虚空 / 在别人那里。

  EX 用 `Kantele.World.Items.get/1` 对应 `get_object/1`（只认已加载的物品定义），
  用 `SingletonItems.owner/1` 与背包实例对应 `environment(ob)`。测试可通过
  `conn.private.findwp_items` / `conn.private.findwp_owners` 注入，避免依赖世界缓存。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.World.Items
  alias Kantele.World.SingletonItems

  @hiw "\e[1;33m"
  @mag "\e[35m"
  @nor "\e[0m"

  def run(conn, params) do
    arg =
      params
      |> Map.get("item", "")
      |> to_string()
      |> String.trim()

    if arg == "" do
      list_summonable(conn, conn.character)
    else
      find_item(conn, conn.character, arg)
    end
  end

  defp list_summonable(conn, character) do
    can_summon = character.attributes["can_summon"] || %{}

    if map_size(can_summon) == 0 do
      reject(conn, "你要寻找什么物品？\n")
    else
      lines =
        Enum.reduce(can_summon, ["你现在可以寻找的物品有：\n"], fn {id, path}, acc ->
          case load_item(conn, path) do
            item when is_map(item) ->
              acc ++ [list_line(id, Map.get(item, :name) || "未知物品")]

            _ ->
              acc
          end
        end)

      conn
      |> render(CommandView, "text", %{text: Enum.join(lines)})
      |> prompt(CommandView, "prompt", %{})
    end
  end

  # LPC sprintf(HIW "物品ID：" MAG "%-15s" NOR HIW "    物品名字：%-20s\n" NOR)
  # 的字段宽度按字节数计（C sprintf 语义），故用 byte_size 补空格。
  defp list_line(id, name) do
    id = pad(to_string(id), 15)
    name = pad(to_string(name), 20)
    "#{@hiw}物品ID：#{@mag}#{id}#{@nor}#{@hiw}    物品名字：#{name}\n#{@nor}"
  end

  defp find_item(conn, character, id) do
    can_summon = character.attributes["can_summon"] || %{}

    cond do
      not is_binary(Map.get(can_summon, id)) ->
        reject(conn, "你不知道如何寻找这个物品。\n")

      character.attributes["ghost"] == true ->
        reject(conn, "等你还了阳再召唤吧。\n")

      true ->
        # LPC `find_object(str)` 的 str 是 can_summon/<id> 的值（物品路径），
        # environment(ob) / SingletonItems.owner 也都按这个路径查。
        path = Map.get(can_summon, id)
        report_owner(conn, character, path, load_item(conn, path))
    end
  end

  defp report_owner(conn, character, id, item) do
    case owner_of(conn, character, id) do
      owner when is_map(owner) and map_size(owner) > 0 ->
        if same_character?(owner, character) do
          reject(conn, "眼瞎啊，不就在你自己身上吗！\n")
        else
          reject(conn, "你的#{item_name(item)}在#{owner_name(owner)}那里，你去找他吧。\n")
        end

      _ ->
        # LPC environment(ob) 为空：对象仍存在但不在任何背包/房间/角色里。
        reject(conn, "这个人好像消失了！\n")
    end
  end

  defp item_name(item) when is_map(item) do
    Map.get(item, :name) || Map.get(item, "name") || "这个物品"
  end

  defp item_name(_), do: "这个物品"

  defp same_character?(owner, character) do
    owner_id = Map.get(owner, :id) || Map.get(owner, "id")
    owner_pid = Map.get(owner, :pid) || Map.get(owner, "pid")
    owner_id == character.id or (not is_nil(owner_pid) and owner_pid == character.pid)
  end

  defp owner_name(owner), do: Map.get(owner, :name) || Map.get(owner, "name") || "某处"

  defp owner_of(conn, character, item_id) do
    case Map.fetch(conn.private || %{}, :findwp_owners) do
      {:ok, owners} ->
        Map.get(owners, item_id)

      :error ->
        if in_inventory?(character.inventory, item_id) do
          %{id: character.id, name: character.name, pid: character.pid}
        else
          safe_singleton_owner(item_id)
        end
    end
  end

  defp in_inventory?(inventory, item_id) when is_list(inventory) do
    Enum.any?(inventory, fn instance ->
      Map.get(instance, :item_id) == item_id
    end)
  end

  defp in_inventory?(_, _), do: false

  defp safe_singleton_owner(item_id) do
    SingletonItems.owner(item_id)
  rescue
    _ -> nil
  end

  defp load_item(conn, path) when is_binary(path) do
    case Map.fetch(conn.private || %{}, :findwp_items) do
      {:ok, items} ->
        Map.get(items, path)

      :error ->
        case Items.get(path) do
          {:ok, item} -> item
          _ -> nil
        end
    end
  rescue
    _ -> nil
  end

  defp load_item(_conn, _path), do: nil

  defp pad(text, width) do
    text <> String.duplicate(" ", max(0, width - byte_size(text)))
  end

  defp reject(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end
end
