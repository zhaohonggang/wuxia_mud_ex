defmodule Kantele.Character.ApplyCommand do
  @moduledoc """
  使用特殊物品：`apply <物品>`（LPC `cmds/std/apply.c`）。

  逐条对应 LPC 门控顺序：

  1. 无参数 → `你要使用什么东西？`
  2. `present(arg, me)` → `present(arg, environment(me))` 都落空 →
     `你身上没有这样东西，附近也没有。`
  3. `query_amount()` 有定义且 `< 1` → `<name>已经用完了。`
  4. `me->is_busy()` → `你上一个动作还没有完成。`（LPC 此处是 `write` + `return 1`，
     不是 `notify_fail`，因此保留 prompt）
  5. 物品 `query_temp("guarded")` 中仍有在场、存活且不是自己的守护者 →
     `<guardian>正守在<name>一旁，防止任何人拿走。`
  6. `query("can_be_applied")` 为真 → `ob->do_apply(me)`；否则
     `怎么用<name>？`

  注意：烟雾弹 / 麝香粉在 LPC 里不是走全局 `apply.c`，而是物品自己的
  `add_action("do_apply", "apply")`，由 `ItemActionDispatcher` 在全局命令前拦截。
  本命令只负责全局 `can_be_applied` 路径；两条路径的 handler 都在
  `Kantele.World.ItemActions.Apply`。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.Character.Combat
  alias Kantele.Character.ItemUse

  def run(conn, params) do
    arg =
      params
      |> Map.get("rest", "")
      |> to_string()
      |> String.trim()

    cond do
      arg == "" ->
        reject(conn, "你要使用什么东西？\n")

      true ->
        case ItemUse.find_present(conn, arg) do
          nil ->
            reject(conn, "你身上没有这样东西，附近也没有。\n")

          {:character, npc} ->
            # LPC present() 也能命中人物；apply.c 没有 living/character 门，
            # 该对象没有 can_be_applied，最终落到问句兜底。
            reject(conn, "怎么用#{name_of(npc)}？\n")

          {:item, item, instance} ->
            apply_item(conn, item, instance, arg)
        end
    end
  end

  defp apply_item(conn, item, instance, arg) do
    name = name_of(item)

    cond do
      depleted?(item, instance) ->
        reject(conn, "#{name}已经用完了。\n")

      busy?(conn) ->
        conn
        |> render(CommandView, "text", %{text: "你上一个动作还没有完成。\n"})
        |> prompt(CommandView, "prompt", %{})

      guard = guarding_character(conn, item, instance) ->
        reject(conn, "#{name_of(guard)}正守在#{name}一旁，防止任何人拿走。\n")

      can_be_applied?(item) ->
        ItemUse.dispatch(
          conn,
          item,
          instance,
          "do_apply",
          "apply",
          arg,
          "怎么用#{name}？\n"
        )

      true ->
        reject(conn, "怎么用#{name}？\n")
    end
  end

  defp reject(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp name_of(map) when is_map(map), do: Map.get(map, :name) || Map.get(map, "name")

  # LPC `undefinedp(count = ob->query_amount())` 为真的物品不做数量门；
  # EX 中没写 amount 的普通实例即对应这一支。
  defp depleted?(item, instance) do
    case amount_of(item, instance) do
      amount when is_integer(amount) -> amount < 1
      _ -> false
    end
  end

  defp amount_of(item, instance) do
    meta = Map.get(instance, :meta) || %{}
    item_meta = Map.get(item, :meta) || %{}

    Map.get(meta, :amount) || Map.get(meta, "amount") ||
      Map.get(item_meta, :amount) || Map.get(item_meta, "amount")
  end

  defp busy?(conn) do
    character = Map.get(conn, :character)

    case character && (character.meta || %{}) do
      %{combat: %Combat{} = combat} -> Combat.busy?(combat)
      _ -> false
    end
  end

  defp can_be_applied?(item) do
    meta = Map.get(item, :meta) || %{}
    Map.get(meta, :can_be_applied) == true or Map.get(meta, "can_be_applied") == true
  end

  # LPC `query_temp("guarded")` 存的是对象引用。EX 的 guard 命令只在角色上写
  # `meta.temp["guarded"]`，物品侧没有写入端；这里按同一键名读取，并逐条校验
  # 「在场 / 存活 / 不是自己」，使 apply.c 的守卫门在数据具备时真实生效。
  defp guarding_character(conn, item, instance) do
    guards =
      [
        Map.get(Map.get(instance, :meta) || %{}, :guarded),
        Map.get(Map.get(instance, :meta) || %{}, "guarded"),
        Map.get(Map.get(item, :meta) || %{}, :guarded),
        Map.get(Map.get(item, :meta) || %{}, "guarded")
      ]
      |> Enum.find(&is_list/1) || []

    me_pid = conn.character.pid

    Enum.find_value(guards, fn guard ->
      candidate =
        Enum.find(room_characters(conn), fn character ->
          matches_guard?(character, guard)
        end)

      if candidate && candidate.pid != me_pid && living?(candidate), do: candidate, else: nil
    end)
  end

  defp matches_guard?(character, guard) when is_map(guard) do
    character.id == Map.get(guard, :id) or character.pid == Map.get(guard, :pid)
  end

  defp matches_guard?(character, guard) do
    key = to_string(guard)
    character.id == key or name_of(character) == key
  end

  defp room_characters(conn) do
    private = conn.private || %{}
    room = Map.get(private, :item_use_room) || Map.get(private, :room)

    case room do
      %{private: %{characters: characters}} when is_list(characters) -> characters
      %{characters: characters} when is_list(characters) -> characters
      _ -> []
    end
  end

  defp living?(character) do
    vitals = get_in(character, [Access.key(:meta), Access.key(:vitals)]) || %{}
    qi = Map.get(vitals, :qi)
    is_nil(qi) or (is_integer(qi) and qi > 0)
  end
end
