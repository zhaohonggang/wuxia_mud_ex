defmodule Kantele.World.RoomActions.Tiezhang.Mzfeng.Caiqi do
  @moduledoc """
  铁掌帮拇指峰（`tiezhang:mzfeng`）的 `do_caiqi`（`add_action("do_caiqi", "caiqi")`）。

  LPC 原文（`d/tiezhang/mzfeng.c`）：

      int do_caiqi(string arg)
      {
              object me;
              me = this_player();

              if ( ! living(me)) return 0;
              if ( ! living(this_player()) || arg != "song" )
              {
                      message_vision("你想干什么？\\n",me);
                      return 1;
              }
              if( me->is_busy() )
                      return notify_fail("你现在正忙着呢。\\n");
              if ((int)me->query_skill("force",1) > 100)
                      return notify_fail("依照你的内功修为已经再无法从树中吸取任何东西了！\\n");
              if ((int)me->query_skill("force", 1) < 30 )
                      return notify_fail("你的内功修为太低了，没办法从树中采气！\\n");
              if (! me->can_improve_skill("force"))
                      return notify_fail("你的实战经验不够，无法再加深你的内功！\\n");
              if((int)me->query("jing") < 40)
              {
                      write("你忽然觉得精神不济，无法控制体内的真气！\\n");
                      return 1;
              }
              me->receive_damage("jing", 30);
              message_vision(HIW "$N" HIW "闭上双眼，双手紧紧地贴住树干，开始缓缓吐呐练功。\\n" NOR, me);
              me->improve_skill("force", me->query("con") * 2 / 3);
              me->start_busy(random(2));
              return 1;
      }

  ## 移植要点

  - 参数不匹配：`message_vision("你想干什么？\\n", me)`（含行动者）。
  - `receive_damage("jing", 30)` → `Damage.receive_damage/3`。
  - `improve_skill("force", con * 2 / 3)`（整数除法 `div(con * 2, 3)`）→ 循环
    对应次数 `SkillUpgrade.improve/2`（项目统一约定）。
  - `start_busy(random(2))` → `Combat.start_busy/2`。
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

  @self_room "tiezhang:mzfeng"
  @skill "force"

  @what "你想干什么？\n"
  @busy "你现在正忙着呢。\n"
  @high_force "依照你的内功修为已经再无法从树中吸取任何东西了！\n"
  @low_force "你的内功修为太低了，没办法从树中采气！\n"
  @no_improve "你的实战经验不够，无法再加深你的内功！\n"
  @low_jing "你忽然觉得精神不济，无法控制体内的真气！\n"
  @vision "$N闭上双眼，双手紧紧地贴住树干，开始缓缓吐呐练功。\n"

  @impl true
  def run(conn, %{trailing: arg}) do
    char = Helpers.current(conn)
    stats = char.meta.stats || Stats.new()
    vitals = char.meta.vitals || Vitals.new()

    cond do
      not Carry.living?(char) ->
        :not_handled

      String.trim(to_string(arg)) != "song" ->
        Helpers.broadcast_vision(conn, @self_room, @what)

      Combat.busy?(char.meta.combat) ->
        Helpers.render_to_player(conn, @busy)

      Stats.skill(stats, @skill) > 100 ->
        Helpers.render_to_player(conn, @high_force)

      Stats.skill(stats, @skill) < 30 ->
        Helpers.render_to_player(conn, @low_force)

      not LearnGate.can_improve_skill?(stats, @skill) ->
        Helpers.render_to_player(conn, @no_improve)

      (vitals.jing || 0) < 40 ->
        Helpers.render_to_player(conn, @low_jing)

      true ->
        absorb(conn, char, stats)
    end
  end

  defp absorb(conn, char, stats) do
    {:ok, char} = Damage.receive_damage(char, :jing, 30)
    stats = char.meta.stats || stats

    points = div((Map.get(stats, :con) || 0) * 2, 3)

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
  end
end
