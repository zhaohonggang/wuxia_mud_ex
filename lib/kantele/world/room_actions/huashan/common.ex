defmodule Kantele.World.RoomActions.Huashan.Common do
  @moduledoc """
  华山区（`#64`）房间动作共用的角色状态 / 房间状态 / 结算原语。

  为新移植的华山房间动作收敛下列重复逻辑：

  - `current/1`：`put_character` 后的未落盘角色优先；
  - `combat/1` / `busy?/1` / `fighting?/1` / `start_busy/2`：
    `PlayerMeta` 的 `:combat` 无默认值（nil），统一 `%Combat{}` 兜底；
  - `temp/1` / `put_temp/2` / `delete_temp/2` / `mark/2`：LPC `query_temp` /
    `set_temp` / `delete_temp` / `query("marks/...")` 对应 `meta.temp`；
  - `gain_skill/3`：按 `LearnGate.can_improve_skill?/2` + `SkillUpgrade.improve/2`
    逐点提升（项目统一约定，见 `TulongBookDu`）；
  - `damage_vital/3`：经 `Damage.receive_damage/3` 扣气/精并落盘。
  """

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.{Combat, LearnGate, PlayerMeta, Records, SkillUpgrade, Stats, Vitals}
  alias Kantele.Feature.Damage
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  def current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  def current(%{character: character}), do: character

  def combat(character), do: (character.meta && character.meta.combat) || %Combat{}

  def busy?(character), do: Combat.busy?(combat(character))
  def fighting?(character), do: Combat.fighting?(combat(character))
  def busy_or_fighting?(character), do: busy?(character) or fighting?(character)

  def start_busy(conn, rounds) when is_integer(rounds) do
    character = current(conn)
    c = Combat.start_busy(combat(character), rounds)
    put_character(conn, %{character | meta: %{character.meta | combat: c}})
  end

  def stats(character) do
    case character.meta && character.meta.stats do
      %Stats{} = stats -> stats
      _ -> Stats.new()
    end
  end

  def vitals(character) do
    case character.meta && character.meta.vitals do
      %Vitals{} = vitals -> vitals
      _ -> Vitals.new()
    end
  end

  def skill(character, name), do: Stats.skill(stats(character), name)
  def combat_exp(character), do: Map.get(stats(character), :combat_exp) || 0
  def int(character), do: Map.get(stats(character), :int) || 0
  def str(character), do: Map.get(stats(character), :str) || 0
  def dex(character), do: Stats.query_dex(stats(character))

  def temp(character), do: (character.meta && character.meta.temp) || %{}

  def put_temp(conn, key, value) do
    character = current(conn)
    temp = Map.put(temp(character), key, value)
    put_character(conn, %{character | meta: %{character.meta | temp: temp}})
  end

  def delete_temp(conn, key) do
    character = current(conn)
    temp = Map.delete(temp(character), key)
    put_character(conn, %{character | meta: %{character.meta | temp: temp}})
  end

  def truthy?(nil), do: false
  def truthy?(false), do: false
  def truthy?(0), do: false
  def truthy?(""), do: false
  def truthy?(_value), do: true

  def render(conn, text), do: Helpers.render_to_player(conn, text)
  def vision(conn, room_id, text), do: Helpers.broadcast_vision(conn, room_id, text)

  def get_room_state(room_id, key), do: Room.get_state_by_id(room_id, key)
  def put_room_state(room_id, key, value), do: Room.put_state_by_id(room_id, key, value)
  def delete_room_state(room_id, key), do: Room.delete_state_by_id(room_id, key)

  @doc "在房间地面生成一件物品实例（LPC `new(...)->move(this_object())`）。"
  def spawn_room_item(room_id, item_id) do
    instance = %Kalevala.World.Item.Instance{
      id: Kalevala.World.Item.Instance.generate_id(),
      item_id: item_id,
      created_at: DateTime.utc_now()
    }

    Room.add_item(room_id, instance)
  end

  @doc "扣气/精并落盘（LPC `receive_damage(\"jing\"/\"qi\", N)`）。"
  def damage_vital(conn, vital, amount) when vital in [:qi, :jing] and is_integer(amount) do
    character = current(conn)
    {:ok, character} = Damage.receive_damage(character, vital, amount)
    put_character(conn, character)
  end

  @doc "受创（LPC `receive_wound(\"qi\"/\"jing\", N)`，削减上限）。"
  def wound_vital(conn, vital, amount) when vital in [:qi, :jing] and is_integer(amount) do
    character = current(conn)
    {:ok, character} = Damage.receive_wound(character, vital, amount)
    put_character(conn, character)
  end

  @doc "直接设置气/精（LPC `set(\"qi\", N)`）。"
  def set_vital(conn, vital, value) when vital in [:qi, :jing] and is_integer(value) do
    character = current(conn)
    vitals = %{vitals(character) | vital => value}
    put_character(conn, %{character | meta: %{character.meta | vitals: vitals}})
  end

  @doc "持久化并写回更新的 `stats`。"
  def put_stats(conn, stats) do
    character = current(conn)
    character = %{character | meta: %{character.meta | stats: stats}}
    Records.save(character)
    put_character(conn, character)
  end

  @doc "按项目统一约定逐点提升技能（LPC `improve_skill(skill, points)`）。"
  def gain_skill(conn, skill, points) when is_integer(points) do
    current_stats = stats(current(conn))

    stats =
      if points > 0 and LearnGate.can_improve_skill?(current_stats, skill) do
        Enum.reduce(1..points, current_stats, fn _, acc ->
          {acc2, _improved} = SkillUpgrade.improve(acc, skill)
          acc2
        end)
      else
        current_stats
      end

    put_stats(conn, stats)
  end

  @doc "`ob = new(<item_id>); ob->move(me)`：把 `item_id` 的一件实例放进玩家背包。"
  def give_item(conn, item_id, opts \\ []) do
    Kantele.World.RoomActions.Helpers.give_item(conn, item_id, opts)
  end

  @doc "LPC `(int)me->query(\"jing\")`：精力下限兜底 0。"
  def jing(character), do: Map.get(vitals(character), :jing) || 0
  def qi(character), do: Map.get(vitals(character), :qi) || 0
  def neili(character), do: Map.get(vitals(character), :neili) || 0
  def max_neili(character), do: Map.get(vitals(character), :max_neili) || 0

  @doc "LPC `me->query(\"marks/<key>\")` / `set(\"marks/<key>\", value)`。"
  def mark(character, key), do: PlayerMeta.mark(character.meta, key)

  def put_mark(conn, key, value) do
    character = current(conn)
    meta = PlayerMeta.put_mark(character.meta, key, value)
    put_character(conn, %{character | meta: meta})
  end

  @doc "LPC `me->query(\"special_skill/clever\")`：`special_skills.clever` 或平铺旗标。"
  def clever?(character) do
    case Map.get(character.meta || %{}, :special_skills) do
      %{"clever" => level} when level in [true, 1] ->
        true

      %{clever: level} when level in [true, 1] ->
        true

      _ ->
        attrs = Map.get(character.meta || %{}, :attributes) || %{}
        Map.get(attrs, "special_skill/clever") in [true, 1]
    end
  end
end
