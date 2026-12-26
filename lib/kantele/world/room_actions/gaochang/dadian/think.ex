defmodule Kantele.World.RoomActions.Gaochang.Dadian.Think do
  @moduledoc """
  d/gaochang/dadian.c: do_think() — 高昌大殿佛像参悟基本拳脚。

  LPC 逻辑（逐层门控）：
    1. query_skill("unarmed", 1) < 50 → write("基本拳脚了解太低……")
    2. !can_improve_skill("unarmed") → write("实战经验不足……")
    3. query("jing") < 100 → write("精力不能集中……")
    4. c_skill > 180 → write("学不到什么了……")
    5. else：query("special_skill/clever") 已置 → 无额外收获；
       未置 → 提升 basic unarmed 1 级（由 LearnGate 收敛）。

  UCL：`gaochang:dadian` `actions = { think = "do_think" }`。
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]
  alias Kantele.World.RoomActions.Helpers

  @low_skill "你对基本拳脚的了解显然太低，无法从佛像领悟更深的要义。\n"
  @low_exp "你的实战经验不足，无法从佛像领悟更高的武学。\n"
  @low_jing "你精力不能集中，现在无法领悟佛像真意。\n"
  @maxed "你感觉自己从佛像的姿势中学不到什么东西了。\n"
  @clever "你已悟出此门要义，再参亦无所得。\n"
  @gain "你从佛像的姿势中领悟到基本拳脚的要义，基本拳脚进步了。\n"

  @impl true
  def run(conn, %{room_id: _room_id}) do
    character = current_char(conn)

    cond do
      unarmed_level(character) < 50 ->
        Helpers.render_to_player(conn, @low_skill)
        conn

      not can_improve_unarmed?(character) ->
        Helpers.render_to_player(conn, @low_exp)
        conn

      jing(character) < 100 ->
        Helpers.render_to_player(conn, @low_jing)
        conn

      c_skill(character) > 180 ->
        Helpers.render_to_player(conn, @maxed)
        conn

      clever?(character) ->
        Helpers.render_to_player(conn, @clever)
        conn

      true ->
        improve_unarmed(conn, character)
    end
  end

  # ---- helpers ----

  defp current_char(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current_char(%{character: c}), do: c

  defp unarmed_level(%{meta: %{stats: %{skills: skills}}}) when is_map(skills),
    do: Map.get(skills, "unarmed", 0)
  defp unarmed_level(_), do: 0

  defp can_improve_unarmed?(%{meta: %{stats: stats}}) when is_map(stats),
    do: (stats.combat_exp || 0) >= 1000
  defp can_improve_unarmed?(_), do: false

  defp jing(%{meta: %{vitals: vitals}}) when is_map(vitals),
    do: Map.get(vitals, :jing, 0)
  defp jing(_), do: 0

  defp c_skill(%{meta: %{stats: %{skills: skills}}}) when is_map(skills),
    do: Map.get(skills, "unarmed", 0)
  defp c_skill(_), do: 0

  defp clever?(%{meta: %{temp: temp}}) when is_map(temp),
    do: Map.get(temp, "special_skill/clever", false)
  defp clever?(_), do: false

  defp improve_unarmed(conn, character) do
    stats = Map.get(character.meta, :stats) || %{}
    skills = Map.get(stats, :skills, %{})

    new_skills = Map.put(skills, "unarmed", (Map.get(skills, "unarmed", 0) + 1))
    new_stats = %{stats | skills: new_skills}

    character =
      %{character
        | meta: %{character.meta | stats: new_stats}}

    Kantele.Character.Records.save(character)

    conn
    |> put_character(character)
    |> Helpers.render_to_player(@gain)
  end
end