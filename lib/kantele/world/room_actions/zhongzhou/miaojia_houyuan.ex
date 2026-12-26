defmodule Kantele.World.RoomActions.Zhongzhou.MiaojiaHouyuan do
  @moduledoc """
  `d/zhongzhou/miaojia_houyuan.c::do_think`（`add_action("do_think", "think")`，
  参悟假山背面所刻苗家内功心法）。

  ## LPC 原文门序（`d/zhongzhou/miaojia_houyuan.c:29-68`）

      if (! living(me)) return 0;
      if (! living(this_player()) || arg != "jiashan")
          return notify_fail("你要参悟什么？\\n");
      if (me->is_busy()) return notify_fail("你现在正忙着呢。\\n");
      if ((int)me->query_skill("miaojia-neigong", 1) < 1) ... 毫无干系 ...
      if ((int)me->query_skill("miaojia-neigong", 1) < 100) ... 过于深奥 ...
      if ((int)me->query_skill("miaojia-neigong", 1) > 180) ... 过于肤浅 ...
      if (! me->can_improve_skill("miaojia-neigong")) ... 实战经验不足 ...
      if ((int)me->query("jing") < 80) ... 精神不济 ...
      me->receive_damage("jing", 60);
      if (me->can_improve_skill("miaojia-neigong"))
          me->improve_skill("miaojia-neigong",
              me->query("special_skill/clever") ? me->query("int") + 9 : me->query("int"));
      me->start_busy(random(2));
      message_vision(HIY "\\n$N聚精会神的参详假山上所记载的心法，似有所悟。\\n" NOR, me);
      write(HIC "你对「苗家内功」有了新的领悟。\\n" NOR);

  ## ex 对应

  - ANSI 色码剥离，文案与 LPC 逐字一致
  - `query_skill("miaojia-neigong", 1)` 兼容连字符/下划线两种键
  - `receive_damage("jing", 60)` → `Vitals.damage(vitals, :jing, 60)`
  - `can_improve_skill/1` → `LearnGate.can_improve_skill?/2`
  - `improve_skill` → 循环 `SkillUpgrade.improve/2`（每次 +1）
  - `start_busy(random(2))` → `Combat.start_busy(combat, roll.(2) - 1)`
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.Character.LearnGate
  alias Kantele.Character.SkillUpgrade
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.RoomActions.Helpers

  @skill_hyphen "miaojia-neigong"
  @skill_underscore "miaojia_neigong"
  @what "你要参悟什么？\n"
  @busy "你现在正忙着呢。\n"
  @unrelated "你发现假山上所记载的东西与自己所学毫无干系，看不出究竟。\n"
  @too_deep "你发现假山上所记载的内功心法过于深奥，自己全然无法看懂。\n"
  @too_shallow "你发现假山上所记载的内功心法过于肤浅，对自己已毫无帮助。\n"
  @no_improve "可能是实战经验不足的缘故，你再难以领会假山上记载的内容。\n"
  @too_tired "你现在精神不济，过于疲倦，还是休息一会吧。\n"
  @vision "\n$N聚精会神的参详假山上所记载的心法，似有所悟。\n"
  @insight "你对「苗家内功」有了新的领悟。\n"

  @impl true
  def run(conn, %{verb: "think", trailing: arg, room_id: room_id}) do
    do_think(conn, room_id, String.trim(arg), &:rand.uniform/1)
  end

  def run(conn, _params), do: conn

  defp do_think(conn, room_id, arg, roll) do
    if arg != "jiashan" do
      Helpers.render_to_player(conn, @what)
    else
      character = current(conn)
      stats = character.meta.stats || Stats.new()
      vitals = character.meta.vitals || Vitals.new()
      combat = character.meta.combat || %Combat{}
      skill_level = skill_level(stats)

      cond do
        Combat.busy?(combat) ->
          Helpers.render_to_player(conn, @busy)

        skill_level < 1 ->
          Helpers.render_to_player(conn, @unrelated)

        skill_level < 100 ->
          Helpers.render_to_player(conn, @too_deep)

        skill_level > 180 ->
          Helpers.render_to_player(conn, @too_shallow)

        not LearnGate.can_improve_skill?(stats, @skill_hyphen) ->
          Helpers.render_to_player(conn, @no_improve)

        vitals.jing < 80 ->
          Helpers.render_to_player(conn, @too_tired)

        true ->
          add = Stats.int(stats) + if(clever?(character), do: 9, else: 0)

          stats2 =
            if LearnGate.can_improve_skill?(stats, @skill_hyphen) and add > 0 do
              Enum.reduce(1..add, stats, fn _, acc ->
                {acc2, _improved} = SkillUpgrade.improve(acc, @skill_hyphen)
                acc2
              end)
            else
              stats
            end

          vitals2 = Vitals.damage(vitals, :jing, 60)
          combat2 = Combat.start_busy(combat, roll.(2) - 1)

          character = %{
            character
            | meta: %{
                character.meta
                | stats: stats2,
                  vitals: vitals2,
                  combat: combat2
              }
          }

          conn
          |> Helpers.broadcast_vision(room_id, @vision)
          |> Helpers.render_to_player(@insight)
          |> put_character(character)
      end
    end
  end

  defp skill_level(stats) do
    max(Stats.skill(stats, @skill_hyphen), Stats.skill(stats, @skill_underscore))
  end

  # LPC `query("special_skill/clever")`：与 gaibang/mishi/think.ex 同形状。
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

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
