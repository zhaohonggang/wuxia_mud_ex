defmodule Kantele.World.RoomActions.Wudu.Common do
  @moduledoc """
  #65 五毒教房间动作共用的角色 / 物品 / 房间状态原语。

  复用 `Huashan.Common` 的角色状态与技能提升实现，补充五毒区需要的：

  - `family_name/1` / `master_name/1` / `character/1`：LPC `query("family/...")` / `query("character")`；
  - `carries?/2` / `consume_items/2`：`present(id, me)` + `destruct(...)`；
  - `env_flag?/2` / `flag?/2`：LPC `query("can_learn/...")` / `query("special_skill/...")`；
  - `potential/1` / `score/1` / `add_rewards/2`：炼毒/研读奖励结算。
  """

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.{PlayerMeta, Records}
  alias Kantele.World.Item, as: ItemDef
  alias Kantele.World.RoomActions.Helpers

  defdelegate current(conn), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate combat(character), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate busy?(character), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate fighting?(character), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate busy_or_fighting?(character), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate start_busy(conn, rounds), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate stats(character), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate vitals(character), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate skill(character, name), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate combat_exp(character), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate int(character), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate str(character), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate dex(character), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate temp(character), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate put_temp(conn, key, value), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate delete_temp(conn, key), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate truthy?(value), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate render(conn, text), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate vision(conn, room_id, text), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate get_room_state(room_id, key), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate put_room_state(room_id, key, value), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate delete_room_state(room_id, key), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate spawn_room_item(room_id, item_id), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate damage_vital(conn, vital, amount), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate wound_vital(conn, vital, amount), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate set_vital(conn, vital, value), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate put_stats(conn, stats), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate gain_skill(conn, skill, points), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate jing(character), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate qi(character), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate max_neili(character), to: Kantele.World.RoomActions.Huashan.Common
  defdelegate clever?(character), to: Kantele.World.RoomActions.Huashan.Common

  def family_name(character) do
    family = (character.meta && character.meta.family) || %{}
    Map.get(family, :name) || Map.get(family, "name") || Map.get(family, "family_name")
  end

  def master_name(character) do
    family = (character.meta && character.meta.family) || %{}
    Map.get(family, :master_name) || Map.get(family, "master_name")
  end

  # LPC `ob->query("character")`（光明磊落 / 狡黠多变）
  def character_alignment(character) do
    case character.meta && character.meta.env do
      %{"character" => v} -> v
      %{character: v} -> v
      _ -> nil
    end
  end

  def potential(character), do: Map.get(stats(character), :potential) || 0
  def score(character), do: Map.get(stats(character), :score) || 0

  def add_rewards(conn, %{combat_exp: exp, potential: pot, score: sco}) do
    stats =
      stats(current(conn))
      |> Map.update(:combat_exp, exp, &((&1 || 0) + exp))
      |> Map.update(:potential, pot, &((&1 || 0) + pot))
      |> Map.update(:score, sco, &((&1 || 0) + sco))

    put_stats(conn, stats)
  end

  def carries?(character, keyword) do
    Enum.any?(Map.get(character, :inventory) || [], fn inst ->
      ItemDef.matches?(ItemDef.instance_item(inst), keyword)
    end)
  end

  def carried_instance(character, keyword) do
    Enum.find(Map.get(character, :inventory) || [], fn inst ->
      ItemDef.matches?(ItemDef.instance_item(inst), keyword)
    end)
  end

  @doc "消费背包中匹配关键词的物品实例（LPC `destruct(present(keyword, me))`）。"
  def consume_items(conn, keywords) when is_list(keywords) do
    character = current(conn)

    {remaining, consumed} =
      Enum.reduce(keywords, {character.inventory || [], 0}, fn keyword, {inv, n} ->
        case Enum.find_index(inv, &ItemDef.matches?(ItemDef.instance_item(&1), keyword)) do
          nil -> {inv, n}
          idx -> {List.delete_at(inv, idx), n + 1}
        end
      end)

    if consumed == length(keywords) do
      character = %{character | inventory: remaining}
      put_character(conn, character)
    else
      {:missing, conn}
    end
  end

  @doc "LPC `me->query(\"can_learn/qianzhu-wandushou\")`：读 meta.env 树形标记。"
  def env_flag?(character, flag) do
    case character.meta && character.meta.env do
      nil -> false
      env when is_map(env) -> Kantele.Util.TreeMap.query(env, String.split(flag, "/")) == 1
      _ -> false
    end
  end

  def set_env_flag(conn, flag, value) do
    character = current(conn)
    env = (character.meta && character.meta.env) || %{}
    env = Kantele.Util.TreeMap.set(env, String.split(flag, "/"), value)
    put_character(conn, %{character | meta: %{character.meta | env: env}})
  end

  @doc "LPC `me->query(\"can_perform/qianzhu-wandushou/<perform>\")`。"
  def can_perform?(character, skill, perform) do
    env_flag?(character, "can_perform/#{skill}/#{perform}")
  end

  def grant_perform(conn, skill, perform) do
    set_env_flag(conn, "can_perform/#{skill}/#{perform}", 1)
  end

  @doc "LPC `ob->give_item` / `new(...)->move(me)` 的便捷封装。"
  def give_item(conn, item_id, opts \\ []) do
    Helpers.give_item(conn, item_id, opts)
  end

  @doc "落盘当前角色（延时回调或批量更新后使用）。"
  def save(conn) do
    Records.save(conn.private.update_character || conn.character)
    conn
  end
end
