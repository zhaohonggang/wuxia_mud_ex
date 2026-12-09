defmodule Kantele.Combat.SkillCombosTest do
  use ExUnit.Case, async: true

  alias Kantele.Combat.SkillCombos

  # 逐项来自 LPC kungfu/skill/*.c 的活跃 valid_combine；先剥 C 注释后提取。
  @expected %{
    "bagua-quan" => ["bagua-zhang"],
    "bagua-zhang" => ["bagua-quan"],
    "banruo-zhang" => ["yizhi-chan"],
    "biluo-zhang" => ["henshan-quan"],
    "chongtian-zhang" => ["panlong-zhao"],
    "chongyang-shenzhang" => ["zhongnan-zhi"],
    "chousui-zhang" => ["sanyin-wugongzhao"],
    "chuanxin-zhang" => ["tiexian-quan"],
    "chuncan-zhang" => ["hujia-quan"],
    "cuixin-zhang" => ["jiuyin-baiguzhao"],
    "dashou-yin" => ["yujiamu-quan", "huoyan-dao"],
    "dulong-shenzhua" => ["xuanming-zhang"],
    "dusha-zhang" => ["lansha-shou"],
    "feihua-zhang" => ["piaofeng-quan"],
    "fengyun-shou" => ["yingzhua-gong"],
    "fireice-strike" => ["meinv-quan"],
    "haotian-zhang" => ["qixing-shou"],
    "henshan-quan" => ["biluo-zhang"],
    "huagu-mianzhang" => ["shenlong-bashi"],
    "huashan-quan" => ["huashan-zhang"],
    "huashan-quanfa" => ["huashan-zhangfa"],
    "huashan-zhang" => ["huashan-quan"],
    "huashan-zhangfa" => ["huashan-quanfa"],
    "hujia-quan" => ["chuncan-zhang"],
    "hunyuan-zhang" => ["poyu-quan"],
    "huoyan-dao" => ["dashou-yin", "yujiamu-quan"],
    "jieshou-jiushi" => ["jinding-zhang", "tiangang-zhi"],
    "jinding-zhang" => ["tiangang-zhi", "jieshou-jiushi"],
    "jingang-zhi" => ["xumishan-zhang"],
    "jinyu-quan" => ["wuluo-zhang"],
    "jiuyin-baiguzhao" => ["cuixin-zhang"],
    "jueming-tui" => ["tongchui-zhang"],
    "kunlun-zhang" => ["zhentian-quan", "sanyin-shou"],
    "lanhua-shou" => ["luoying-shenzhang"],
    "lansha-shou" => ["dusha-zhang"],
    "lingshe-quan" => ["shedu-qiqiao"],
    "lingxiao-quan" => ["piaoxu-zhang"],
    "liuyang-zhang" => ["zhemei-shou"],
    "longzhua-gong" => ["qianye-shou"],
    "luohan-quan" => ["qinna-shibada"],
    "luoying-shenzhang" => ["lanhua-shou"],
    "nianhua-zhi" => ["sanhua-zhang"],
    "paiyun-shou" => ["taiji-quan", "wudang-zhang"],
    "panlong-zhao" => ["chongtian-zhang"],
    "panyang-zhang" => ["qingyun-shou"],
    "piaofeng-quan" => ["feihua-zhang"],
    "piaoxu-zhang" => ["lingxiao-quan"],
    "pikong-zhang" => ["xuanfeng-tui"],
    "pili-quan" => ["feihua-zhang"],
    "pokong-quan" => ["guhong-zhang"],
    "pona-gong" => ["hunyuan-zhang"],
    "poyu-quan" => ["hunyuan-zhang"],
    "poyue-zhao" => ["zhenyu-quan"],
    "qianye-shou" => ["longzhua-gong"],
    "qingyun-shou" => ["panyang-zhang"],
    "qinna-shibada" => ["luohan-quan"],
    "qixing-shou" => ["haotian-zhang"],
    "sanhua-zhang" => ["nianhua-zhi"],
    "sanyin-shou" => ["kunlun-zhang", "zhentian-quan"],
    "sanyin-wugongzhao" => ["chousui-zhang"],
    "shedu-qiqiao" => ["lingshe-quan"],
    "shenlong-bashi" => ["huagu-mianzhang"],
    "shenzhang-bada" => ["wuxiang-zhi"],
    "songshan-quan" => ["songshan-zhang"],
    "songshan-zhang" => ["songshan-quan"],
    "taiji-quan" => ["wudang-zhang", "paiyun-shou"],
    "tianchan-zhang" => ["wusheng-zhao"],
    "tianchang-zhang" => ["hujia-quan"],
    "tiangang-zhi" => ["jinding-zhang", "jieshou-jiushi"],
    "tianluo-diwang" => ["meinv-quan"],
    "tiexian-quan" => ["chuanxin-zhang"],
    "tongchui-zhang" => ["jueming-tui"],
    "tougu-zhen" => ["yinfeng-dao"],
    "wudang-zhang" => ["taiji-quan", "paiyun-shou"],
    "wuluo-zhang" => ["jinyu-quan"],
    "wusheng-zhao" => ["tianchan-zhang"],
    "wuxiang-zhi" => ["shenzhang-bada"],
    "xuanfeng-leg" => ["luoying-shenzhang"],
    "xuanfeng-tui" => ["pikong-zhang"],
    "xuanming-zhang" => ["dulong-shenzhua"],
    "xumishan-zhang" => ["jingang-zhi"],
    "yinfeng-dao" => ["tougu-zhen"],
    "yingzhua-gong" => ["fengyun-shou"],
    "yizhi-chan" => ["banruo-zhang"],
    "yujiamu-quan" => ["dashou-yin", "huoyan-dao"],
    "yunlong-shou" => ["yunlong-zhua"],
    "yunlong-zhua" => ["yunlong-shou"],
    "zhemei-shou" => ["liuyang-zhang"],
    "zhentian-quan" => ["kunlun-zhang", "sanyin-shou"],
    "zhenyu-quan" => ["poyue-zhao"],
    "zhongnan-zhi" => ["chongyang-shenzhang"]
  }

  test "table matches every active LPC valid_combine declaration" do
    assert SkillCombos.all() == @expected
    assert SkillCombos.size() == 91
    assert SkillCombos.pair_count() == 103
  end

  test "valid_combine?/2 keeps LPC directionality" do
    assert SkillCombos.valid_combine?("pili-quan", "feihua-zhang")
    refute SkillCombos.valid_combine?("feihua-zhang", "pili-quan")

    assert SkillCombos.valid_combine?("taiji-quan", "wudang-zhang")
    assert SkillCombos.valid_combine?("wudang-zhang", "taiji-quan")

    assert SkillCombos.valid_combine?("yujiamu-quan", "huoyan-dao")
    refute SkillCombos.valid_combine?("yujiamu-quan", "taiji-quan")
    refute SkillCombos.valid_combine?("unknown-skill", "taiji-quan")
  end

  test "for/1 returns the declared list or empty" do
    assert SkillCombos.for("jinding-zhang") == ["tiangang-zhi", "jieshou-jiushi"]
    assert SkillCombos.for("unarmed") == []
  end
end
