defmodule Kantele.Combat.SkillCombos do
  @moduledoc """
  拳术组合白名单（LPC `valid_combine` 的移植）。

  数据源：`C:\\files\\git\\mud\\kungfu\\skill\\*.c` 中全部活跃
  `int valid_combine(string combo)` 定义；先剥 C 注释再提取，
  共 **91** 个技能、**103** 条有向许可关系。

  LPC 语义：`SKILL_D(skill)->valid_combine(other)` 判定两种特殊拳术能否
  组合预备（`cmds/skill/prepare.c`）。键为技能 id（连字符，与
  `Kantele.Combat.Skills.@static` 一致），值为允许与之组合的技能 id 列表。

  按 LPC 语义保持**方向性**，不自动补全反向关系；对称组合在 LPC 两侧各自声明。
  """

  @combos %{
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

  @doc "返回全部组合表（skill_id -> [允许组合的 skill_id]）。"
  def all, do: @combos

  @doc "某技能声明的可组合技能列表；未定义 valid_combine 的技能返回 `[]`。"
  def for(skill_id) when is_binary(skill_id), do: Map.get(@combos, skill_id, [])

  @doc "LPC `SKILL_D(skill)->valid_combine(other)` 等价判定（有方向）。"
  def valid_combine?(skill, other) when is_binary(skill) and is_binary(other),
    do: other in Map.get(@combos, skill, [])

  @doc "技能数（声明 valid_combine 的技能数量）。"
  def size, do: map_size(@combos)

  @doc "组合关系总数（所有允许方向的条目之和）。"
  def pair_count, do: Enum.reduce(@combos, 0, fn {_k, v}, acc -> acc + length(v) end)
end
