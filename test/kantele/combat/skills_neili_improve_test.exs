defmodule Kantele.Combat.SkillsNeiliImproveTest do
  @moduledoc """
  `query_neili_improve/2`（LPC `query_neili_improve(object me)`）全量覆盖（B3 批次 51）

  LPC 72 门武学定义了该钩子，此前 Elixir 侧一处未实装，`NeiliLimit.improve/2`
  硬编码为 0 → 内力天花板永远不含该成长项。本测试锁定：

  1. 65 个纯公式技能在多个等级点上与 LPC 逐步整除结果一致；
  2. 7 个条件技能按 LPC 的分支顺序/门槛返回对应档位；
  3. `NeiliLimit.current/2` 与 `Vitals.recalculate_max_neili/3` 确实把角色
     上下文（sex 记录、门派）传给回调，而非只在 stats 上算。
  """

  use ExUnit.Case, async: true

  alias Kantele.Character.NeiliLimit
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Skills

  @simple [
      {Kantele.Combat.Skills.BahuangGong, "bahuang-gong", 15, 16},
      {Kantele.Combat.Skills.BeimingShengong, "beiming-shengong", 15, 22},
      {Kantele.Combat.Skills.BiboShengong, "bibo-shengong", 15, 15},
      {Kantele.Combat.Skills.BingxinJue, "bingxin-jue", 15, 18},
      {Kantele.Combat.Skills.BiyunXinfa, "biyun-xinfa", 19, 15},
      {Kantele.Combat.Skills.BlueseaForce, "bluesea-force", 20, 15},
      {Kantele.Combat.Skills.ChangshengJue, "changsheng-jue", 15, 22},
      {Kantele.Combat.Skills.DahaiWuliang, "dahai-wuliang", 15, 7},
      {Kantele.Combat.Skills.DianCanghai, "dian-canghai", 15, 18},
      {Kantele.Combat.Skills.EmeiJiuyang, "emei-jiuyang", 15, 15},
      {Kantele.Combat.Skills.FenxinJue, "fenxin-jue", 15, 10},
      {Kantele.Combat.Skills.FreezingForce, "freezing-force", 15, 18},
      {Kantele.Combat.Skills.FushangNeigong, "fushang-shengong", 15, 4},
      {Kantele.Combat.Skills.GuoshiXinfa, "guoshi-xinfa", 15, 2},
      {Kantele.Combat.Skills.Hamagong, "hamagong", 15, 20},
      {Kantele.Combat.Skills.HuagongDafa, "huagong-dafa", 15, 20},
      {Kantele.Combat.Skills.HuntianBaojian, "huntian-baojian", 15, 50},
      {Kantele.Combat.Skills.HuntianQigong, "huntian-qigong", 15, 9},
      {Kantele.Combat.Skills.JinChenxi, "jin-chenxi", 15, 20},
      {Kantele.Combat.Skills.JiuyangShengong, "jiuyang-shengong", 15, 25},
      {Kantele.Combat.Skills.JiuyinShengong, "jiuyin-shengong", 22, 15},
      {Kantele.Combat.Skills.KuihuaMogong, "kuihua-mogong", 18, 15},
      {Kantele.Combat.Skills.KuihuaXinfa, "kuihua-xinfa", 15, 10},
      {Kantele.Combat.Skills.KurongChangong, "kurong-changong", 15, 15},
      {Kantele.Combat.Skills.LengyueShengong, "lengyue-shengong", 15, 5},
      {Kantele.Combat.Skills.LiangyiShengong, "liangyi-shengong", 15, 14},
      {Kantele.Combat.Skills.Longxiang, "longxiang", 15, 18},
      {Kantele.Combat.Skills.LongxiangGong, "longxiang-gong", 15, 18},
      {Kantele.Combat.Skills.MiaojiaNeigong, "miaojia-neigong", 15, 4},
      {Kantele.Combat.Skills.NeiBagua, "nei-bagua", 15, 8},
      {Kantele.Combat.Skills.NeverDefeated, "never-defeated", 20, 15},
      {Kantele.Combat.Skills.SankuShengong, "sanku-shengong", 21, 15},
      {Kantele.Combat.Skills.ShaolinJiuyang, "shaolin-jiuyang", 15, 15},
      {Kantele.Combat.Skills.ShenghuoShengong, "shenghuo-shengong", 15, 16},
      {Kantele.Combat.Skills.ShennongXinjing, "shennong-xinjing", 15, 21},
      {Kantele.Combat.Skills.Shenzhaojing, "shenzhaojing", 15, 18},
      {Kantele.Combat.Skills.SurgeForce, "surge-force", 15, 19},
      {Kantele.Combat.Skills.TaijiShengong, "taiji-shengong", 15, 18},
      {Kantele.Combat.Skills.TaixuanGong, "taixuan-gong", 20, 15},
      {Kantele.Combat.Skills.TianchiNeigong, "tianchi-neigong", 15, 6},
      {Kantele.Combat.Skills.TianhuanShenjue, "tianhuan-shenjue", 15, 8},
      {Kantele.Combat.Skills.TianleiShengong, "tianlei-shengong", 15, 10},
      {Kantele.Combat.Skills.WudangJiuyang, "wudang-jiuyang", 15, 15},
      {Kantele.Combat.Skills.WudoumiShengong, "wudoumi-shengong", 15, 10},
      {Kantele.Combat.Skills.WuwangShengong, "wuwang-shengong", 15, 12},
      {Kantele.Combat.Skills.Xiaowuxiang, "xiaowuxiang", 15, 14},
      {Kantele.Combat.Skills.XiuluoYinshagong, "xiuluo-yinshagong", 15, 10},
      {Kantele.Combat.Skills.XixingDafa, "xixing-dafa", 15, 20},
      {Kantele.Combat.Skills.XixingXiaofa, "xixing-xiaofa", 15, 2},
      {Kantele.Combat.Skills.XiyangNeigong, "xiyang-shengong", 15, 4},
      {Kantele.Combat.Skills.XuanmenNeigong, "xuanmen-neigong", 15, 8},
      {Kantele.Combat.Skills.XuanmingShengong, "xuanming-shengong", 15, 16},
      {Kantele.Combat.Skills.XuantianShengong, "xuantian-shengong", 15, 10},
      {Kantele.Combat.Skills.XuantianWujigong, "xuantian-wujigong", 15, 12},
      {Kantele.Combat.Skills.XueQiongcang, "xue-qiongcang", 15, 20},
      {Kantele.Combat.Skills.XuedaoDafa, "xuedao-dafa", 15, 15},
      {Kantele.Combat.Skills.XuehaiMogong, "xuehai-mogong", 15, 13},
      {Kantele.Combat.Skills.YijinDuangu, "yijin-duangu", 15, 18},
      {Kantele.Combat.Skills.Yijinjing, "yijinjing", 15, 21},
      {Kantele.Combat.Skills.Yujiashu, "yujiashu", 15, 18},
      {Kantele.Combat.Skills.YunvXinfa, "yunv-xinjing", 15, 16},
      {Kantele.Combat.Skills.YunvXinjing, "yunv-xinjing", 15, 16},
      {Kantele.Combat.Skills.ZhenyueJue, "zhenyue-jue", 15, 10},
      {Kantele.Combat.Skills.ZhonghuaAojue, "zhonghua-aojue", 15, 22},
      {Kantele.Combat.Skills.ZihuiXinfa, "zihui-xinfa", 15, 18},
  ]

  @levels [0, 1, 49, 50, 99, 100, 149, 150, 199, 200, 250, 300, 350, 500]

  test "65 个纯公式技能的成长贡献逐点对齐 LPC" do
    for {module, skill_id, a, b} <- @simple, lvl <- @levels do
      stats = %Stats{Stats.new() | skills: %{skill_id => lvl}}
      expected = div(div(lvl * lvl * a * b, 100), 200)

      assert module.query_neili_improve(stats, nil) == expected,
             "{inspect(module)} @ {skill_id}={lvl} 应为 {expected}"
    end
  end

  test "注册表能解析全部 72 个技能模块" do
    for {module, _skill_id, _a, _b} <- @simple do
      assert function_exported?(module, :query_neili_improve, 2),
             "{inspect(module)} 未导出 query_neili_improve/2"
    end

    for id <- ["hanbing-zhenqi", "hunyuan-yiqi", "linji-zhuang", "luohan-fumogong",
               "xiantian-gong", "zhanshen-xinjing", "zixia-shengong"] do
      module = Skills.get(id)
      assert function_exported?(module, :query_neili_improve, 2)
    end
  end

  test "hanbing-zhenqi：辟邪剑法 >300 优先，然后根骨 <24" do
    stats = fn lvl, pixie, con ->
      %Stats{Stats.new() | skills: %{"hanbing-zhenqi" => lvl, "pixie-jian" => pixie}, con: con}
    end

    base = fn lvl, k -> div(div(lvl * lvl * 15 * k, 100), 200) end

    assert Skills.get("hanbing-zhenqi").query_neili_improve(stats.(300, 301, 10), nil) ==
             base.(300, 5)

    assert Skills.get("hanbing-zhenqi").query_neili_improve(stats.(300, 300, 23), nil) ==
             base.(300, 10)

    assert Skills.get("hanbing-zhenqi").query_neili_improve(stats.(300, 300, 24), nil) ==
             base.(300, 18)
  end

  test "hunyuan-yiqi / linji-zhuang / xiantian-gong：sex 记录非空则归零" do
    virgin = %{meta: %{env: %{}}}
    experienced = %{meta: %{env: %{"sex" => %{"小龙女" => 1}}}}

    for {id, k, extra} <- [
          {"hunyuan-yiqi", 21, 0},
          {"linji-zhuang", 21, 500},
          {"xiantian-gong", 22, 0}
        ] do
      stats = %Stats{Stats.new() | skills: %{id => 300}}
      module = Skills.get(id)
      normal = div(div(300 * 300 * 15 * k, 100), 200) + extra

      assert module.query_neili_improve(stats, virgin) == normal
      assert module.query_neili_improve(stats, experienced) == 0
      assert module.query_neili_improve(stats, nil) == normal
    end
  end

  test "luohan-fumogong：四档按 LPC 顺序互斥" do
    stats = %Stats{Stats.new() | skills: %{"luohan-fumogong" => 300}}
    module = Skills.get("luohan-fumogong")

    character = fn item?, fam, class ->
      env = if item?, do: %{"skybook/item/xuanbingjiu" => 1}, else: %{}
      %{meta: %{family: %{name: fam, class: class}, env: env}}
    end

    base = fn k -> div(div(300 * 300 * 15 * k, 100), 200) end

    assert module.query_neili_improve(stats, character.(true, "少林派", "bonze")) == base.(18)
    assert module.query_neili_improve(stats, character.(false, "少林派", "bonze")) == base.(15)
    assert module.query_neili_improve(stats, character.(true, "武当派", "bonze")) == base.(12)
    assert module.query_neili_improve(stats, character.(false, "武当派", nil)) == base.(4)
  end

  test "zhanshen-xinjing：红花会 20 档、其余 15 档" do
    stats = %Stats{Stats.new() | skills: %{"zhanshen-xinjing" => 300}}
    module = Skills.get("zhanshen-xinjing")

    character = fn fam -> %{meta: %{family: %{name: fam}}} end
    base = fn k -> div(div(300 * 300 * 15 * k, 100), 200) end

    assert module.query_neili_improve(stats, character.("红花会")) == base.(20)
    assert module.query_neili_improve(stats, character.("少林派")) == base.(15)
    assert module.query_neili_improve(stats, nil) == base.(15)
  end

  test "zixia-shengong：辟邪剑法 >300 取 5 档，否则 14 档" do
    stats = fn pixie -> %Stats{Stats.new() | skills: %{"zixia-shengong" => 300, "pixie-jian" => pixie}} end
    module = Skills.get("zixia-shengong")
    base = fn k -> div(div(300 * 300 * 15 * k, 100), 200) end

    assert module.query_neili_improve(stats.(301), nil) == base.(5)
    assert module.query_neili_improve(stats.(300), nil) == base.(14)
  end

  test "NeiliLimit.current/2 把 improve 计入内力上限" do
    stats = %Stats{
      Stats.new()
      | skills: %{"force" => 100, "bahuang-gong" => 300},
        mapped: %{"force" => "bahuang-gong"}
    }

    improve = div(div(300 * 300 * 15 * 16, 100), 200)
    assert NeiliLimit.current(stats) == div(100, 2) * 10 + 300 * 10 + improve
  end

  test "角色上下文穿透到 NeiliLimit 与 Vitals（sex 记录归零）" do
    stats = %Stats{
      Stats.new()
      | skills: %{"force" => 100, "hunyuan-yiqi" => 300},
        mapped: %{"force" => "hunyuan-yiqi"}
    }

    base = div(100, 2) * 10 + 300 * 10
    improve = div(div(300 * 300 * 15 * 21, 100), 200)
    virgin = %{meta: %{env: %{}}}
    experienced = %{meta: %{env: %{"sex" => %{"小龙女" => 1}}}}

    assert NeiliLimit.current(stats, virgin) == base + improve
    assert NeiliLimit.current(stats, experienced) == base

    vitals = Vitals.new()
    assert Vitals.recalculate_max_neili(vitals, stats, virgin).max_neili == base + improve
    assert Vitals.recalculate_max_neili(vitals, stats, experienced).max_neili == base
  end
end
