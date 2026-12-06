defmodule Kantele.Combat.SkillsDodgeMsgTest do
  use ExUnit.Case, async: true

  alias Kantele.Combat.Fighter
  alias Kantele.Combat.Skills.FiveAvoid

  # 所有从 LPC `string *dodge_msg` 迁移的技能（dodge/tiyunzong 为既有实装）。
  @modules ~w(
    anying_fuxiang bagua_bu beidou_xianzong bluesea_force caiyan_gong chanchu_bufa
    chaoyang_fengwu chuanyun_bu dengping_dushui dodge feixing_shu feiyan_huixiang
    feiyan_zoubi henshan_shenfa huashan_shenfa jinshe_youshenbu jinyan_gong
    jiuyin_shengong juechen_shenfa juemen_gun jueqing_shenfa kuihua_mogong
    lianhuan_mizongtui lingbo_weibu lingxu_bu liuying_bu meihua_zhuang
    never_defeated piaoyibu pixie_jian qingfu_shenfa qiulin_shiye qixing_bu
    renshu rouyun_steps shaolin_shenfa shenghuo_bu shenkong_xing
    shenxing_baibian shexing_lifan sixiang_bufa taixuan_gong taxue_wuhen
    tiannan_bu tiannan_step tianshan_feidu tiyunzong wudu_shu xiaoyaoyou
    xiyang_boji xuanfeng_tui xuefu_mizong yan_fly yanzi_chuanyun yiwei_dujiang
    yixingbu youshen_zhang yueying_wubu yunlong_shenfa yunv_shenfa zhaixing_gong
    zhonghua_aojue zhuangzi_wu zhuifeng_steps zhutian_bu zuixian_bu
  )

  defp module(stem), do: Module.concat([Kantele.Combat.Skills, Macro.camelize(stem)])

  test "66 个技能的闪避文案表非空，query_dodge_msg/1 从本表取值" do
    assert length(@modules) == 66

    for stem <- @modules do
      mod = module(stem)
      table = mod.dodge_msgs()

      assert is_list(table) and length(table) > 0, "#{stem} 的文案表为空"
      assert Enum.all?(table, &(is_binary(&1) and byte_size(&1) > 0)), "#{stem} 有空文案"

      for limb <- ["胸", "头", :any] do
        assert mod.query_dodge_msg(limb) in table, "#{stem} 返回了表外文案"
      end
    end
  end

  test "LPC 色码被剥离，占位符与换行保留" do
    assert "$n使一式『云中鹤影』，身形纵离地面数尺，躲过了$N这一招。\n" in module("rouyun_steps").dodge_msgs()

    assert Enum.all?(module("jinyan_gong").dodge_msgs(), fn msg ->
             String.ends_with?(msg, "\n") and not String.contains?(msg, ["HIY", "NOR", "$p$l"])
           end)
  end

  test "five-avoid 的文案按防守方等级从招式表取（LPC this_player 语义）" do
    victim = fn level -> %Fighter{Fighter.new() | skills: %{"five-avoid" => level}} end

    messages = fn level ->
      Enum.map(1..100, fn _ -> FiveAvoid.query_dodge_msg("胸", victim.(level)) end) |> MapSet.new()
    end

    # LPC query_action: <70 只留 1 式；>=200 五式全开。
    assert MapSet.size(messages.(50)) == 1
    assert MapSet.size(messages.(200)) == 5
    assert MapSet.size(messages.(100)) == 3

    assert "可是$n微微一笑，$N眼前水雾弥漫，$n已使出『水遁』借水而逝。\n" in messages.(50)
  end
end
