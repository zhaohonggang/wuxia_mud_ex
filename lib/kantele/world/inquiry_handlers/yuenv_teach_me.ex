defmodule Kantele.World.InquiryHandlers.YuenvTeachMe do
  @moduledoc """
  #56 越女 `teach_me()`（`d/hangzhou/npc/yuenv.c:60-101`）。

  LPC 原文四门 + 授艺：

  1. `gender != "女性"` → `say 这剑法只适合女性修炼，你还是免了吧！`
  2. `query_skill("yuenv-jian", 1) >= 1` → `say 你不是已经会了吗？还来找我干什么！`
  3. `query("dex") < 36` → `command("shake")` + `say 你先天身法不够，无法修炼越女剑术。`
  4. `query_skill("dodge") < 270` → `say 你轻功火候不足，无法修炼越女剑术。`
  5. 通过 → `say 恩，那好吧，我就教你越女剑术。` +
     `me->set_skill("yuenv-jian", 10)` +
     私有「你学会了越女剑术！」+ `say 下去好好练习吧。`

  `command("shake")` 按本项目惯例落成 emote 文本。UCL 中 `越女剑术` 的
  inquiry 由 `"(: teach_me : )"` 改为 `kind = "yuenv_teach_me"`。
  """

  import Kalevala.Character.Conn, only: [render: 4, prompt: 4, put_character: 2]

  alias Kantele.Character.CommandView
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.World.NpcActions.Helpers, as: NpcHelpers
  alias Kantele.World.RoomActions.Helpers, as: RoomHelpers

  @skill "yuenv-jian"
  @min_dex 36
  @min_dodge 270

  def run(conn, _config, %{asker_id: asker_id} = data) when is_map(data) do
    character = current(conn)

    if asker_id == character.id do
      teach_me(conn, character, data)
    else
      conn
    end
  end

  def run(conn, _config, _data), do: conn

  defp teach_me(conn, character, data) do
    meta = character.meta || %{}
    stats = meta.stats || %Stats{}
    env = Map.get(meta, :env) || %{}
    gender = Map.get(env, "gender") || Map.get(env, :gender)
    dex = Stats.dex(stats) || 0
    dodge = Stats.skill(stats, "dodge") || 0
    known = Stats.skill(stats, @skill) || 0

    cond do
      gender != "女性" ->
        say(conn, data, "这剑法只适合女性修炼，你还是免了吧！")

      known >= 1 ->
        say(conn, data, "你不是已经会了吗？还来找我干什么！")

      dex < @min_dex ->
        conn
        |> say(data, "越女摇了摇头。")
        |> say(data, "你先天身法不够，无法修炼越女剑术。")

      dodge < @min_dodge ->
        say(conn, data, "你轻功火候不足，无法修炼越女剑术。")

      true ->
        conn
        |> say(data, "恩，那好吧，我就教你越女剑术。")
        |> grant(character, meta, stats)
        |> say(data, "下去好好练习吧。")
    end
  end

  defp grant(conn, character, meta, stats) do
    stats = %{stats | skills: stats.skills || %{}}
    stats = Stats.set_skill(stats, @skill, 10)
    character = %{character | meta: %{meta | stats: stats}}
    Records.save(character)

    conn
    |> put_character(character)
    |> RoomHelpers.render_to_player("\e[1;32m你学会了越女剑术！\n\e[0m")
    |> prompt(CommandView, "prompt", %{})
  end

  defp say(conn, data, text) do
    case {Map.get(data, :npc_room_id), Map.get(data, :npc_name)} do
      {room_id, npc_name} when is_binary(room_id) and is_binary(npc_name) ->
        NpcHelpers.say(conn, room_id, npc_name, text)

      _ ->
        render(conn, CommandView, "text", %{text: text})
    end
  end

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character
end
