defmodule Kantele.NPC.Dabei do
  @moduledoc """
  大悲老人 `check_body()`（`d/guiyun/npc/dabei.c:58-86`，`chat_msg_combat` 闭包）：

  - `eff_qi > max_qi * 2 / 3` 或身上没有 `18 niou`（十八泥偶）→ 不触发；
  - 否则红眼暴怒，广播「\\n$N红着双眼，暴怒道：天杀的，老子今天豁出去了！\\n」，
    临时 `apply/attack=150`, `apply/defense=150`, `apply/armor=250`,
    `apply/unarmed_damage=250`；
    `qi/max_qi/eff_qi=4000`、`neili/max_neili=5000`、`jiali=200`；
    战斗台词切为 `perform strike.bei` / `exert recover`。
  """

  alias Kantele.Character.Combat
  alias Kantele.Character.Vitals
  alias Kantele.World.Item, as: ItemDef
  alias Kantele.World.Room

  import Kalevala.Character.Conn, only: [put_character: 2]

  @book "18 niou"
  @vision "\n{npc}红着双眼，暴怒道：天杀的，老子今天豁出去了！\n\n"

  def check_body(conn, character) do
    vitals = character.meta.vitals

    cond do
      is_nil(vitals) -> conn
      eff_qi(vitals) > div(vitals.max_qi || 0, 3) * 2 -> conn
      not carries_18niou?(character) -> conn
      true -> enrage(conn, character, vitals)
    end
  end

  defp eff_qi(%{eff_qi: n}) when is_integer(n), do: n
  defp eff_qi(%{qi: n}) when is_integer(n), do: n
  defp eff_qi(_), do: 0

  defp carries_18niou?(%{inventory: inventory}) when is_list(inventory) do
    Enum.any?(inventory, fn inst ->
      item = ItemDef.instance_item(inst)
      item_id = Map.get(item, :id)
      item_id == "clone_lib:18niou" or @book in (Map.get(item, :aliases) || [])
    end)
  end

  defp carries_18niou?(_), do: false

  defp enrage(conn, character, vitals) do
    Room.tell_room(
      %Room{id: character.room_id},
      String.replace(@vision, "{npc}", character.name)
    )

    combat =
      Combat.apply_temp(character.meta.combat || %Combat{}, %{
        attack: 150,
        defense: 150,
        armor: 250,
        unarmed_damage: 250
      })
      |> Map.put(:jiali, 200)

    # ex Vitals 无 LPC eff_qi 字段，qi 兼作当前有效气血。
    new_vitals = %Vitals{
      vitals
      | qi: 4000,
        max_qi: 4000,
        neili: 5000,
        max_neili: 5000
    }

    meta = %{
      character.meta
      | combat: combat,
        vitals: new_vitals,
        chat_msg_combat: ["perform strike.bei", "exert recover"]
    }

    put_character(conn, %{character | meta: meta})
  end
end
