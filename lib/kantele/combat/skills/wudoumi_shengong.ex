defmodule Kantele.Combat.Skills.WudoumiShengong do
  @moduledoc """
  武学实装「wudoumi-shengong」（源 wudoumi-shengong.c，由 translate_skill.exs 生成）

  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：difficult_level, exert_function_file, perform_action_file, practice_skill, skill_improved, valid_force（valid_learn 已迁移）
  - perform/exert 路由骨架见 tmp/perf_out/wudoumi_shengong/

  **valid_learn**：性格门（须「心狠手辣」或「国士无双」，源里由 `阴险奸诈` 改来以配合
  九阴九阳解反噬）读 `meta.character`；末门 `can_perform/wudoumi-shengong/gui`
  习得后追加「基本拳脚 >= 本技能等级」的要求，走 `Skill.mark?/2` 读 `meta.marks`。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @actions [
    %{
      "action" => "$N提运五斗米神功，呼的扑向$n，待至跟前，陡然一拳击向$n面门",
      "force" => 323,
      "attack" => 89,
      "parry" => 34,
      "dodge" => 31,
      "damage" => 58,
      "lvl" => 0,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N丝毫不动声色，右掌平伸，左掌运起五斗米神功的劲力，呼的一声拍向$n",
      "force" => 362,
      "attack" => 103,
      "parry" => 47,
      "dodge" => 43,
      "damage" => 63,
      "lvl" => 160,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N身形微微一展，一双手掌便似渗出血一般，双掌齐施，猛拍$n前胸",
      "force" => 413,
      "attack" => 122,
      "parry" => 51,
      "dodge" => 48,
      "damage" => 75,
      "lvl" => 180,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N一声呼啸，双掌回收，凌空划出一个圆圈，顿时一股热浪直涌$n而出",
      "force" => 451,
      "attack" => 113,
      "parry" => 47,
      "dodge" => 41,
      "damage" => 83,
      "lvl" => 200,
      "damage_type" => "内伤"
    }
  ]

  @impl true
  def id(), do: "wudoumi-shengong"

  @impl true
  def valid_enable(usage), do: usage in ["force", "parry", "unarmed"]

  # LPC `valid_learn(object me)`（源 wudoumi-shengong.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)
    personality = personality_of(character)

    cond do
      (personality != "心狠手辣") and (personality != "国士无双") ->
        {:error, "你暗想这五斗米神功损人不利己，修来何用？\n"}

      Stats.con(stats) < 24 ->
        {:error, "你按照法门运转了下内息，忽然只觉丹田一阵搅疼。\n"}

      Stats.skill(stats, "force") < 50 ->
        {:error, "你的基本内功火候不足，不能学五斗米神功。\n"}

      Stats.skill(stats, "unarmed") < 50 ->
        {:error, "你的基本拳脚火候不足，不能学五斗米神功。\n"}

      not is_nil(max_neili) and max_neili < 500 ->
        {:error, "你的内力修为不足，不能学五斗米神功。\n"}

      Stats.skill(stats, "force") < lvl ->
        {:error, "你的基本内功水平不够，难以锻炼更深厚的五斗米神功。\n"}

      # 习得绝招 `gui` 之后才追加的「基本拳脚 >= 本技能」门
      Kantele.Combat.Skill.mark?(character, "can_perform/wudoumi-shengong/gui") and
          Stats.skill(stats, "unarmed") < lvl ->
        {:error, "你的基本拳脚水平不够，难以锻炼更深厚的五斗米神功。\n"}

      true ->
        :ok
    end
  end

  # LPC `query_neili_improve(object me)`（源 wudoumi-shengong.c）：`lvl*lvl*15*10/100/200`，逐步整除。
  @impl true
  def query_neili_improve(stats, _character) do
    lvl = Stats.skill(stats, "wudoumi-shengong")

    div(div(lvl * lvl * 15 * 10, 100), 200)
  end

  # LPC `int difficult_level()` → 600（研修速度分母 100 + 本值）。
  @impl true
  def difficult_level(_stats), do: 600

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions

  @impl true
  def perform_list() do
    %{
      "gui" => Kantele.Combat.Skills.Performs.WudoumiShengong.Gui
    }
  end

  # LPC `skill_improved`（wudoumi-shengong.c:131）：`exception/wudoumi-count` += 等级+1，
  # 然后调用 check_count：若 max_neili>=3000 且 count>1000，施加 wudoumi-fanshi
  # 条件（时长 += count/10）并删除 exception/wudoumi-count。
  @impl true
  def skill_improved(stats, %{meta: meta} = character) do
    lvl = Stats.skill(stats, id())
    marks = Map.get(meta, :marks, %{})
    count = Map.get(marks, "exception/wudoumi-count", 0) + lvl + 1
    new_marks = Map.put(marks, "exception/wudoumi-count", count)
    character = %{character | meta: %{character.meta | marks: new_marks}}

    should_delete =
      Map.get(character.meta.vitals, :max_neili, 0) >= 3000 and count > 1000

    conditions =
      if should_delete do
        conds = Map.get(character, :conditions, %{})
        current = Map.get(conds, "wudoumi-fanshi", 0)
        Map.put(conds, "wudoumi-fanshi", current + div(count, 10))
      else
        Map.get(character, :conditions, %{})
      end

    new_marks =
      if should_delete, do: Map.delete(new_marks, "exception/wudoumi-count"), else: new_marks

    new_meta = %{character.meta | marks: new_marks}
    character = %{character | meta: new_meta}
    character = Map.put(character, :conditions, conditions)

    {stats, [], character}
  end

  @impl true
  def exert_list() do
    %{
      "powerup" => Kantele.Combat.Skills.Performs.WudoumiShengong.Powerup
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil

  # LPC `me->query("character")`：天性。本端口未建模 register 流程 → 恒 nil，
  # 与 LPC 未设定时 `query()` 返回 0 等价（`nil == "X"` 假、`nil != "X"` 真）。
  defp personality_of(%{meta: meta}) when is_map(meta), do: Map.get(meta, :character)
  defp personality_of(_character), do: nil
end
