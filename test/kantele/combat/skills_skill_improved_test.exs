defmodule Kantele.Combat.SkillsSkillImprovedTest do
  use ExUnit.Case, async: true

  alias Kantele.Character.SkillUpgrade
  alias Kantele.Character.Stats
  alias Kantele.Combat.Skills
  alias Kantele.Combat.Skills.LinjiZhuang
  alias Kantele.Combat.Skills.Longxiang
  alias Kantele.Combat.Skills.TianmoJue
  alias Kantele.Combat.Skills.ZhengqiJue
  alias Kantele.Combat.Skills.YangyanShu
  alias Kantele.Combat.Skills.ZuoyouHubo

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

  # ---- linji-zhuang：30/60/90/120/150/180 分层文案（HIG） ----

  test "linji-zhuang skill_improved 播 30 级天地庄文案（HIG）" do
    stats = %Stats{skills: %{"linji-zhuang" => 30}}
    {_stats, notices} = LinjiZhuang.skill_improved(stats, %{})
    assert notices == ["\e[1;32m你已经把天地庄练成了！\e[0m\n"]
  end

  test "linji-zhuang skill_improved 播 180 级幽冥庄文案（HIG）" do
    stats = %Stats{skills: %{"linji-zhuang" => 180}}
    {_stats, notices} = LinjiZhuang.skill_improved(stats, %{})
    assert notices == ["\e[1;32m你已经把幽冥庄练成了！\e[0m\n"]
  end

  test "linji-zhuang skill_improved 非分层级不产生文案" do
    stats = %Stats{skills: %{"linji-zhuang" => 31}}
    {_stats, notices} = LinjiZhuang.skill_improved(stats, %{})
    assert notices == []
  end

  # ---- longxiang：每级提示，30 的倍数炼成层，其余增进一层（HIY/HIR） ----

  test "longxiang skill_improved 30 级炼成第二层（HIY）" do
    stats = %Stats{skills: %{"longxiang" => 30}}
    {_stats, notices} = Longxiang.skill_improved(stats, %{})
    assert notices == ["\e[1;33m你修炼成了第二层龙象般若功！\e[0m\n"]
  end

  test "longxiang skill_improved 31 级第二层又增进一层（HIR）" do
    stats = %Stats{skills: %{"longxiang" => 31}}
    {_stats, notices} = Longxiang.skill_improved(stats, %{})
    assert notices == ["\e[1;31m你的第二层龙象般若功又增进了一层。\e[0m\n"]
  end

  # ---- tianmo-jue：杀戮欲望文案（HIR）+ shen -= sklv^2 ----

  test "tianmo-jue skill_improved shen 减 sklv 的平方并播文案" do
    stats = %Stats{skills: %{"tianmo-jue" => 5}, shen: 100}
    {result, notices} = TianmoJue.skill_improved(stats, %{})
    assert result.shen == 75
    assert notices == ["\e[1;31m你感觉自己内心充满了杀戮的欲望！\e[0m\n"]
  end

  # ---- zhengqi-jue：侠义之气文案（HIR）+ shen += sklv^2 ----

  test "zhengqi-jue skill_improved shen 加 sklv 的平方并播文案" do
    stats = %Stats{skills: %{"zhengqi-jue" => 5}, shen: 100}
    {result, notices} = ZhengqiJue.skill_improved(stats, %{})
    assert result.shen == 125
    assert notices == ["\e[1;31m你心里鼓荡着一股侠义之气！\e[0m\n"]
  end

  # ---- yangyan-shu：10 级倍数 per<30 时 per+1（HIG），其余 HIM ----

  test "yangyan-shu skill_improved 10 级且 per<30 时 per+1 并播爆表文案" do
    stats = %Stats{skills: %{"yangyan-shu" => 10}, per: 20}
    {result, notices} = YangyanShu.skill_improved(stats, %{})
    assert result.per == 21
    assert notices == ["\e[1;32m你感觉自己的颜值要爆表了。\e[0m\n"]
  end

  test "yangyan-shu skill_improved 10 级且 per>=30 时 per 不变仍播爆表文案" do
    stats = %Stats{skills: %{"yangyan-shu" => 10}, per: 30}
    {result, notices} = YangyanShu.skill_improved(stats, %{})
    assert result.per == 30
    assert notices == ["\e[1;32m你感觉自己的颜值要爆表了。\e[0m\n"]
  end

  test "yangyan-shu skill_improved 非 10 级倍数播提升文案且 per 不变" do
    stats = %Stats{skills: %{"yangyan-shu" => 11}, per: 20}
    {result, notices} = YangyanShu.skill_improved(stats, %{})
    assert result.per == 20
    assert notices == ["\e[1;35m你用心学习养颜术，感觉自己的颜值有所提升。\e[0m\n"]
  end

  # ---- zuoyou-hubo：layer=0 潜心领悟，30 的倍数领悟第 N 层，其余加深了解（HIM） ----

  test "zuoyou-hubo skill_improved layer 0 播潜心领悟文案" do
    stats = %Stats{skills: %{"zuoyou-hubo" => 5}}
    {_stats, notices} = ZuoyouHubo.skill_improved(stats, %{})
    assert notices == ["\e[1;35m你潜心领悟左右互博，若有所悟。\e[0m\n"]
  end

  test "zuoyou-hubo skill_improved 30 级领悟第一层境界文案" do
    stats = %Stats{skills: %{"zuoyou-hubo" => 30}}
    {_stats, notices} = ZuoyouHubo.skill_improved(stats, %{})
    assert notices == ["\e[1;35m你领悟了第一层境界的左右互博的奥妙。\e[0m\n"]
  end

  test "zuoyou-hubo skill_improved 31 级对第一层境界加深了解文案" do
    stats = %Stats{skills: %{"zuoyou-hubo" => 31}}
    {_stats, notices} = ZuoyouHubo.skill_improved(stats, %{})
    assert notices == ["\e[1;35m你对第一层境界的左右互博又加深了一点了解。\e[0m\n"]
  end

  # ---- SkillUpgrade.improve/2 把 skill_improved/2 文案侧载到 skill_notices ----

  test "SkillUpgrade.improve/2 侧载 tianmo-jue 升级文案到 skill_notices" do
    stats = %Stats{skills: %{"tianmo-jue" => 5}, shen: 100}
    {result, improved?} = SkillUpgrade.improve(stats, "tianmo-jue")
    assert improved?
    {cleared, notices} = Stats.take_notices(result)
    assert notices == ["\e[1;31m你感觉自己内心充满了杀戮的欲望！\e[0m\n"]
    # 取走后 skill_notices 已清空（取自已清空的 stats 再次取走应为空）
    {_stats2, notices2} = Stats.take_notices(cleared)
    assert notices2 == []
  end
end
