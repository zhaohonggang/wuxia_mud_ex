defmodule Kantele.Combat.Skills.Performs.ZhuangziWu.Hua do
  @moduledoc """
  庄子舞「化蝶」（对照 `kungfu/skill/zhuangzi-wu/hua.c`）

  本招是自身增益，不向目标发 `perform-incoming`。按 LPC 门序校验
  `can_perform` → `hua_die` → 庄子舞/身法/内功/轻功 → 内力上限/当前内力，
  扣 200 内力，战斗中忙乱 2，广播开场文案，并以 `skill/2` 秒为时长挂
  `hua_die` buff（dex 加成 `skill/50`）；到期由 `combat/buff-expire` 回收
  加成并提示。LPC 中 `query_condition("drunk")/3` 计算后未被使用，故不迁移。
  """

  use Kantele.Combat.Performs.Simple,
    spec: %Kantele.Combat.Performs.Spec{
      id: "zhuangzi-wu/hua",
      kind: :perform,
      gates: [
        {:perform_known, "zhuangzi-wu/hua", "你所使用的外功中没有这种功能。\n"},
        {:no_buff, "hua_die", "你已经运起「化蝶」了。\n"},
        {:skill_min, "zhuangzi-wu", 150, "你的庄子舞等级不够，难以施展「化蝶」。\n"},
        {:custom, fn ctx -> ctx.stats.dex >= 32 end, "你的身法不够，难以施展「化蝶」。\n"},
        {:skill_min, "force", 150, "你的内功火候不够，难以施展「化蝶」。\n"},
        {:skill_min, "dodge", 150, "你的轻功修为不够，难以施展「化蝶」。\n"},
        {:max_neili_min, 1000, "你的内力修为不够，难以施展「化蝶」。\n"},
        {:neili_min, 250, "你此时的内力不足，难以施展「化蝶」。\n"}
      ],
      costs: %{neili: 200},
      effects: [
        {:buff, "hua_die", %{dex: {:div, {:skill, "zhuangzi-wu"}, 50}}}
      ],
      busy: {:if_fighting, 2},
      duration: {:div, {:skill, "zhuangzi-wu"}, 2},
      expire_message: "你的「化蝶」运行完毕，将内力收回丹田。\n",
      message: "$N一声清啸，身形一展，舞步宛如行云流水、彩碟飞扬，速度变得异常敏捷。\n\n"
    }

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息）=====
  # #include <ansi.h>
  #
  # #define HUA "「" MAG "化蝶" NOR "」"
  #
  # inherit F_SSERVER;
  #
  # inherit F_CLEAN_UP;
  #
  # void remove_effect(object me, int amount, int amount1);
  #
  # int perform(object me, object target)
  # {
  # //      object weapon;
  #         string msg;
  #         int count, cnt, skill;
  #
  #         if (userp(me) && ! me->query("can_perform/zhuangzi-wu/hua"))
  #                 return notify_fail("你所使用的外功中没有这种功能。\n");
  #
  #         if ((int)me->query_temp("hua_die"))
  #                 return notify_fail("你已经运起" HUA "了。\n");
  #
  #         if ((int)me->query_skill("zhuangzi-wu", 1) < 150)
  #                 return notify_fail("你的庄子舞等级不够，难以施展" HUA "。\n");
  #
  #         if ((int)me->query_dex() < 32)
  #                 return notify_fail("你的身法不够，难以施展" HUA "。\n");
  #
  #         if ((int)me->query_skill("force", 1) < 150)
  #                 return notify_fail("你的内功火候不够，难以施展" HUA "。\n");
  #
  #         if ((int)me->query_skill("dodge", 1) < 150)
  #                 return notify_fail("你的轻功修为不够，难以施展" HUA "。\n");
  #
  #         if ((int)me->query("max_neili") < 1000)
  #                 return notify_fail("你的内力修为不够，难以施展" HUA "。\n");
  #
  #         if ((int)me->query("neili") < 250)
  #                 return notify_fail("你此时的内力不足，难以施展" HUA "。\n");
  #
  #         msg = MAG "$N" MAG "一声清啸，身形一展，舞步宛如行云流水、彩碟飞"
  #               "扬，速度变得异常敏捷。\n\n" NOR;
  #
  #         message_combatd(msg, me, target);
  #         skill = me->query_skill("zhuangzi-wu", 1);
  #         cnt = (int)((int)me->query_condition("drunk") / 3);
  #
  #         count = skill / 50;
  #
  #         if (me->is_fighting())
  #                 me->start_busy(2);
  #
  #         me->add_temp("dex", count);
  #         me->set_temp("hua_die", 1);
  #         me->start_call_out((: call_other,  __FILE__, "remove_effect", me, count :), skill / 2);
  #
  #         me->add("neili", -200);
  #         return 1;
  # }
  #
  # void remove_effect(object me, int amount, int amount1)
  # {
  #         if ((int)me->query_temp("hua_die"))
  #         {
  #                 me->add_temp("dex", -amount);
  #                 me->delete_temp("hua_die");
  #                 tell_object(me, "你的" HUA "运行完毕，将内力收回丹田。\n");
  #         }
  # }
end
