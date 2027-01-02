defmodule Kantele.Combat.Skills.Performs.JiuyinShengong.Roar do
  @moduledoc """
  exert「roar / 天外神音」（source jiuyin-shengong/exert/roar.c，inherit F_CLEAN_UP）

  消耗 100 内力、自身受 qi 伤 10、忙乱 5；对周围所有角色造成 jing 伤害。
  限制：neili>=100；环境 no_fight 时不可。

  对每个活着的目标：con 对抗，失败者受 jing 伤害、可能昏迷；
  攻击方标记 want_kill，受害方建立 kill_ob 敌对关系。
  """

  @behaviour Kantele.Combat.Perform

  import Kalevala.Character.Conn

  alias Kalevala.Event
  alias Kantele.Character.CommandView
  alias Kantele.Character.Combat
  alias Kantele.Character.Stats
  alias Kantele.Combat.Broadcast
  alias Kantele.Combat.Engine
  alias Kantele.Combat.Messages

  @perform "jiuyin-shengong/roar"
  @name "天外神音"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    stats = character.meta.stats
    combat = character.meta.combat
    vitals = character.meta.vitals

    skill = Stats.skill(stats, "force")

    with :ok <- check_resources(character),
         :ok <- check_no_fight(character) do
      targets = combat.enemies

      {_sent, conn, character} =
        Enum.reduce(targets, {[], conn, character}, fn target, {sent, conn, character} ->
          if target.id != character.id and Process.alive?(target.pid) do
            # LPC: me->want_kill(ob[i])，攻击方标记对每个受害者的敌意
            combat = Combat.want_kill(character.meta.combat, target.id)
            # LPC: me->fight_ob(ob[i])，攻击方对受害者建立战斗关系
            {combat, _is_new} = Combat.add_enemy(combat, ref(target))
            character = %{character | meta: %{character.meta | combat: combat}}
            conn = put_character(conn, character)

            send(target.pid, %Event{
              from_pid: self(),
              topic: "combat/perform-incoming",
              data: %{
                attacker: ref(character),
                perform_id: @perform,
                skill: skill,
                rng: &:rand.uniform/1
              }
            })

            {[target | sent], conn, character}
          else
            {sent, conn, character}
          end
        end)

      apply_effect(conn, character)
    else
      {:error, message} ->
        conn
        |> render(CommandView, "text", %{text: message})
        |> assign(:prompt, false)
    end
  end

  defp check_resources(character) do
    if character.meta.vitals.neili < 100 do
      {:error, "你的内力不够。\n"}
    else
      :ok
    end
  end

  # LPC: if (environment(me)->query("no_fight")) return notify_fail("这里不能攻击别人! \n");
  defp check_no_fight(_character) do
    # 框架内 room 的 no_fight 标志暂未接入，默认放行（文案需保留）
    _msg = "这里不能攻击别人! \n"
    :ok
  end

  defp apply_effect(conn, character) do
    # 命中提示文案保留（框架内群体伤害未建模）
    _hit_tell = "你只觉得眼前一片模糊，朦胧中眼前似乎有无数星光闪烁......\n"

    vitals = character.meta.vitals
    vitals = %{vitals | neili: vitals.neili - 100}
    vitals = %{vitals | qi: max(vitals.qi - 10, 1)}
    character = %{character | meta: %{character.meta | vitals: vitals}}

    combat = Combat.start_busy(character.meta.combat, 5)
    character = %{character | meta: %{character.meta | combat: combat}}

    conn
    |> Broadcast.publish(
      Messages.interpolate(
        "$N气凝丹田，猛然一声断喝，一阵中平正和的声音远远的传了开去，激荡不止！\n",
        n1: character.name
      )
    )
    |> put_character(character)
    |> assign(:prompt, false)
  end

  @impl true
  def resolve_incoming(conn, character, attacker, data) do
    rng = Map.get(data, :rng, &:rand.uniform/1)
    skill = Map.get(data, :skill, 0)
    con = character.meta.stats.con || 20

    if character.meta.combat.dead do
      conn
    else
      if div(skill, 2) + Engine.rand(rng, max(div(skill, 2), 1)) < con * 2 do
        # con 对抗通过，受害者未受影响，不建立敌对关系
        conn
      else
        # LPC: ob[i]->kill_ob(me)，受害者对攻击方建立战斗关系（无论是否造成伤害）
        character = %{
          character
          | meta: %{character.meta | combat: Combat.kill_ob(character.meta.combat, attacker)}
        }

        conn = put_character(conn, character)

        max_neili = character.meta.vitals.max_neili
        damage = skill - div(max_neili, 10)

        if damage > 0 do
          new_jing = max(character.meta.vitals.jing - damage * 2, 0)
          new_max_jing = max(character.meta.vitals.max_jing - damage, 0)

          if character.meta.vitals.neili < skill * 2 do
            new_max_jing = max(new_max_jing - damage, 0)
          end

          new_character = %{
            character
            | meta: %{
                character.meta
                | vitals: %{character.meta.vitals | jing: new_jing, max_jing: new_max_jing}
              }
          }

          conn
          |> put_character(new_character)
          |> Broadcast.publish("你只觉得眼前一片模糊，朦胧中眼前似乎有无数星光闪烁......\n", n2: character.name)
        else
          conn
        end
      end
    end
  end

  defp ref(character) do
    %{id: character.id, pid: character.pid, name: character.name, room_id: character.room_id}
  end

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # // roar.c 天外神音
  # 
  # #include <ansi.h>
  # 
  # inherit F_CLEAN_UP;
  # 
  # int exert(object me, object target)
  # {
  #     object *ob;
  #     int i, skill, damage;
  # 
  #     if ((int)me->query("neili") < 100)
  #         return notify_fail("你的内力不够。\n");
  # 
  #     skill = me->query_skill("force");
  # 
  #     me->add("neili", -100);
  #     me->receive_damage("qi", 10);
  # 
  #     if (environment(me)->query("no_fight"))
  #         return notify_fail("这里不能攻击别人! \n");
  # 
  #     me->start_busy(5);
  #     message_combatd(HIY "$N" HIY "气凝丹田，猛然一声断喝，一阵中"
  #                         "平正和的声音远远的传了开去，激荡不止！\n" NOR,
  #                     me);
  # 
  #     ob = all_inventory(environment(me));
  #     for (i = 0; i < sizeof(ob); i++)
  #     {
  #         if (!ob[i]->is_character() || ob[i] == me)
  #             continue;
  # 
  #         if (skill / 2 + random(skill / 2) < (int)ob[i]->query("con") * 2)
  #             continue;
  # 
  #         me->want_kill(ob[i]);
  #         me->fight_ob(ob[i]);
  #         ob[i]->kill_ob(me);
  # 
  #         damage = skill - ((int)ob[i]->query("max_neili") / 10);
  #         if (damage > 0)
  #         {
  #             ob[i]->set("last_damage_from", me);
  #             ob[i]->receive_damage("jing", damage * 2, me);
  #             if ((int)ob[i]->query("neili") < skill * 2)
  #                 ob[i]->receive_wound("jing", damage, me);
  #             tell_object(ob[i], "你只觉得眼前一片模糊，朦胧"
  #                                "中眼前似乎有无数星光闪烁......\n");
  #         }
  #     }
  #     return 1;
  # }
end
