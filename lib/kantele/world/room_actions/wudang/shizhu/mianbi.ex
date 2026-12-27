defmodule Kantele.World.RoomActions.Wudang.Shizhu.Mianbi do
  @moduledoc """
  武当石柱（`d/wudang/shizhu.c`）的 `do_mianbi`（`add_action("think","do_mianbi")`）。

  面对石柱静思参悟：需 literate>=100 且 taoism>=100，方可领悟 taiji-jian / taiji-quan / tiyunzong。
  对应 LPC：

      if (!arg) return notify_fail("...白忙一场，一无所获。\n");
      if (query_skill("literate", 1) < 100) return notify_fail("...没一个字认识。\n");
      if (query_skill("taoism", 1) < 100) return notify_fail("...每个字都认识，就是不知道说的是什么。\n");
      if (arg == "taiji-jian" || arg == "taiji-quan" || arg == "tiyunzong") { /* 各种失败文案 */ }
      else { /* 似有所悟 + 你对「xxx」有了新的理解 */ }
  """
  use Kantele.World.RoomAction

  alias Kantele.Character.Combat
  alias Kantele.Character.Stats
  alias Kantele.World.RoomActions.Helpers

  @self_room "wudang:shizhu"

  @msg_no_arg "$N面对着石柱趺坐静思良久，白忙一场，一无所获。\n"
  @msg_low_literate "$N面对着石柱上满面蝌蚪文，没一个字认识。\n"
  @msg_low_taoism "$N对石柱上每一个字都认识，就是不知道说的是什么。\n"

  @msg_exp_insufficient "$N的实战经验不足，无法领悟石柱内容。\n"
  @msg_too_tired "$N太累了，现在无法领悟石柱内容。\n"
  @msg_gain_vision "$N面对着石柱趺坐静思，过得良久，似有所悟。\n"
  @msg_gain_write "你对「{sn}」有了新的理解。\n"

  @min_literate 100
  @min_taoism 100
  @min_exp 0
  @meditatable_skills ["taiji-jian", "taiji-quan", "tiyunzong"]

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    character = conn.character
    stats = character.meta.stats

    arg = String.trim(arg || "")

    cond do
      arg == "" ->
        Helpers.broadcast_vision(conn, room_id, @msg_no_arg)

      Stats.skill(stats, "literate") < @min_literate ->
        Helpers.broadcast_vision(conn, room_id, @msg_low_literate)

      Stats.skill(stats, "taoism") < @min_taoism ->
        Helpers.broadcast_vision(conn, room_id, @msg_low_taoism)

      arg in @meditatable_skills ->
        meditate_skill(conn, room_id, character, stats, arg)

      true ->
        meditate_generic(conn, room_id, arg)
    end
  end

  defp meditate_skill(conn, room_id, character, stats, skill) do
    exp = Map.get(stats, :combat_exp, 0)

    cond do
      exp < @min_exp ->
        Helpers.broadcast_vision(conn, room_id, @msg_exp_insufficient)

      Combat.busy?(character.meta.combat) ->
        Helpers.broadcast_vision(conn, room_id, @msg_too_tired)

      true ->
        msg = String.replace(@msg_gain_vision, "{npc}", character.name || "你")
        Helpers.broadcast_vision(conn, room_id, msg)
        write_gain(conn, skill)
    end
  end

  defp meditate_generic(conn, _room_id, arg) do
    write_gain(conn, arg)
  end

  defp write_gain(conn, skill) do
    text = String.replace(@msg_gain_write, "{sn}", skill)
    Helpers.render_to_player(conn, text)
  end
end
