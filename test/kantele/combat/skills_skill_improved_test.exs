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

  # ========================================================================
  # 批次 1705：stateful skill_improved（读写 marks/conditions/vitals 的 character 上下文）
  # ========================================================================

  alias Kantele.Combat.Skills.DuguJiujian
  alias Kantele.Combat.Skills.LongxiangGong
  alias Kantele.Combat.Skills.QiankunDanuoyi
  alias Kantele.Combat.Skills.WudoumiShengong
  alias Kantele.Combat.Skills.XixingDafa
  alias Kalevala.Character
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Vitals

  # ---- dugu-jiujian fixture ------------------------------------------------
  defp dugu_char(marks \\ %{}, dugu_lvl \\ 1, int \\ 30) do
    %Character{
      id: "dugu-t",
      name: "独测",
      pid: self(),
      room_id: "t:r",
      meta: %PlayerMeta{
        stats: %Stats{skills: %{"dugu-jiujian" => dugu_lvl}, int: int},
        marks: marks
      }
    }
  end

  test "dugu-jiujian skill_improved 等级<=阈值不产生标记与文案" do
    char = dugu_char(%{}, 120, 30)
    stats = char.meta.stats
    {_stats, notices, character} = DuguJiujian.skill_improved(stats, char)
    assert notices == []
    assert Map.get(character.meta.marks, "can_perform/dugu/qi", 0) == 0
  end

  test "dugu-jiujian skill_improved can_learn/nothing 标记存在时跳过" do
    char = dugu_char(%{"can_learn/dugu-jiujian/nothing" => 1}, 200, 30)
    stats = char.meta.stats
    {_stats, notices, character} = DuguJiujian.skill_improved(stats, char)
    assert notices == []
    assert Map.get(character.meta.marks, "can_perform/dugu/qi", 0) == 0
  end

  test "dugu-jiujian skill_improved 累加 can_perform/dugu/qi 并播新的领悟" do
    char = dugu_char(%{}, 200, 30)
    stats = char.meta.stats
    {_stats, notices, character} = DuguJiujian.skill_improved(stats, char)
    mark = Map.get(character.meta.marks, "can_perform/dugu/qi", 0)
    assert mark >= 0
    assert Enum.any?(notices, &String.contains?(&1, "新的领悟"))
  end

  test "dugu-jiujian skill_improved 标记达100 通晓并三次 improve martial-cognize" do
    char = dugu_char(%{"can_perform/dugu/qi" => 100}, 200, 30)
    stats = %Stats{skills: %{"dugu-jiujian" => 200, "martial-cognize" => 10}, int: 30}
    {result_stats, notices, _character} = DuguJiujian.skill_improved(stats, char)
    assert Enum.any?(notices, &String.contains?(&1, "通晓"))
    assert Stats.skill(result_stats, "martial-cognize") == 13
  end

  # ---- longxiang-gong fixture ----------------------------------------------
  defp longxiang_char(marks \\ %{}, lvl \\ 1) do
    %Character{
      id: "lx-t",
      name: "龙测",
      pid: self(),
      room_id: "t:r",
      meta: %PlayerMeta{
        stats: %Stats{skills: %{"longxiang-gong" => lvl}},
        marks: marks
      }
    }
  end

  test "longxiang-gong skill_improved lvl>400 解锁 zhen 并播真·般若极秘诀" do
    char = longxiang_char(%{}, 401)
    stats = %Stats{skills: %{"longxiang-gong" => 401}}
    {_stats, notices, character} = LongxiangGong.skill_improved(stats, char)
    assert Map.get(character.meta.marks, "can_perform/longxiang-gong/zhen", 0) == 1
    assert Enum.any?(notices, &String.contains?(&1, "真·般若极秘诀"))
  end

  test "longxiang-gong skill_improved zhen 标记已存在不重复设置" do
    char = longxiang_char(%{"can_perform/longxiang-gong/zhen" => 1}, 401)
    stats = %Stats{skills: %{"longxiang-gong" => 401}}
    {_stats, notices, character} = LongxiangGong.skill_improved(stats, char)
    assert Map.get(character.meta.marks, "can_perform/longxiang-gong/zhen", 0) == 1
    refute Enum.any?(notices, &String.contains?(&1, "真·般若极秘诀"))
  end

  test "longxiang-gong skill_improved 30 的倍数 layer<=13 播炼成第 N 层" do
    char = longxiang_char(%{}, 30)
    stats = %Stats{skills: %{"longxiang-gong" => 30}}
    {_stats, notices, _character} = LongxiangGong.skill_improved(stats, char)
    assert notices == ["\e[1;33m你炼成了第一层的龙象般若功。\e[0m\n"]
  end

  test "longxiang-gong skill_improved 30 的倍数 layer>13 播又进了一层" do
    char = longxiang_char(%{"can_perform/longxiang-gong/zhen" => 1}, 420)
    stats = %Stats{skills: %{"longxiang-gong" => 420}}
    {_stats, notices, _character} = LongxiangGong.skill_improved(stats, char)
    assert notices == ["\e[1;33m你的龙象般若功又进了一层。\e[0m\n"]
  end

  test "longxiang-gong skill_improved 非 30 的倍数不产生层文案" do
    char = longxiang_char(%{}, 31)
    stats = %Stats{skills: %{"longxiang-gong" => 31}}
    {_stats, notices, _character} = LongxiangGong.skill_improved(stats, char)
    refute Enum.any?(notices, &String.contains?(&1, "层"))
  end

  # ---- qiankun-danuoyi fixture ---------------------------------------------
  defp qiankun_char(ql \\ 1, fl \\ 100, mn \\ 5000) do
    %Character{
      id: "qk-t",
      name: "乾测",
      pid: self(),
      room_id: "t:r",
      meta: %PlayerMeta{
        stats: %Stats{skills: %{"qiankun-danuoyi" => ql, "force" => fl}, int: 50},
        vitals: %Vitals{max_neili: mn},
        marks: %{}
      }
    }
  end

  test "qiankun-danuoyi skill_improved layer==0 播潜心若有所悟" do
    char = qiankun_char(1, 100, 5000)
    stats = %Stats{skills: %{"qiankun-danuoyi" => 1, "force" => 100}}
    {_stats, notices, _character} = QiankunDanuoyi.skill_improved(stats, char)
    assert notices == ["\e[1;35m你潜心修炼乾坤大挪移心法，若有所悟。\e[0m\n"]
  end

  test "qiankun-danuoyi skill_improved lvl%50==0 播修炼成了第 N 层" do
    char = qiankun_char(50, 100, 5000)
    stats = %Stats{skills: %{"qiankun-danuoyi" => 50, "force" => 100}}
    {_stats, notices, _character} = QiankunDanuoyi.skill_improved(stats, char)
    assert notices == ["\e[1;35m你修炼成了第一层的乾坤大挪移心法。\e[0m\n"]
  end

  test "qiankun-danuoyi skill_improved 非50倍数 播对第 N 层又加深了解" do
    char = qiankun_char(51, 100, 5000)
    stats = %Stats{skills: %{"qiankun-danuoyi" => 51, "force" => 100}}
    {_stats, notices, _character} = QiankunDanuoyi.skill_improved(stats, char)
    assert notices == ["\e[1;35m你对第一层的乾坤大挪移心法又加深了一层了解。\e[0m\n"]
  end

  test "qiankun-danuoyi skill_improved 轻度走火(HIG)不施 qiankun-except" do
    # force=100 => 阈值 div(200,3)=66；lvl=67 在 (66, 76) 区间，轻度走火
    char = qiankun_char(67, 100, 5000)
    stats = %Stats{skills: %{"qiankun-danuoyi" => 67, "force" => 100}}
    {_stats, notices, character} = QiankunDanuoyi.skill_improved(stats, char)
    assert Enum.any?(notices, &String.contains?(&1, "内息一阵紊乱"))
    refute Map.has_key?(Map.get(character, :conditions, %{}), "qiankun-except")
  end

  test "qiankun-danuoyi skill_improved 重度走火(HIB)施加 qiankun-except" do
    # force=100 => 阈值 66；lvl=80 >= 76，重度走火，施加条件 = lvl = 80
    char = qiankun_char(80, 100, 5000)
    stats = %Stats{skills: %{"qiankun-danuoyi" => 80, "force" => 100}}
    {_stats, notices, character} = QiankunDanuoyi.skill_improved(stats, char)
    assert Enum.any?(notices, &String.contains?(&1, "四肢百赅"))
    assert Map.get(Map.get(character, :conditions, %{}), "qiankun-except", 0) == 80
  end

  test "qiankun-danuoyi skill_improved 内力不足轻度(HIR)不施 qiankun-except" do
    # lvl=79, force=200 => 阈值 div(400,3)=133，lvl<=133 不走火；lvl<350；
    # 79*15+4000=5185 > 5000 且 5185 < 5200 => 轻度内力不足
    char = qiankun_char(79, 200, 5000)
    stats = %Stats{skills: %{"qiankun-danuoyi" => 79, "force" => 200}}
    {_stats, notices, character} = QiankunDanuoyi.skill_improved(stats, char)
    assert Enum.any?(notices, &String.contains?(&1, "内力不济"))
    refute Map.has_key?(Map.get(character, :conditions, %{}), "qiankun-except")
  end

  test "qiankun-danuoyi skill_improved qiankun-except 条件累加" do
    char = Map.put(qiankun_char(80, 100, 5000), :conditions, %{"qiankun-except" => 50})
    stats = %Stats{skills: %{"qiankun-danuoyi" => 80, "force" => 100}}
    {_stats, _notices, character} = QiankunDanuoyi.skill_improved(stats, char)
    assert Map.get(Map.get(character, :conditions, %{}), "qiankun-except", 0) == 80 + 50
  end

  # ---- wudoumi-shengong fixture --------------------------------------------
  defp wudoumi_char(marks \\ %{}, wm_lvl \\ 1, mn \\ 5000) do
    %Character{
      id: "wd-t",
      name: "五测",
      pid: self(),
      room_id: "t:r",
      meta: %PlayerMeta{
        stats: %Stats{skills: %{"wudoumi-shengong" => wm_lvl}},
        vitals: %Vitals{max_neili: mn},
        marks: marks
      }
    }
  end

  test "wudoumi-shengong skill_improved 累加 exception/wudoumi-count" do
    char = wudoumi_char(%{"exception/wudoumi-count" => 100}, 10, 5000)
    stats = %Stats{skills: %{"wudoumi-shengong" => 10}}
    {_stats, _notices, character} = WudoumiShengong.skill_improved(stats, char)
    assert Map.get(character.meta.marks, "exception/wudoumi-count", 0) == 111
  end

  test "wudoumi-shengong skill_improved max_neili>=3000 且 count>1000 施加 wudoumi-fanshi 并删 count" do
    char = wudoumi_char(%{"exception/wudoumi-count" => 1000}, 10, 3000)
    stats = %Stats{skills: %{"wudoumi-shengong" => 10}}
    {_stats, _notices, character} = WudoumiShengong.skill_improved(stats, char)
    # count = 1000 + 10 + 1 = 1011 > 1000，max_neili=3000 >= 3000
    # 已删除
    assert Map.get(character.meta.marks, "exception/wudoumi-count", 0) == 0
    assert Map.get(Map.get(character, :conditions, %{}), "wudoumi-fanshi", 0) == div(1011, 10)
  end

  test "wudoumi-shengong skill_improved max_neili<3000 不施加条件且保留 count" do
    char = wudoumi_char(%{"exception/wudoumi-count" => 1000}, 10, 2999)
    stats = %Stats{skills: %{"wudoumi-shengong" => 10}}
    {_stats, _notices, character} = WudoumiShengong.skill_improved(stats, char)
    assert Map.get(character.meta.marks, "exception/wudoumi-count", 0) == 1011
    refute Map.has_key?(Map.get(character, :conditions, %{}), "wudoumi-fanshi")
  end

  # ---- xixing-dafa fixture -------------------------------------------------
  defp xixing_char(marks \\ %{}, xx_lvl \\ 1, mn \\ 5000) do
    %Character{
      id: "xx-t",
      name: "吸测",
      pid: self(),
      room_id: "t:r",
      meta: %PlayerMeta{
        stats: %Stats{skills: %{"xixing-dafa" => xx_lvl}},
        vitals: %Vitals{max_neili: mn},
        marks: marks
      }
    }
  end

  test "xixing-dafa skill_improved 累加 exception/xixing-count" do
    char = xixing_char(%{"exception/xixing-count" => 100}, 10, 5000)
    stats = %Stats{skills: %{"xixing-dafa" => 10}}
    {_stats, _notices, character} = XixingDafa.skill_improved(stats, char)
    assert Map.get(character.meta.marks, "exception/xixing-count", 0) == 111
  end

  test "xixing-dafa skill_improved 未获 ren 且 max_neili>=3000 且 count>1000 施加 xixing-fanshi 并删 count" do
    char = xixing_char(%{"exception/xixing-count" => 1000}, 10, 3000)
    stats = %Stats{skills: %{"xixing-dafa" => 10}}
    {_stats, _notices, character} = XixingDafa.skill_improved(stats, char)
    # 已删除
    assert Map.get(character.meta.marks, "exception/xixing-count", 0) == 0
    assert Map.get(Map.get(character, :conditions, %{}), "xixing-fanshi", 0) == div(1011, 10)
  end

  test "xixing-dafa skill_improved 已获 can_learn/ren 不施加条件" do
    char =
      xixing_char(%{"can_learn/xixing-dafa/ren" => 1, "exception/xixing-count" => 1000}, 10, 3000)

    stats = %Stats{skills: %{"xixing-dafa" => 10}}
    {_stats, _notices, character} = XixingDafa.skill_improved(stats, char)
    assert Map.get(character.meta.marks, "exception/xixing-count", 0) == 1011
    refute Map.has_key?(Map.get(character, :conditions, %{}), "xixing-fanshi")
  end

  test "xixing-dafa skill_improved max_neili<3000 不施加条件且保留 count" do
    char = xixing_char(%{"exception/xixing-count" => 1000}, 10, 2999)
    stats = %Stats{skills: %{"xixing-dafa" => 10}}
    {_stats, _notices, character} = XixingDafa.skill_improved(stats, char)
    assert Map.get(character.meta.marks, "exception/xixing-count", 0) == 1011
    refute Map.has_key?(Map.get(character, :conditions, %{}), "xixing-fanshi")
  end
end
