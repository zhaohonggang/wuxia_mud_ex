defmodule Kantele.World.RoomActions.Xiakedao.Shidong.Think do
  @moduledoc """
  侠客岛石室二/四/七（`d/xiakedao/shidong2.c`、`shidong4.c`、`shidong7.c`）的
  `do_think`（`add_action("do_think", "think")`）。

  三房共用同一套门序，仅「基本内功下限」与「太玄功区间」不同：

  | 房间 | force | taixuan-gong |
  | --- | --- | --- |
  | `xiakedao:shidong2` | >= 200 | < 60（无下限） |
  | `xiakedao:shidong4` | >= 220 | 60..119 |
  | `xiakedao:shidong7` | >= 220 | 120..179 |

  门序（逐条照抄 LPC）：`arg != "bi"` → busy/fighting → 已识字 → `int < 38` →
  `dex < 34` → `force` 不足 → `max_neili < 5000` → `jing < 85` → 太玄功过深
  （仅 4/7）→ 太玄功过浅。通过后扣 `jing 75`、`can_improve_skill("taixuan-gong")`
  时提升 `add = clever ? int/3 : int/10` 级、`start_busy(random(2))`、广播
  「聚精会神…似有所悟」+ 私有「有了新的领悟」。

  `look_bi` 已由 `Kantele.World.ItemDescHandlers.PlayerSkill` 承担（UCL 的
  `item_desc.bi.kind = "player_skill"`），本模块只处理 `think bi`。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.{Combat, LearnGate, SkillUpgrade, Stats, Vitals}
  alias Kantele.World.RoomActions.Helpers

  @configs %{
    "xiakedao:shidong2" => %{force_min: 200, taixuan_min: nil, taixuan_max: 60},
    "xiakedao:shidong4" => %{force_min: 220, taixuan_min: 60, taixuan_max: 120},
    "xiakedao:shidong7" => %{force_min: 220, taixuan_min: 120, taixuan_max: 180}
  }

  @skill "taixuan-gong"

  @what "你要参悟什么？\n"
  @busy "你现在正忙着呢。\n"
  @literate "你发现石壁上的武功深奥之极，一时难以体会！\n"
  @low_int "你若有所悟，然而总是有点不明白。\n"
  @low_dex "你研究了半天，只觉招式始终无法随意施展。\n"
  @low_force "你的基本内功火候不够，无法领悟石壁上的武功。\n"
  @low_neili "你的内力修为不足，无法学习石壁上的武功。\n"
  @low_jing "你现在精神不济，过于疲倦，还是休息一会吧。\n"
  @too_complex "你觉得石壁上记载的武功对你来说过于复杂，一时难以领悟。\n"
  @too_shallow "你觉得石壁上记载的武功对你来说太浅了，结果你什么也没学到。\n"
  @vision "\n$N聚精会神的参详墙上所记载的神功，似有所悟。\n"
  @insight "你对「太玄功」有了新的领悟。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    case @configs[room_id] do
      nil ->
        :not_handled

      cfg ->
        if String.trim(arg || "") != "bi" do
          Helpers.render_to_player(conn, @what)
        else
          think(conn, room_id, cfg)
        end
    end
  end

  defp think(conn, room_id, cfg) do
    character = Helpers.current(conn)
    stats = character.meta.stats || Stats.new()
    vitals = character.meta.vitals || Vitals.new()
    combat = character.meta.combat || %Combat{}
    env = character.meta.env || %{}

    cond do
      Combat.busy?(combat) or Combat.fighting?(combat) ->
        Helpers.render_to_player(conn, @busy)

      Stats.skill(stats, "literate") > 0 or truthy?(Map.get(env, "learned_literate")) ->
        Helpers.render_to_player(conn, @literate)

      Stats.int(stats) < 38 ->
        Helpers.render_to_player(conn, @low_int)

      (stats.dex || 0) < 34 ->
        Helpers.render_to_player(conn, @low_dex)

      Stats.skill(stats, "force") < cfg.force_min ->
        Helpers.render_to_player(conn, @low_force)

      (vitals.max_neili || 0) < 5000 ->
        Helpers.render_to_player(conn, @low_neili)

      (vitals.jing || 0) < 85 ->
        Helpers.render_to_player(conn, @low_jing)

      not is_nil(cfg.taixuan_min) and Stats.skill(stats, @skill) < cfg.taixuan_min ->
        Helpers.render_to_player(conn, @too_complex)

      Stats.skill(stats, @skill) >= cfg.taixuan_max ->
        Helpers.render_to_player(conn, @too_shallow)

      true ->
        apply_insight(conn, room_id, character, stats, vitals, combat)
    end
  end

  defp apply_insight(conn, room_id, character, stats, vitals, combat) do
    add = div(Stats.int(stats), if(clever?(character), do: 3, else: 10))

    stats2 =
      if LearnGate.can_improve_skill?(stats, @skill) and add > 0 do
        Enum.reduce(1..add, stats, fn _, acc ->
          {acc2, _improved} = SkillUpgrade.improve(acc, @skill)
          acc2
        end)
      else
        stats
      end

    vitals2 = Vitals.damage(vitals, :jing, 75)
    combat2 = Combat.start_busy(combat, :rand.uniform(2) - 1)

    character = %{
      character
      | meta: %{character.meta | stats: stats2, vitals: vitals2, combat: combat2}
    }

    conn
    |> Helpers.broadcast_vision(room_id, @vision)
    |> Helpers.render_to_player(@insight)
    |> put_character(character)
  end

  # LPC `query("special_skill/clever")`：与 special_command.ex 的 owned_skills/1 同形状。
  defp clever?(character) do
    attrs = Map.get(character, :attributes) || %{}
    env = get_in(character, [Access.key(:meta), Access.key(:env)]) || %{}
    specials = Map.get(attrs, "special_skills") || Map.get(attrs, :special_skills) || %{}

    Map.get(specials, "clever") in [true, 1] or
      Map.get(attrs, "special_skill/clever") in [true, 1] or
      "clever" in Enum.map(
        List.wrap(Map.get(env, :special_skills) || Map.get(env, "special_skills")),
        &to_string/1
      )
  end

  defp truthy?(v), do: not (is_nil(v) or v == false or v == 0 or v == "")
end
