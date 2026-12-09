defmodule Kantele.Combat.Skills.ShenfengBian do
  @moduledoc """
  武学实装「shenfeng-bian」（源 shenfeng-bian.c，由 translate_skill.exs 生成）

  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：hit_ob, perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/shenfeng_bian/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N双手合什，内力灌注, 一式「未牧」，腰间$w似有灵性，笔直的刺向$n的$l",
      "force" => 0,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 0,
      "damage" => 0,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "未牧"
    },
    %{
      "action" => "$N沉肩滑步，手中$w一抖，一式「初调」，迅捷无比地分打左右两侧，$n顿时左右支绌，慌了手脚",
      "force" => 0,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 0,
      "damage" => 0,
      "lvl" => 0,
      "damage_type" => "拉伤",
      "skill_name" => "初调"
    },
    %{
      "action" => "$N将内力注入$w，蓦地使出一式「受制」，$w矫夭飞舞，直如神龙破空一般抽向$n",
      "force" => 0,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 0,
      "damage" => 0,
      "lvl" => 0,
      "damage_type" => "拉伤",
      "skill_name" => "受制"
    },
    %{
      "action" => "$N一声清啸，手中$w一招「回首」，划出漫天鞭影铺天盖地地向$n卷来，势道猛烈之极",
      "force" => 0,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 0,
      "damage" => 0,
      "lvl" => 0,
      "damage_type" => "拉伤",
      "skill_name" => "回首"
    },
    %{
      "action" => "$N急速旋绕手中$w，一式「驯服」，挥出无数旋转气流向$n逼去 ",
      "force" => 0,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 0,
      "damage" => 0,
      "lvl" => 0,
      "damage_type" => "拉伤",
      "skill_name" => "驯服"
    },
    %{
      "action" => "$N身体凌空飞起，右手大力挥出$w，一式「无碍」，一股排山倒海的鞭风直击向$n",
      "force" => 0,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 0,
      "damage" => 0,
      "lvl" => 0,
      "damage_type" => "拉伤",
      "skill_name" => "无碍"
    },
    %{
      "action" => "$N面露微笑跨前一步，右手$w轻扬，使出一式「任运」，鞭势平和中正，不带丝毫霸气",
      "force" => 0,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 0,
      "damage" => 0,
      "lvl" => 0,
      "damage_type" => "拉伤",
      "skill_name" => "任运"
    },
    %{
      "action" => "$N向前急进，双手握住$w，缓缓使出一式「相望」，鞭势沉稳, 一股劲风破空而起",
      "force" => 0,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 0,
      "damage" => 0,
      "lvl" => 0,
      "damage_type" => "拉伤",
      "skill_name" => "相望"
    },
    %{
      "action" => "$N狂舞手中$w，一式「独照」，鞭若蛟龙, 盘旋飞舞",
      "force" => 0,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 0,
      "damage" => 0,
      "lvl" => 0,
      "damage_type" => "拉伤",
      "skill_name" => "独照"
    },
    %{
      "action" => "$N身体螺旋飞舞，手中$w突然挥出，使出一式「双泯」，鞭势犹如雨中闪电,气势惊人",
      "force" => 0,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 0,
      "damage" => 0,
      "lvl" => 0,
      "damage_type" => "拉伤",
      "skill_name" => "双泯"
    }
  ]

  @impl true
  def id(), do: "shenfeng-bian"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "whip"]

  @impl true
  def practice_cost(), do: %{qi: 35, neili: 20}

  @impl true
  def practice_check(character) do
    cond do
      Skill.wielded_skill_type(character) != "whip" ->
        {:error, "你使用的武器不对。\n"}

      Stats.skill(character.meta.stats, "hunyuan-yiqi") < 100 ->
        {:error, "你混天一气不够,无法修练神风鞭。\n"}

      character.meta.vitals.qi < 50 ->
        {:error, "你的体力不够练神风鞭法。\n"}

      character.meta.vitals.neili < 50 ->
        {:error, "你的内力不够练神风鞭法。\n"}

      true -> :ok
    end
  end

  # LPC `valid_learn(object me)`（源 shenfeng-bian.c）
  @impl true
  def valid_learn(stats, character) do
    max_neili = max_neili_of(character)

    cond do
      not is_nil(max_neili) and max_neili < 800 ->
        {:error, "你的内力不足，没有办法练习鞭法, 多练些内力再来吧。\n"}

      Stats.int(stats) < 28 ->
        {:error, "你的先天悟性不足。\n"}

      Skill.wielding?(character) and Skill.wielded_skill_type(character) != "whip" ->
        {:error, "你必须先找一条鞭子才能练鞭法。\n"}

      true ->
        :ok
    end
  end

  # LPC shenfeng-bian.c 的 `body_name`（12 项，`random(sizeof(body_name))` 抽取）。
  @body_names ~w(
    左手腕 左胳膊 脖子 头部 腰部 左腿 小腿 左脚脚腕
    右手腕 右胳膊 右腿 右脚脚腕
  )

  # LPC `hit_ob(me, victim, damage_bonus, factor)`（kungfu/skill/shenfeng-bian.c）：
  #   进入即抽 `body_name`（即使随后返回 0 也已消耗随机数）。
  #   外层：`random(本技能) > 60` 且 neili>100；不成立则隐式返回 0。
  #   对手持械：`random(5)>2` → 封招 1 轮；parry 对抗成功 → **卸兵刃**，
  #     失败 → 对手 neili-50；两种都自耗 30。
  #   对手空手：parry 对抗成功且 `random(4)==0` → 封招 random(whip/60+1)+1、
  #     自耗 80、`receive_damage` 追加 (枯荣禅功/2 + damage/2) 无创伤伤害。
  #   外层成立时 LPC `return 1` → `plain_damage: 1`。
  @impl true
  def hit_ob(attacker, victim, damage, _factor, rng) do
    body = Enum.at(@body_names, Skill.lpc_random(rng, length(@body_names)))
    victim_weapon = Map.get(victim, :weapon_name)
    weapon = Map.get(attacker, :weapon_name) || ""
    times = div(Skill.skill_of(attacker, "whip"), 60) + 1

    if Skill.lpc_random(rng, Skill.skill_of(attacker, id())) > 60 and
         (Map.get(attacker, :neili) || 0) > 100 do
      if is_binary(victim_weapon) do
        if Skill.lpc_random(rng, 5) > 2 do
          head =
            "只见$N急速挥舞#{weapon}，转出无数个大小圈子，以阴柔之劲缠住对方的#{victim_weapon}！\n"

          if Skill.lpc_random(rng, Skill.skill_of(attacker, "parry")) >
               div(Skill.skill_of(victim, "parry"), 3) do
            {0,
             head <>
               "$N气运手臂用力一拽，#{victim_weapon}却无法从#{weapon}的缠绕中脱开，情急之下只好放弃了手中的兵刃。\n",
             [{"busy", %{"rounds" => 1}}],
             %{attacker_neili: 30, victim_disarm: true, plain_damage: 1}}
          else
            {0,
             head <>
               "$N暗运巧劲，#{victim_weapon}顺着方向快速旋转数下，解开了#{weapon}的缠绕。\n",
             [{"busy", %{"rounds" => 1}}],
             %{attacker_neili: 30, victim_neili: 50, plain_damage: 1}}
          end
        else
          {0, nil, [], %{plain_damage: 1}}
        end
      else
        if Skill.lpc_random(rng, Skill.skill_of(attacker, "parry")) >
             div(Skill.skill_of(victim, "parry"), 3) and Skill.lpc_random(rng, 4) == 0 do
          busy_rounds = Skill.lpc_random(rng, times) + 1
          plain = div(Skill.skill_of(attacker, "kurong-changong"), 2) + div(damage, 2)

          {0,
           "只见$N的鞭式灵动异常,#{weapon}转出无数个大小圈子，以阴柔之劲缠住了对方的#{body}！\n" <>
             "$N身形一缓,似乎受了点伤。\n", [{"busy", %{"rounds" => busy_rounds}}],
           %{attacker_neili: 80, plain_damage: plain}}
        else
          {0, nil, [], %{plain_damage: 1}}
        end
      end
    else
      {0, nil}
    end
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions
  @doc "当前等级对应的最高招式名（query_skill_name）"
  def query_skill_name(level) do
    @actions
    |> Enum.reverse()
    |> Enum.find(fn action -> level >= Map.get(action, "lvl", 0) end)
    |> case do
      nil -> nil
      action -> Map.get(action, "skill_name")
    end
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
