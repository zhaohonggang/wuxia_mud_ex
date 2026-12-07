defmodule Kantele.Combat.Skills.QiuyueLai do
  @moduledoc """
  武学实装「qiuyue-lai」（源 qiuyue-lai.c，由 translate_skill.exs 生成）

  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/qiuyue_lai/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Broadcast
  alias Kantele.World.Room

  import Kalevala.Character.Conn, only: [put_character: 2]

  @actions []

  @impl true
  def id(), do: "qiuyue-lai"

  @impl true
  def valid_enable(usage), do: usage in ["tanqin-jifa"]

  @impl true
  def practice_cost(), do: %{qi: 10, neili: 0}

  # LPC 另有「手持琴(handing)」「jing>=80」两道门；与 guangling_san / bihai_chaosheng
  # 同源 tanqin 技能保持一致，本仓 practice_check 仅建模 qi 门。
  # LPC 另有一道门：`me->query_temp("handing")` 必须是 `valid_as_qin()` 的琴，
  # practice_check/1 仅持 character 快照、拿不到手持物件对象，故只建模 jing/qi。
  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.jing < 80 ->
        {:error, "你的精神不够好，没法练习了。\n"}

      character.meta.vitals.qi < 30 ->
        {:error, "你现在口干舌燥，实在是太累了。\n"}

      true -> :ok
    end
  end

  # LPC `valid_learn(object me)`（源 qiuyue-lai.c）
  @impl true
  def valid_learn(stats, _character) do
    lvl = Stats.skill(stats, id())

    cond do
      Stats.skill(stats, "tanqin-jifa") < 50 ->
        {:error, "你的弹琴技法水平太差，还是先练好再说吧！\n"}

      Stats.skill(stats, "tanqin-jifa") < lvl ->
        {:error, "你的弹琴技法所有有限，无法领会更精妙的秋月籁。\n"}

      true ->
        :ok
    end
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  # ---------------------------------------------------------------------------
  # 歌谱技能效果钩子：do_effect/2
  # 对应 LPC qiuyue-lai.c do_effect(object me)
  # 由 ItemActions.Play.maybe_do_effect/3 调用，对房间内所有目标施加
  # 精气（jing）范围治疗。
  # ---------------------------------------------------------------------------
  @impl true
  def do_effect(conn, character) do
    stats = character.meta.stats

    # LPC: lvl = me->query_skill("tanqin-jifa", 1) / 2 +
    #             me->query_skill("qiuyue-lai", 1);
    lvl = div(Stats.skill(stats, "tanqin-jifa"), 2) + Stats.skill(stats, id())

    # LPC: if (lvl < 100) return;
    if lvl < 100 do
      conn
    else
      # LPC: obs = all_inventory(environment(me)) - ({ me });
      targets = Room.characters_for_conn(conn)

      # LPC: obs->receive_heal("jing", random(lvl) + 10);
      heal_amount = :rand.uniform(lvl) + 10

      # 记录是否有目标被治疗，只有在有有效目标时才广播（对应 LPC message("vision", ..., obs)）
      {conn, healed_count} =
        Enum.reduce(targets, {conn, 0}, fn target, {acc, count} ->
          # LPC: if (! obs[i]->is_character() || obs[i] == me || ! living(obs[i]))
          #               continue;
          if target.id == character.id or target.meta.combat.dead do
            {acc, count}
          else
            target_vitals =
              target.meta.vitals
              |> Vitals.heal(:jing, heal_amount)

            target =
              %{target | meta: %{target.meta | vitals: target_vitals}}

            {put_character(acc, target), count + 1}
          end
        end)

      # LPC: message("vision", HIC "你听了" + me->name() + HIC "一首秋"
      #             "月籁，便宛如置身于秋夜一般，灵台处一片"
      #             "清欣，精神为之一振。\n" NOR, obs);
      conn =
        if healed_count > 0 do
          Broadcast.publish(
            conn,
            "你听了#{character.name}一首秋月籁，便宛如置身于秋夜一般，灵台处一片清欣，精神为之一振。\n"
          )
        else
          conn
        end

      # 恢复行动者作为 conn 的更新角色
      conn = put_character(conn, character)

      conn
    end
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # // qiuyue-lai.c 秋月籁
  # 
  # #include <ansi.h>
  # 
  # inherit SKILL;
  # 
  # string type() { return "knowledge"; }
  # 
  # int valid_enable(string usage) { return usage == "tanqin-jifa"; }
  # 
  # int valid_learn(object me)
  # {
  #         if (me->query_skill("tanqin-jifa", 1) < 50)
  #                 return notify_fail("你的弹琴技法水平太差，还是先练好再说吧！\n");
  # 
  #         if (me->query_skill("tanqin-jifa", 1) < me->query_skill("qiuyue-lai", 1))
  #                 return notify_fail("你的弹琴技法所有有限，无法领会更精妙的秋月籁。\n");
  # 
  #         return 1;
  # }
  # 
  # int practice_skill(object me)
  # {
  #         object ob;
  # 
  #         if (! objectp(ob = me->query_temp("handing")) ||
  #             ! ob->valid_as_qin())
  #                 return notify_fail("你不拿琴在手上，怎么练习？\n");
  # 
  #         if ((int)me->query("jing") < 80)
  #                 return notify_fail("你的精神不够好，没法练习了。\n");
  # 
  #         if ((int)me->query("qi") < 30)
  #                 return notify_fail("你现在口干舌燥，实在是太累了。\n");
  # 
  #         me->receive_damage("jing", 25);
  #         me->receive_damage("qi", 10);
  # 
  #         return 1;
  # }
  # 
  # void do_effect(object me)
  # {
  #         object *obs;
  #         int lvl;
  # 
  #         lvl = me->query_skill("tanqin-jifa", 1) / 2 +
  #               me->query_skill("qiuyue-lai", 1);
  # 
  #         if (lvl < 100)
  #                 return;
  # 
  #         obs = all_inventory(environment(me)) - ({ me });
  #         obs->receive_heal("jing", random(lvl) + 10);
  #         message("vision", HIC "你听了" + me->name() + HIC "一首秋"
  #                         "月籁，便宛如置身于秋夜一般，灵台处一片"
  #                         "清欣，精神为之一振。\n" NOR, obs);
  # }
end
