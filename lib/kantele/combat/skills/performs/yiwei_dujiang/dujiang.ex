defmodule Kantele.Combat.Skills.Performs.YiweiDujiang.Dujiang do
  @moduledoc """
  perform「dujiang」（source yiwei-dujiang/dujiang.c，由 translate_perform.py 生成，inherit F_SSERVER）

  门槛/资源消耗由提取器机械生成；攻击/命中/伤害/影响/回调等语义需人工按原始源码补齐（见文末参考注释）。
  """

  @behaviour Kantele.Combat.Perform

  import Kalevala.Character.Conn

  alias Kantele.Combat.Broadcast
  alias Kantele.Character.CommandView
  alias Kantele.Character.Combat
  alias Kantele.Character.Stats
  alias Kalevala.Event
  alias Kantele.Combat.Engine
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Messages
  alias Kantele.Combat.Performs

  @perform_id "yiwei-dujiang/dujiang"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "yiwei-dujiang")
    skill = Stats.skill(stats, "yiwei-dujiang")
    count = div(skill, 50)

    with :ok <- check_perform_known(character),
         :ok <- check_gates(character),
         {:ok, target} <- target(combat) do
      send(target.pid, %Event{
        from_pid: self(),
        topic: "combat/perform-incoming",
        data: %{
          attacker: ref(character),
          perform_id: @perform_id,
          level: lvl,
          skill: lvl,
          rng: rng
        }
      })

      apply_effect(conn, character)
    else
      {:error, message} ->
        conn
        |> render(CommandView, "text", %{text: message})
        |> assign(:prompt, false)
    end
  end

  defp check_perform_known(character) do
    if Stats.perform_known?(character.meta.stats, @perform_id) do
      :ok
    else
      {:error, "你所使用的外功中没有这种功能。\n"}
    end
  end

  # 核对说明 门槛由提取器机械生成，文案/查法需按原始源码核对
  defp check_gates(character) do
    with :ok <- check_levels(character),
         :ok <- check_mapped(character),
         :ok <- check_resources(character),
         :ok <- check_weapon(character),
         :ok <- check_other(character) do
      :ok
    end
  end

  defp check_levels(character) do
    stats = character.meta.stats

    cond do
      Stats.skill(stats, "yiwei-dujiang") < 150 -> {:error, "你的一苇渡江等级不够，难以施展此项绝技！\n"}
      Stats.skill(stats, "force") < 150 -> {:error, "你的轻功修为不够，不会使用此项绝技！\n"}
      Stats.skill(stats, "dodge") < 150 -> {:error, "你的内力修为不够使用「一苇渡江」！\n"}
      true -> :ok
    end
  end

  defp check_mapped(character) do
    stats = character.meta.stats

    cond do
      Stats.mapped(stats, "force") != "hunyuan-yiqi" -> {:error, "你现在没有激发少林内功为内功，难以施展。\n"}
      Stats.mapped(stats, "force") != "yijinjing" -> {:error, "你的身法不够使用「一苇渡江」绝技！\n"}
      Stats.mapped(stats, "force") != "luohan-fumogong" -> {:error, "你的内功火候不够，难以施展此项绝技！\n"}
      true -> :ok
    end
  end

  defp check_resources(character) do
    vitals = character.meta.vitals

    cond do
      vitals.max_neili < 1000 -> {:error, "你此时的内力不足！\n"}
      true -> :ok
    end
  end

  defp check_weapon(character) do
    # 核对说明 武器检查需人工核对（自动提取的文案仅供参考）：
    :ok
  end

  defp check_other(character) do
    if get_in(character.meta, [:temp, "dujiang"]) do
      {:error, "你已经运起「一苇渡江」了。\n"}
    else
      :ok
    end
  end

  defp apply_effect(conn, character) do
    # 无条件攻击方效果：消耗/Busy/Apply/暗器数量 + 前置广播
    vitals = character.meta.vitals
    vitals = %{vitals | neili: vitals.neili - 200}
    character = %{character | meta: Map.put(character.meta, :vitals, vitals)}
    combat = character.meta.combat
    combat = Combat.start_busy(combat, 2)
    character = %{character | meta: Map.put(character.meta, :combat, combat)}

    conn =
      Broadcast.publish(conn, "$N运起少林高深内功，施展「一苇渡江」绝技,身形一展，整个人顿时凌空飘起，身体变得越来越轻。", n1: character.name)

    Process.send_after(
      self(),
      %Event{
        from_pid: self(),
        topic: "combat/buff-expire",
        data: %{key: "dujiang", applies: %{}, message: expire_message()}
      },
      div(Stats.skill(character.meta.stats, "yiwei-dujiang"), 2) * 1000
    )

    conn
    |> put_character(character)
    |> assign(:prompt, false)
  end

  defp expire_message, do: "你的「一苇渡江」运功完毕，将内力收回丹田。\n"

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "这里没有可供攻击的对手。\n"}
    end
  end

  defp ref(character) do
    %{id: character.id, pid: character.pid, name: character.name, room_id: character.room_id}
  end

  @impl true
  def resolve_incoming(conn, character, attacker, data) do
    _stats = character.meta.stats
    ap = Map.get(data, :ap, 0)
    rng = Map.get(data, :rng, &:rand.uniform/1)
    _stats = character.meta.stats
    vitals = character.meta.vitals
    character = %{character | meta: %{character.meta | vitals: vitals}}
    Performs.feedback(attacker, 200, 2)
    msg = "$n被$N击中！"
    result = Messages.interpolate(msg, n1: attacker.name, n2: character.name)

    conn
    |> Broadcast.publish(result)
    |> put_character(character)
  end

  # 核对说明 原始抽取事实（供核对；完成后删除）：
  #   %{"add_costs": [{"neili", "-200"}], "assign_refs": [{"skill", "yiwei-dujiang"}], "busy_lines": ["me->start_busy(2);"], "level_gates": [{"dodge", "150"}, {"force", "150"}, {"yiwei-dujiang", "150"}], "map_gates": [{"force", "hunyuan-yiqi"}, {"force", "luohan-fumogong"}, {"force", "yijinjing"}], "remote_damage": false, "resource_gates": [{"max_neili", "1000"}, {"neili", "250"}], "temp_set": ["dujiang"]}

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # #include <ansi.h>
  # 
  # inherit F_SSERVER;
  # 
  # void remove_effect(object me, int amount, int amount1);
  # 
  # inherit F_CLEAN_UP;
  # 
  # int perform(object me, object target)
  # {
  #         // object weapon;
  #         string msg;
  #         int count, skill;
  # 
  #         if ((int)me->query_temp("dujiang"))
  #                 return notify_fail("你已经运起「一苇渡江」了。\n");
  # 
  #         if ((int)me->query_skill("yiwei-dujiang", 1)< 150)
  #                 return notify_fail("你的一苇渡江等级不够，难以施展此项绝技！\n");
  # 
  #         if ((me->query_skill_mapped("force") != "hunyuan-yiqi") && (me->query_skill_mapped("force") != "yijinjing") && (me->query_skill_mapped("force") != "luohan-fumogong"))
  #                 return notify_fail("你现在没有激发少林内功为内功，难以施展"  "。\n");
  #         if ((int)me->query_dex() < 30)
  #                 return notify_fail("你的身法不够使用「一苇渡江」绝技！\n");
  # 
  #         if ((int)me->query_skill("force", 1)< 150)
  #                 return notify_fail("你的内功火候不够，难以施展此项绝技！\n");
  # 
  #         if ((int)me->query_skill("dodge", 1)< 150)
  #                 return notify_fail("你的轻功修为不够，不会使用此项绝技！\n");
  # 
  #         if ((int)me->query("max_neili") < 1000)
  #                 return notify_fail("你的内力修为不够使用「一苇渡江」！\n");
  # 
  #         if ((int)me->query("neili") < 250)
  #                 return notify_fail("你此时的内力不足！\n");
  # 
  #         msg = HIB "$N" HIB "运起少林高深内功，施展「一苇渡江」绝技,"
  #                   "身形一展，整个人顿时凌空飘起，身体变得越来越轻。\n" NOR;
  # 
  #         message_combatd(msg, me, target);
  #         skill = me->query_skill("yiwei-dujiang", 1);
  # 
  #         count = skill / 50;
  # 
  #         if (me->is_fighting())
  #                 me->start_busy(2);
  # 
  #         me->add_temp("dex", count);
  #         me->set_temp("dujiang", 1);
  #         me->start_call_out((: call_other,  __FILE__, "remove_effect", me, count :), skill / 2);
  # 
  #         me->add("neili", -200);
  #         return 1;
  # }
  # 
  # void remove_effect(object me, int amount, int amount1)
  # {
  #         if ((int)me->query_temp("dujiang"))
  #         {
  #                 me->add_temp("dex", -amount);
  #                 me->delete_temp("dujiang");
  #                 tell_object(me, "你的「一苇渡江」运功完毕，将内力收回丹田。\n");
  #         }
  # }
end
