defmodule Kantele.World.RoomActions.Gaibang.Mishi.Think do
  @moduledoc """
  `d/gaibang/mishi.c` 的 `do_think`（`add_action("do_think", "think")`，
  密室参悟墙上杖法）。

  ## LPC 原文门序（`d/gaibang/mishi.c:29-68`）

      if (! living(me)) return 0;
      if (! living(this_player()) || arg != "wall")
          return notify_fail("你要参悟什么？\\n");
      if (me->is_busy()) return notify_fail("你现在正忙着呢。\\n");
      if ((int)me->query_skill("staff", 1) < 80) ... 过于高深 ...
      if ((int)me->query_skill("staff", 1) > 180) ... 过于肤浅 ...
      if ((int)me->query("jing") < 120) ... 精神不济 ...
      me->receive_damage("jing", 50 + random(60));
      if ( me->query( "special_skill/clever" ) ) add = me->query("int") + 10;
      else add = me->query("int");
      if (me->can_improve_skill("staff")) me->improve_skill("staff", add);
      me->start_busy(random(2));
      message_vision(... "$N聚精会神的参详墙上所记载的杖法，似有所悟。\\n", me);
      write("你对「基本杖法」有了新的领悟。\\n");

  ## ex 对应

  - ANSI 色码（`HIY`/`HIC`）剥离，文案与 LPC 逐字一致
  - `living(me)` 恒真（房间动作只在活玩家进程执行）
  - `query_skill("staff", 1)` → `Stats.skill(stats, "staff")`
  - `query("jing")` / `receive_damage("jing", 50 + random(60))` → `Vitals.damage(vitals, :jing, 50 + :rand.uniform(60) - 1)`
  - `special_skill/clever` → `attributes["special_skills"]["clever"]` 或旧旗标 /
    `meta.env[:special_skills]` 镜像（与 `special_command.ex` 同源）
  - `can_improve_skill("staff")` → `LearnGate.can_improve_skill?/2`
  - `improve_skill("staff", add)` → 循环 `add` 次 `SkillUpgrade.improve/2`（每次 +1，
    受 `Stats.improve_skill` 的实战经验上限自然截断）
  - `start_busy(random(2))` → `Combat.start_busy(combat, :rand.uniform(2) - 1)`
    （LPC `random(2)` 为 0..1）
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.Character.LearnGate
  alias Kantele.Character.SkillUpgrade
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.RoomActions.Helpers

  @staff "staff"
  @what "你要参悟什么？\n"
  @busy "你现在正忙着呢。\n"
  @too_deep "你发现墙上所记载的杖法过于高深，自己无法领会到任何东西。\n"
  @too_shallow "你发现墙上所记载的杖法过于肤浅，自己无法领会到任何东西。\n"
  @too_tired "你现在精神不济，过于疲倦，还是先休息一会吧。\n"
  @vision "\n$N聚精会神的参详墙上所记载的杖法，似有所悟。\n"
  @insight "你对「基本杖法」有了新的领悟。\n"

  @impl true
  def run(conn, %{verb: "think", trailing: arg, room_id: room_id}) do
    do_think(conn, room_id, String.trim(arg), &:rand.uniform/1)
  end

  def run(conn, _params), do: conn

  defp do_think(conn, room_id, arg, roll) do
    if arg != "wall" do
      Helpers.render_to_player(conn, @what)
    else
      character = current(conn)
      stats = character.meta.stats || Stats.new()
      vitals = character.meta.vitals || Vitals.new()
      combat = character.meta.combat || %Combat{}
      c_skill = Stats.skill(stats, @staff)

      cond do
        Combat.busy?(combat) ->
          Helpers.render_to_player(conn, @busy)

        c_skill < 80 ->
          Helpers.render_to_player(conn, @too_deep)

        c_skill > 180 ->
          Helpers.render_to_player(conn, @too_shallow)

        vitals.jing < 120 ->
          Helpers.render_to_player(conn, @too_tired)

        true ->
          jing_cost = 50 + roll.(60) - 1
          add = Stats.int(stats) + if(clever?(character), do: 10, else: 0)

          stats2 =
            if LearnGate.can_improve_skill?(stats, @staff) and add > 0 do
              Enum.reduce(1..add, stats, fn _, acc ->
                {acc2, _improved} = SkillUpgrade.improve(acc, @staff)
                acc2
              end)
            else
              stats
            end

          vitals2 = Vitals.damage(vitals, :jing, jing_cost)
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

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
