defmodule Kantele.World.RoomActions.Changan.Vetoes do
  @moduledoc """
  #66 长安区 `valid_leave` 拦阻（经 `Kantele.World.Room.check_exit_vetoes/4` 调用）。

  对应 `d/changan/*.c` 的 `valid_leave`：

  - `kezhan` `up`：未付房钱（`rent_paid`）不得上楼（店小二拦阻）。
  - `qunyulou` `south`：打手在场时，女性不得进入，携带兵刃者不得进入
    （LPC `all_inventory(me)` 逐件查 `weapon_prop`，包括未装备的兵刃）。
  - `qunyuys8` `enter`：打手在场时拦下进入暗格，广播打手喊话并触发打手 kill_ob。
  - `duchang` `south`：离开赌场时清理 LPC `gamble_bet` 临时押注树并播报弃注文案
    （EX 骰局状态在房间 state `casino`，本条只在真的存在 `gamble_bet` 临时键时生效）。
  """

  @kezhan_deny "店小二满脸堆笑地挡住了你：对不起，上面是客人的卧房，不是本店的客人，不能上去。"
  @qunyulou_female "打手一把抓住了你，说道:“这里不是女人该来的地方，你别进去。”\n"
  @qunyulou_weapon "打手一把抓住了你，说道：“咱们这里是有规矩的地方，不准带武器进入。”\n"
  @qunyuys8_vision "打手对{npc}喊道：那里是群玉楼的私人地方，外人不要进去！\n"
  @qunyuys8_deny "糟糕！被发现了！\n"
  @duchang_abandon "$N扔下押骰的钱，不要了。\n"

  def check(%{id: "changan:kezhan"}, _context, mover, "up") do
    if temp(mover)["rent_paid"] do
      :allow
    else
      {:deny, @kezhan_deny}
    end
  end

  def check(%{id: "changan:qunyulou"}, context, mover, "south") do
    if npc_present?(context, ["da shou", "打手"]) do
      cond do
        gender_of(mover) == "女性" ->
          {:deny, @qunyulou_female}

        weapon_in_inventory?(mover) ->
          {:deny, @qunyulou_weapon}

        true ->
          :allow
      end
    else
      :allow
    end
  end

  def check(%{id: "changan:qunyuys8"}, context, _mover, "enter") do
    if npc_present?(context, ["da shou", "打手"]) do
      {:deny, @qunyuys8_deny, effects: [{:vision, @qunyuys8_vision}, {:npc_kill, "da shou"}]}
    else
      :allow
    end
  end

  def check(%{id: "changan:duchang"}, _context, mover, "south") do
    if bet_temp?(mover) do
      {:allow, effects: [{:vision, @duchang_abandon}, {:delete_prefix, "gamble_bet"}]}
    else
      :allow
    end
  end

  def check(_room, _context, _mover, _dir), do: :allow

  # ---- 内部辅助 ----

  defp temp(mover) do
    case Map.get(mover, :meta) do
      %{temp: temp} when is_map(temp) -> temp
      _ -> %{}
    end
  end

  defp bet_temp?(mover) do
    Enum.any?(temp(mover), fn {key, value} ->
      String.starts_with?(key, "gamble_bet") and truthy?(value) and value != 0
    end)
  end

  defp gender_of(mover) do
    meta = Map.get(mover, :meta) || %{}
    env = Map.get(meta, :env) || %{}
    Map.get(env, :gender) || Map.get(env, "gender") || Map.get(meta, :gender) || "男性"
  end

  defp npc_present?(context, keywords) do
    Enum.any?(Map.get(context, :characters) || [], fn char ->
      name = to_string(Map.get(char, :name) || "")
      aliases = aliases_of(char)
      Enum.any?(keywords, &(String.downcase(&1) == String.downcase(name) or &1 in aliases))
    end)
  end

  defp aliases_of(character) do
    meta = Map.get(character, :meta) || %{}

    raw =
      Map.get(meta, :aliases) || Map.get(meta, "aliases") || Map.get(character, :aliases) || []

    List.wrap(raw) |> Enum.map(&to_string/1)
  end

  defp weapon_in_inventory?(mover) do
    meta = Map.get(mover, :meta) || %{}

    equipped? =
      case Map.get(meta, :combat) do
        %{equipped: %{weapon: weapon}} when not is_nil(weapon) -> true
        _ -> false
      end

    equipped? or
      Enum.any?(Map.get(mover, :inventory) || [], fn instance ->
        inst_meta = Map.get(instance, :meta) || %{}
        item = Map.get(instance, :item)

        truthy?(Map.get(inst_meta, :weapon_prop) || Map.get(inst_meta, "weapon_prop")) or
          truthy?(
            Map.get(Map.get(item, :meta) || %{}, :weapon_prop) ||
              Map.get(Map.get(item, :meta) || %{}, "weapon_prop")
          ) or
          definition_weapon?(Map.get(instance, :item_id))
      end)
  end

  defp definition_weapon?(item_id) when is_binary(item_id) do
    case Kantele.World.Items.get(item_id) do
      {:ok, %{meta: meta}} when is_map(meta) ->
        truthy?(Map.get(meta, :weapon_prop) || Map.get(meta, "weapon_prop"))

      _ ->
        false
    end
  end

  defp definition_weapon?(_), do: false

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(map) when is_map(map) and map_size(map) == 0, do: false
  defp truthy?(_), do: true
end
