defmodule Kantele.World.RoomActions.Tiezhang.Lgfang.Cha do
  @moduledoc """
  铁掌帮练功房（`tiezhang:lgfang`）的 `do_cha`（`add_action("do_cha", "charu")`）。

  LPC 原文（`d/tiezhang/lgfang.c`）：

      int do_cha(string arg)
      {
              object me;
              me = this_player();

              if ( ! living(me)) return 0;
              if ( ! living(this_player()) || arg != "huo" )
              {
                      write("你想往哪儿插呀！\\n");
                      return 1;
              }
              if( me->is_busy() )
                      return notify_fail("你现在正忙着呢。\\n");
              if ( (int)me->query_skill("strike", 1) < 30 )
                      return notify_fail("你将双手插入镬中，灼热的铁沙登时烫得你怪叫不止，看来还是吧掌法练高点再来吧。\\n");
              if ( (int)me->query_skill("strike", 1) > 100)
                      return notify_fail("你将双手插入镬中，发现用铁沙练习已丝毫提高不了你的掌法了。\\n");
              if (! me->can_improve_skill("strike"))
                      return notify_fail("你的实战经验不够，无法再加深你的掌法！\\n");
              if((int)me->query("qi") < 40)
              {
                      write("你觉得一股热气直逼上来，焦燥难当。还是休息一下再接着练吧！\\n");
                      return 1;
              }
              me->receive_damage("qi", 30);
              me->improve_skill("strike", me->query("con") * 2);
              me->start_busy(random(2));
              message_vision(HIR "\\n$N" HIR "将双手插进镬中的铁沙里。\\n" NOR, me);
              write(RED "灼热的铁沙将你的双手烫得通红，你觉得双手登时变得更加强壮有力了。\\n" NOR);
              return 1;
      }

  ## 移植要点

  - `!living(me)` → `Carry.living?/1` 为假时 `:not_handled`（LPC `return 0`）。
  - `receive_damage("qi", 30)` → `Damage.receive_damage/3`。
  - `improve_skill("strike", con * 2)` → 循环 `con * 2` 次 `SkillUpgrade.improve/2`
    （项目统一约定，受 `LearnGate.can_improve_skill?/2` 收敛）。
  - `start_busy(random(2))` → `Combat.start_busy/2`（0 不设忙）。
  - `message_vision(..., me)` 含行动者 → `Helpers.broadcast_vision/3`；
    随后 `write` 行动者私有文案。
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Carry
  alias Kantele.Character.Combat
  alias Kantele.Character.LearnGate
  alias Kantele.Character.Records
  alias Kantele.Character.SkillUpgrade
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Feature.Damage
  alias Kantele.World.RoomActions.Helpers

  @self_room "tiezhang:lgfang"
  @skill "strike"

  @what "你想往哪儿插呀！\n"
  @busy "你现在正忙着呢。\n"
  @low_strike "你将双手插入镬中，灼热的铁沙登时烫得你怪叫不止，看来还是吧掌法练高点再来吧。\n"
  @high_strike "你将双手插入镬中，发现用铁沙练习已丝毫提高不了你的掌法了。\n"
  @no_improve "你的实战经验不够，无法再加深你的掌法！\n"
  @low_qi "你觉得一股热气直逼上来，焦燥难当。还是休息一下再接着练吧！\n"
  @vision "\n$N将双手插进镬中的铁沙里。\n"
  @self_msg "灼热的铁沙将你的双手烫得通红，你觉得双手登时变得更加强壮有力了。\n"

  @impl true
  def run(conn, %{trailing: arg}) do
    char = Helpers.current(conn)
    stats = char.meta.stats || Stats.new()
    vitals = char.meta.vitals || Vitals.new()

    cond do
      not Carry.living?(char) ->
        :not_handled

      String.trim(to_string(arg)) != "huo" ->
        Helpers.render_to_player(conn, @what)

      Combat.busy?(char.meta.combat) ->
        Helpers.render_to_player(conn, @busy)

      Stats.skill(stats, @skill) < 30 ->
        Helpers.render_to_player(conn, @low_strike)

      Stats.skill(stats, @skill) > 100 ->
        Helpers.render_to_player(conn, @high_strike)

      not LearnGate.can_improve_skill?(stats, @skill) ->
        Helpers.render_to_player(conn, @no_improve)

      (vitals.qi || 0) < 40 ->
        Helpers.render_to_player(conn, @low_qi)

      true ->
        practice(conn, char, stats, vitals)
    end
  end

  defp practice(conn, char, stats, _vitals) do
    {:ok, char} = Damage.receive_damage(char, :qi, 30)
    stats = char.meta.stats || stats

    points = (Map.get(stats, :con) || 0) * 2

    stats =
      if points > 0 and LearnGate.can_improve_skill?(stats, @skill) do
        Enum.reduce(1..points, stats, fn _, acc ->
          {acc2, _improved} = SkillUpgrade.improve(acc, @skill)
          acc2
        end)
      else
        stats
      end

    combat = char.meta.combat
    busy_rounds = :rand.uniform(2) - 1
    combat = Combat.start_busy(combat, busy_rounds)
    char = %{char | meta: %{char.meta | stats: stats, combat: combat}}
    Records.save(char)

    conn
    |> put_character(char)
    |> Helpers.broadcast_vision(@self_room, @vision)
    |> Helpers.render_to_player(@self_msg)
  end
end
