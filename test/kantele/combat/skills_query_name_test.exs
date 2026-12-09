defmodule Kantele.Combat.SkillsQueryNameTest do
  use ExUnit.Case, async: true

  alias Kantele.Combat.Skill

  @cases [
    {Kantele.Combat.Skills.BaguaDao, "削耳撩腮", "极意"},
    {Kantele.Combat.Skills.BaxianJian, "拨云见日", "铁拐李葫芦系腰"},
    {Kantele.Combat.Skills.BoyunSuowu, "迷云幽雾", "漫天云雾"},
    {Kantele.Combat.Skills.CaiyanGong, "乳燕归巢", "燕落长空"},
    {Kantele.Combat.Skills.CanghongBifa, "泣字诀", "苍字诀"},
    {Kantele.Combat.Skills.ChanhunSuo, "虐目", "收魂"},
    {Kantele.Combat.Skills.ChousuiZhang, nil, "极意"},
    {Kantele.Combat.Skills.ChuangwangDao, "沙场点兵", "气破金汤"},
    {Kantele.Combat.Skills.ChuanxinZhang, "破山刀", "撩阴掌"},
    {Kantele.Combat.Skills.DachengFosuo, nil, "佛坐莲花"},
    {Kantele.Combat.Skills.DaliChu, "天神降世", "轰顶"},
    {Kantele.Combat.Skills.DamoJian, "万事随缘往", "禅心顿自明"},
    {Kantele.Combat.Skills.DandingDao, "沙鸥掠波", "青龙出水"},
    {Kantele.Combat.Skills.EmeiJian, "飞燕入林", "伊人消魂"},
    {Kantele.Combat.Skills.FanliangyiDao, "混沌一破", "万劫不复"},
    {Kantele.Combat.Skills.FeifengWhip, nil, "龙凤呈祥"},
    {Kantele.Combat.Skills.FengleiPanfa, "秋风起夕", "九天雷动"},
    {Kantele.Combat.Skills.FengyunShou, "风满长空", "地老天荒"},
    {Kantele.Combat.Skills.FumoJian, "穿云势", "龙吞势"},
    {Kantele.Combat.Skills.FumoZhang, nil, "极意"},
    {Kantele.Combat.Skills.HanmeiJian, "踏雪寻梅", "梅花三弄"},
    {Kantele.Combat.Skills.HanwangQingdao, "青刀现影", "千军万马"},
    {Kantele.Combat.Skills.HexingBifa, "飞鸿展翅", "金羽飞箭"},
    {Kantele.Combat.Skills.HongyeDaofa, "冬去春来", "日月交辉"},
    {Kantele.Combat.Skills.HuifengJian, "清风袭月", "极意"},
    {Kantele.Combat.Skills.HujiaDaofa, "推波助澜", "极意"},
    {Kantele.Combat.Skills.HuoyanDao, "钻木取火", "极意"},
    {Kantele.Combat.Skills.JiandunZhusuo, "缚虎诀", "擒龙诀"},
    {Kantele.Combat.Skills.JidianJian, "风平浪静", "风流云散"},
    {Kantele.Combat.Skills.JingangQuan, "莲花座", "如来笑"},
    {Kantele.Combat.Skills.JingangZhi, "降龙伏虎", "无色无相"},
    {Kantele.Combat.Skills.JingyueBifa, "惊空式", "天灵式"},
    {Kantele.Combat.Skills.KongmingQuan, nil, nil},
    {Kantele.Combat.Skills.KuimangDao, "蝰蛇翻身", "蝰蟒暴伸"},
    {Kantele.Combat.Skills.LiuheDao, "展刀诀", "六势合一"},
    {Kantele.Combat.Skills.LongchengShendao, "冬去春来", "日月交辉"},
    {Kantele.Combat.Skills.LuohanGun, "罗汉问路", "苍龙归海"},
    {Kantele.Combat.Skills.LuoyingShenjian, "落英缤纷", "落花无意"},
    {Kantele.Combat.Skills.MiaojiaJian, "苏秦背剑", "极意"},
    {Kantele.Combat.Skills.MingwangJian, "不动", "花雨漫天"},
    {Kantele.Combat.Skills.NianhuaZhi, "瓶花落砚", "佛祖拈花"},
    {Kantele.Combat.Skills.PanlongSuo, "破元势", "盘龙势"},
    {Kantele.Combat.Skills.PichenJian, "碧漾剑", "辟尘剑"},
    {Kantele.Combat.Skills.QiankunJian, "太阳剑", "极意"},
    {Kantele.Combat.Skills.QianyeShou, "南海礼佛", "觉后空空"},
    {Kantele.Combat.Skills.QingyunBian, "掩日", "掩日"},
    {Kantele.Combat.Skills.QiufengChenfa, "秋风拂叶", "竹影扫阶"},
    {Kantele.Combat.Skills.QixianWuxingjian, "弦外有音", "星河气旋"},
    {Kantele.Combat.Skills.QixingJian, "星辰满天", "剑转七星"},
    {Kantele.Combat.Skills.QuanzhenJian, "探海屠龙", "极意"},
    {Kantele.Combat.Skills.RiyueBian, "裂石式", "佛法无边"},
    {Kantele.Combat.Skills.RiyueLun, "破竹势", "极意"},
    {Kantele.Combat.Skills.RuanhongZhusuo, nil, "极意"},
    {Kantele.Combat.Skills.SanwuShou, "无孔不入", "极意"},
    {Kantele.Combat.Skills.SunFinger, "晓天初阳", "三阳开泰"},
    {Kantele.Combat.Skills.SuqinBeijian, "礼贤下士", "五岳为轻"},
    {Kantele.Combat.Skills.TanzhiShentong, :random, :random},
    {Kantele.Combat.Skills.WudangJian, "飞燕入林", "反身朝阳"},
    {Kantele.Combat.Skills.WushenJian, nil, "极意"},
    {Kantele.Combat.Skills.YiyangZhi, "晓天初阳", "极意"},
    {Kantele.Combat.Skills.YunheJian, "百鹤鸣晓", "鹤舞十二天"},
  ]

  @batch64_cases [
    {Kantele.Combat.Skills.BaibianDaxue, "指点江山", "奇采迭出"},
    {Kantele.Combat.Skills.ChuanyueJian, "月挂长空", "皓月穿空"},
    {Kantele.Combat.Skills.DuanyunFu, "开天辟地", "一斧断云"},
    {Kantele.Combat.Skills.FurongJian, "芙蓉花开", "芙蓉出水"},
    {Kantele.Combat.Skills.HenshanJian, nil, "岁岁青苍"},
    {Kantele.Combat.Skills.Houquan, "横空出世", "落地摘星"},
    {Kantele.Combat.Skills.JiuquJian, "千沟万壑", "神风式"},
    {Kantele.Combat.Skills.LongxingJian, "狄青降龙", "狄青降龙"},
    {Kantele.Combat.Skills.LuoyunDao, "万里乌云", "力劈群山"},
    {Kantele.Combat.Skills.MizongHouquan, "仙猴摘桃", "落地摘星"},
    {Kantele.Combat.Skills.PangenCuojiefu, "开天辟地", "一斧断云"},
    {Kantele.Combat.Skills.PoguangDao, "破空式", "狂风式"},
    {Kantele.Combat.Skills.Sougu, "推爪式", "千爪式"},
    {Kantele.Combat.Skills.TiangangZhi, "浪起湖心", "泰山压顶"}
  ]

  @jinshe_names ["金光蛇影", "蛇影万道", "雪地飞蛇", "金蛇吞信", "金蛇狂舞", "灵蛇电闪", "蛇困愁城",
                 "金蛇化龙", "极意"]
  @lingshe_names ["灵蛇出洞", "摇头摆尾", "灵蛇下涧", "灵蛇挺身", "蛇游蟒走", "蛇缠左右", "巨蟒下山"]
  @sanhua_names ["春深芳草尽", "夏闲独兰馨", "秋酣菊霜清", "冬卧听梅吟"]

  @no_skill_name_modules [
    Kantele.Combat.Skills.ChonglingJian,
    Kantele.Combat.Skills.GuanchongSword,
    Kantele.Combat.Skills.HuashanSword,
    Kantele.Combat.Skills.LiumaiShenjian,
    Kantele.Combat.Skills.ShangyangSword,
    Kantele.Combat.Skills.ShaochongSword,
    Kantele.Combat.Skills.ShaoshangSword,
    Kantele.Combat.Skills.ShaozeSword,
    Kantele.Combat.Skills.SixFinger,
    Kantele.Combat.Skills.ZhongchongSword
  ]

  @tanzhi_names ["划天裂地", "我心悠悠", "千夫所指", "弹指人生", "笑指天南", "擎天一指", "极意"]

  test "shared helpers mirror LPC query_skill_name table semantics" do
    table = [
      %{"lvl" => 0, "skill_name" => "第一式"},
      %{"lvl" => 100, "skill_name" => "第二式"}
    ]

    assert Skill.skill_name_from(table, 0) == "第一式"
    assert Skill.skill_name_from(table, 99) == "第一式"
    assert Skill.skill_name_from(table, 100) == "第二式"
    assert Skill.skill_name_from(table, 999) == "第二式"
    assert Skill.skill_name_from([], 100) == nil
  end

  test "61 newly covered skills expose query_skill_name/1 with LPC low/high results" do
    for {mod, low, high} <- @cases do
      assert function_exported?(mod, :query_skill_name, 1), "#{inspect(mod)}"
      if low == :random do
        assert mod.query_skill_name(0) in @tanzhi_names
      else
        assert mod.query_skill_name(0) == low, "#{inspect(mod)} low"
        assert mod.query_skill_name(9999) == high, "#{inspect(mod)} high"
      end
    end
  end

  test "batch 64 closes the remaining 14 table-backed query_skill_name gaps" do
    for {mod, low, high} <- @batch64_cases do
      assert function_exported?(mod, :query_skill_name, 1), "#{inspect(mod)}"
      assert mod.query_skill_name(0) == low, "#{inspect(mod)} low"
      assert mod.query_skill_name(9999) == high, "#{inspect(mod)} high"
    end
  end

  test "batch 64 random-name skills preserve LPC random action tables" do
    assert Kantele.Combat.Skills.JinsheJian.query_skill_name(0) in @jinshe_names
    assert Kantele.Combat.Skills.JinsheJian.query_skill_name(9999) in @jinshe_names
    assert Kantele.Combat.Skills.LingsheZhangfa.query_skill_name(0) in @lingshe_names
    assert Kantele.Combat.Skills.LingsheZhangfa.query_skill_name(9999) in @lingshe_names
    assert Kantele.Combat.Skills.SanhuaZhang.query_skill_name(0) in @sanhua_names
    assert Kantele.Combat.Skills.SanhuaZhang.query_skill_name(9999) in @sanhua_names
  end

  test "LPC tables with name but no skill_name return nil" do
    for mod <- @no_skill_name_modules do
      assert function_exported?(mod, :query_skill_name, 1), "#{inspect(mod)}"
      assert mod.query_skill_name(0) == nil, "#{inspect(mod)} low"
      assert mod.query_skill_name(9999) == nil, "#{inspect(mod)} high"
    end
  end
end
