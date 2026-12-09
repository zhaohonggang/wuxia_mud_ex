defmodule Kantele.Combat.SkillsSkillImprovedTest do
  use ExUnit.Case, async: true

  alias Kantele.Character.SkillUpgrade
  alias Kantele.Character.Stats
  alias Kantele.Combat.Skills

  @cases [
    {Skills.CanheZhi, "canhe-zhi", ~w(
      lianhua-zhi tianlong-zhi qilian-zhi tianzhu-fuzhi
      qixing-zhi youming-zhi xiuluo-zhi duoluoye-zhi
    )},
    {Skills.DaojianGuizhen, "daojian-guizhen", ~w(miaojia-jian hujia-daofa)},
    {Skills.DragonStrike, "dragon-strike", ~w(
      kanglong-youhui feilong-zaitian jianlong-zaitian hongjian-yulu
      qianlong-wuyong lishe-dachuan turu-qilai zhenjing-baili
      huoyue-zaiyuan shuanglong-qushui yuyue-yuyuan shicheng-liulong
      miyun-buyu sunze-youfu longzhan-yuye lvshuang-bingzhi
      diyang-chufan shenlong-baiwei
    )},
    {Skills.LiumaiShenjian, "liumai-shenjian", ~w(
      shaoshang-sword shangyang-sword zhongchong-sword
      guanchong-sword shaoze-sword shaochong-sword
    )},
    {Skills.SixFinger, "six-finger", ~w(
      shaoshang-sword shangyang-sword zhongchong-sword
      guanchong-sword shaoze-sword shaochong-sword
    )},
    {Skills.WushenJian, "wushen-jian", ~w(
      zigai-jian furong-jian shilin-jian zhurong-jian tianzhu-jian
    )},
    {Skills.XianglongZhang, "xianglong-zhang", ~w(
      kanglong-youhui feilong-zaitian jianlong-zaitian hongjian-yulu
      qianlong-wuyong lishe-dachuan turu-qilai zhenjing-baili
      huoyue-zaiyuan shuanglong-qushui yuyue-yuyuan shicheng-liulong
      miyun-buyu sunze-youfu longzhan-yuye lvshuang-bingzhi
      diyang-chufan shenlong-baiwei
    )}
  ]

  test "Stats.delete_skill/2 removes only the named skill key" do
    stats = %Stats{skills: %{"alpha" => 10, "beta" => 20}}

    result = Stats.delete_skill(stats, "alpha")

    assert result.skills == %{"beta" => 20}
    assert stats.skills == %{"alpha" => 10, "beta" => 20}
  end

  test "SkillUpgrade.improve/2 fires skill_improved/1 after a successful level-up" do
    stats = %Stats{skills: %{"canhe-zhi" => 5, "lianhua-zhi" => 100}}

    {result, improved?} = SkillUpgrade.improve(stats, "canhe-zhi")

    assert improved?
    assert Stats.skill(result, "canhe-zhi") == 6
    refute Map.has_key?(result.skills, "lianhua-zhi")
  end

  test "SkillUpgrade.apply_skill_improved/2 leaves unknown skills untouched" do
    stats = %Stats{skills: %{"unknown" => 9}}

    assert SkillUpgrade.apply_skill_improved("no-such-skill", stats) == stats
  end

  test "sub_skill family deletes every LPC sub_skill on improvement" do
    for {mod, id, sub_skills} <- @cases do
      skills =
        sub_skills
        |> Map.new(fn name -> {name, 123} end)
        |> Map.merge(%{id => 42, "force" => 77})

      stats = %Stats{skills: skills}
      result = mod.skill_improved(stats)

      for name <- sub_skills do
        refute Map.has_key?(result.skills, name), "#{inspect(mod)} did not delete #{name}"
      end

      assert Stats.skill(result, id) == 42
      assert Stats.skill(result, "force") == 77
    end
  end
end
