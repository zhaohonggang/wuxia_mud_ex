defmodule Kantele.Combat.SkillsEffectParryTest do
  use ExUnit.Case, async: true

  alias Kantele.Combat.Engine
  alias Kantele.Combat.Fighter
  alias Kantele.Combat.Skills
  alias Kantele.Combat.Skills.BoyunSuowu
  alias Kantele.Combat.Skills.DafumoQuan
  alias Kantele.Combat.Skills.DuguJiujian
  alias Kantele.Combat.Skills.JingangBuhuaiti
  alias Kantele.Combat.Skills.JinzhongZhao
  alias Kantele.Combat.Skills.JiuyangShengong
  alias Kantele.Combat.Skills.KongmingQuan
  alias Kantele.Combat.Skills.QiankunDanuoyi
  alias Kantele.Combat.Skills.TaijiJian
  alias Kantele.Combat.Skills.TaijiQuan
  alias Kantele.Combat.Skills.TianluoDiwang
  alias Kantele.Combat.Skills.WaiBagua

  # {module, LPC skill id, [{threshold, value}], final value}
  # 每对表示 `lvl < threshold -> value`，最后 `return final`。
  @ladders [
    {BoyunSuowu, "boyun-suowu", [{80, 0}, {200, 50}, {280, 80}, {350, 100}], 120},
    {DafumoQuan, "dafumo-quan", [{80, 0}, {200, 50}, {280, 80}, {350, 100}], 120},
    {DuguJiujian, "dugu-jiujian",
     [
       {90, 0},
       {100, 50},
       {125, 55},
       {150, 60},
       {175, 65},
       {200, 70},
       {225, 75},
       {250, 80},
       {275, 90},
       {325, 100},
       {350, 110}
     ], 120},
    {JingangBuhuaiti, "jingang-buhuaiti",
     [{100, 0}, {150, 50}, {200, 60}, {250, 70}, {300, 80}, {350, 90}, {400, 100}], 120},
    {JinzhongZhao, "jinzhong-zhao",
     [
       {100, 0},
       {150, 20},
       {200, 30},
       {250, 40},
       {300, 50},
       {350, 60},
       {400, 80},
       {480, 90},
       {500, 100}
     ], 120},
    {JiuyangShengong, "jiuyang-shengong",
     [{150, 0}, {200, 50}, {250, 60}, {300, 70}, {350, 80}, {400, 90}], 100},
    {KongmingQuan, "kongming-quan", [{80, 0}, {200, 50}, {280, 80}, {350, 100}], 120},
    {QiankunDanuoyi, "qiankun-danuoyi", [{80, 0}, {200, 40}, {280, 60}, {350, 80}], 100},
    {TaijiJian, "taiji-jian", [{80, 0}, {200, 50}, {280, 80}, {350, 100}], 120},
    {TaijiQuan, "taiji-quan", [{80, 0}, {200, 50}, {280, 80}, {350, 100}], 120},
    {TianluoDiwang, "tianluo-diwang", [{60, 0}, {160, 40}, {240, 60}, {320, 80}], 100},
    {WaiBagua, "wai-bagua", [{100, 0}, {150, 20}, {200, 40}, {250, 50}, {300, 60}, {350, 70}], 80}
  ]

  @sword_skills MapSet.new(["dugu-jiujian", "taiji-jian"])
  @mingjiao_skills MapSet.new(["qiankun-danuoyi"])

  # 让钩子满足自己的准入门，再单独验证阶梯。
  defp context(skill_id, level) do
    base = %{skills: %{skill_id => level}}

    cond do
      MapSet.member?(@sword_skills, skill_id) -> Map.put(base, :weapon_skill_type, "sword")
      MapSet.member?(@mingjiao_skills, skill_id) -> Map.put(base, :family_name, "明教")
      true -> base
    end
  end

  test "12 个技能的 query_effect_parry/1 与 LPC 阶梯逐段一致" do
    for {module, skill_id, ladder, final} <- @ladders do
      for {threshold, value} <- ladder do
        assert module.query_effect_parry(context(skill_id, threshold - 1)) == value,
               "#{skill_id} 在 #{threshold - 1} 级应为 #{value}"
      end

      {last_threshold, _} = List.last(ladder)

      assert module.query_effect_parry(context(skill_id, last_threshold)) == final,
             "#{skill_id} 在 #{last_threshold} 级应为 #{final}"

      assert module.query_effect_parry(context(skill_id, last_threshold + 1_000)) == final
      assert module.query_effect_parry(context(skill_id, 0)) == 0
    end
  end

  test "空手专属技能持械时返回 0" do
    for {module, skill_id, _ladder, _final} <- @ladders,
        skill_id in ["dafumo-quan", "kongming-quan", "taiji-quan", "tianluo-diwang"] do
      armed = context(skill_id, 400) |> Map.put(:weapon_name, "玄铁剑")
      assert module.query_effect_parry(armed) == 0, "#{skill_id} 持械应为 0"
    end
  end

  test "sword 专属技能非剑武器或无武器时返回 0" do
    for {module, skill_id, _ladder, _final} <- @ladders,
        skill_id in ["dugu-jiujian", "taiji-jian"] do
      assert module.query_effect_parry(
               context(skill_id, 400)
               |> Map.put(:weapon_skill_type, "blade")
             ) == 0

      assert module.query_effect_parry(%{skills: %{skill_id => 400}}) == 0
    end
  end

  test "qiankun-danuoyi 仅明教弟子享受招架加成" do
    for family <- [nil, "少林派", "桃花岛"] do
      stats = %{skills: %{"qiankun-danuoyi" => 400}, family_name: family}
      assert QiankunDanuoyi.query_effect_parry(stats) == 0
    end
  end

  test "引擎把映射 parry 特技的加成计入 PP（combatd.c:636）" do
    assert Skills.get("wai-bagua") == WaiBagua

    # wai-bagua 400 级 → LPC 加成 80；无加成时该次招架判定应失败。
    victim = %Fighter{
      Fighter.new()
      | id: "victim",
        name: "防守方",
        dex: 30,
        combat_exp: 0,
        skills: %{"parry" => 100, "wai-bagua" => 400, "dodge" => 1},
        mapped: %{"parry" => "wai-bagua"},
        applies: %{},
        weapon_name: nil
    }

    attacker = %Fighter{
      Fighter.new()
      | id: "attacker",
        name: "攻击方",
        str: 20,
        dex: 20,
        combat_exp: 0,
        skills: %{"unarmed" => 1},
        applies: %{damage: 22},
        weapon_name: nil
    }

    # 前两掷取最大（不闪避）；第三掷落在「无加成 PP」与「有加成 PP」之间。
    rng = fn n -> if n > 100_000, do: 120_000, else: n end

    assert Engine.attack_round(attacker, victim, rng: rng).outcome == :parry

    unmapped = %{victim | mapped: %{}}
    assert Engine.attack_round(attacker, unmapped, rng: rng).outcome == :hit
  end
end
