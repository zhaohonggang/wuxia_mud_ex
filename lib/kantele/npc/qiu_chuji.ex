defmodule Kantele.NPC.QiuChuji do
  @moduledoc """
  丘处机 `greeting()` / `check_body()`（LPC `kungfu/class/quanzhen/qiu.c:118-172`）。

  ## greeting

  - 同门 → 不问候；
  - 非本门且 `is_not_bad()`（shen > -500）→ `hmm` + “这里是本教重地，你走动小心些。”；
  - 非本门且为恶 → “你这魔头…” + `kill_ob(ob)`。

  ## check_body

  LPC 在 `chat_msg_combat` 里以闭包 `(: check_body :)` 调用：

  - 无武器 / 气血高于半血 / 同房有马钰或王处一 → return；
  - 否则 `message_vision` 喝骂，`max_neili/neili=6500`，`jifa sword tonggui-jian`，
    战斗台词切为 `perform sword.fen` / `recover`。
  """

  alias Kantele.Character.Family
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.Room
  alias Kantele.World.NpcActions.Helpers

  import Kalevala.Character.Conn, only: [put_character: 2]

  @guards ["马钰", "王处一", "ma yu", "wang chuyi"]

  def greet(_npc, player) do
    cond do
      family_name(player) == "全真教" ->
        :skip

      not_bad?(player) ->
        {:say, ["{npc}哼了一声。", "{npc}说道：这里是本教重地，你走动小心些。"]}

      true ->
        {:say, ["{npc}说道：你这魔头，竟敢闯入我全真重地，接招！"], {:kill, player}}
    end
  end

  def check_body(conn, character) do
    combat = character.meta.combat
    vitals = character.meta.vitals
    weapon = equipped_weapon(combat)

    cond do
      is_nil(weapon) ->
        conn

      is_nil(vitals) or vitals.qi > div(vitals.max_qi, 2) ->
        conn

      guards_present?(character.room_id) ->
        conn

      true ->
        weapon_name = Map.get(weapon, :name) || Map.get(weapon, "name") || "长剑"

        Room.tell_room(
          %Room{id: character.room_id},
          "\n#{character.name}一振手中#{weapon_name}，喝道：天杀的贼子！今天你我就拼个鱼死网破！\n\n"
        )

        vitals = %Vitals{vitals | max_neili: 6_500, neili: 6_500}

        stats = %{
          character.meta.stats
          | mapped: Map.put(character.meta.stats.mapped || %{}, "sword", "tonggui-jian")
        }

        meta = %{
          character.meta
          | vitals: vitals,
            stats: stats,
            chat_msg_combat: ["perform sword.fen", "recover"]
        }

        put_character(conn, %{character | meta: meta})
    end
  end

  defp equipped_weapon(%{equipped: equipped}) when is_map(equipped) do
    Map.get(equipped, :weapon) || Map.get(equipped, "weapon")
  end

  defp equipped_weapon(_combat), do: nil

  defp guards_present?(room_id) when is_binary(room_id) do
    (Room.npc_characters_by_id(room_id) || [])
    |> Enum.any?(fn c -> Map.get(c, :name) in @guards end)
  end

  defp guards_present?(_room_id), do: false

  defp family_name(player) do
    case Map.get(player.meta || %{}, :family) do
      family when is_map(family) -> Family.name(family)
      _ -> nil
    end
  end

  defp not_bad?(player) do
    case Map.get(player.meta || %{}, :stats) do
      %Stats{} = stats -> (stats.shen || 0) > -500
      _ -> true
    end
  end

  # 保留给未来 greeting 文案需要动态敬称时使用（当前 LPC 无 respect 占位）。
  def respect(player), do: Helpers.respect(player)
end
