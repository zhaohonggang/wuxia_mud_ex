defmodule Kantele.Combat.SkillsDifficultLevelTest do
  use ExUnit.Case, async: true

  alias Kantele.Combat.Skills

  # 18 个 LPC 直接 return 常量的技能。
  @constants %{
    bluesea_force: 500,
    hamagong: 600,
    huntian_baojian: 9000,
    jiuyin_shengong: 1200,
    kuihua_mogong: 1400,
    lonely_sword: 400,
    longxiang_gong: 600,
    never_defeated: 500,
    pixie_jian: 1200,
    shenzhaojing: 400,
    wudoumi_shengong: 600,
    wushen_jian: 700,
    xiantian_gong: 500,
    xuantie_jian: 500,
    xuedao_dafa: 400,
    yunv_xinfa: 400,
    yunv_xinjing: 400,
    zhonghua_aojue: 500
  }

  # 8 个带条件分支的技能，在空上下文下的 LPC 默认值。
  @conditionals %{
    dugu_jiujian: 600,
    hanbing_zhenqi: 50,
    jiuyang_shengong: 1000,
    liumai_shenjian: 600,
    longxiang: 500,
    luohan_fumogong: 800,
    taixuan_gong: 1200,
    zixia_shengong: 50
  }

  defp module(stem),
    do: Module.concat([Kantele.Combat.Skills, Macro.camelize(Atom.to_string(stem))])

  # 与 research_command 的调度一致：优先带角色上下文的形态。
  defp difficulty(stem, stats, character) do
    mod = module(stem)

    if function_exported?(mod, :difficult_level, 2) do
      mod.difficult_level(stats, character)
    else
      mod.difficult_level(stats)
    end
  end

  test "26 个技能的 difficult_level 与 LPC 默认值一致" do
    for {stem, expected} <- Enum.concat(@constants, @conditionals) do
      assert difficulty(stem, %{}, %{}) == expected, "#{stem} 应为 #{expected}"
      assert difficulty(stem, %{skills: %{}}, nil) == expected
    end
  end

  test "dugu-jiujian 的 can_learn 权限位切到 1000" do
    assert difficulty(:dugu_jiujian, %{}, %{
             meta: %{marks: %{"can_learn/dugu-jiujian/nothing" => 1}}
           }) == 1000
  end

  test "hanbing-zhenqi / zixia-shengong 以 pixie-jian>300 切档" do
    stats = %{skills: %{"pixie-jian" => 301}}

    for stem <- [:hanbing_zhenqi, :zixia_shengong] do
      assert difficulty(stem, stats, %{}) == 500
      assert difficulty(stem, %{skills: %{"pixie-jian" => 300}}, %{}) == 50
    end
  end

  test "longxiang 按小无相功/九阳神功优先切档" do
    assert difficulty(:longxiang, %{skills: %{"xiaowuxiang" => 1}}, %{}) == 3000
    assert difficulty(:longxiang, %{skills: %{"jiuyang-shengong" => 1}}, %{}) == 1000
  end

  test "jiuyang / liumai 的 200 级交叉门只在未转世时生效" do
    reborn = %{meta: %{env: %{reborn: %{count: 1}}}}

    assert difficulty(:jiuyang_shengong, %{skills: %{"liumai-shenjian" => 201}}, %{}) == 1400
    assert difficulty(:jiuyang_shengong, %{skills: %{"liumai-shenjian" => 201}}, reborn) == 1000
    assert difficulty(:liumai_shenjian, %{skills: %{"jiuyang-shengong" => 201}}, %{}) == 1000
    assert difficulty(:liumai_shenjian, %{skills: %{"jiuyang-shengong" => 201}}, reborn) == 600
  end

  test "luohan-fumogong 四档按玄冰碧火酒/少林/出家判定" do
    fam = %{name: "少林派", class: "bonze"}
    booze = %{"skybook/item/xuanbingjiu" => true}

    all = %{meta: %{family: fam, env: booze}}
    monk = %{meta: %{family: fam, env: %{}}}
    item = %{meta: %{family: %{name: "武当派"}, env: booze}}

    assert difficulty(:luohan_fumogong, %{}, all) == 200
    assert difficulty(:luohan_fumogong, %{}, monk) == 400
    assert difficulty(:luohan_fumogong, %{}, item) == 600
    assert difficulty(:luohan_fumogong, %{}, %{meta: %{}}) == 800
  end

  test "研究命令能解析到技能模块（难度的实际消费方）" do
    assert Skills.get("huntian-baojian") == module(:huntian_baojian)
    assert Skills.get("pixie-jian") == module(:pixie_jian)
  end
end
