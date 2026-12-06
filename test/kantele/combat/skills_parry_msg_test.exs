defmodule Kantele.Combat.SkillsParryMsgTest do
  use ExUnit.Case, async: true

  @modules ~w(
    boyun_suowu canhe_zhi douzhuan_xingyi jinguan_yusuo jinshe_zhang
    liumai_shenjian parry qiankun_danuoyi six_finger wai_bagua
  )

  @two_table ~w(douzhuan_xingyi jinshe_zhang parry wai_bagua)

  defp module(stem), do: Module.concat([Kantele.Combat.Skills, Macro.camelize(stem)])

  test "10 个技能的招架文案表非空，query_parry_msg/1 从本表取值" do
    for stem <- @modules do
      mod = module(stem)
      armed_table = mod.parry_msgs()

      assert is_list(armed_table) and length(armed_table) > 0, "#{stem} 持械表为空"
      assert Enum.all?(armed_table, &(is_binary(&1) and byte_size(&1) > 0)), "#{stem} 有空文案"

      assert mod.query_parry_msg(true) in armed_table, "#{stem} 持械返回表外文案"

      fallback = if stem in @two_table, do: mod.unarmed_parry_msgs(), else: armed_table
      assert mod.query_parry_msg(false) in fallback, "#{stem} 空手返回表外文案"
    end
  end

  test "持械/空手两套文案的技能按入参分流" do
    for stem <- @two_table do
      mod = module(stem)
      armed = MapSet.new(mod.parry_msgs())
      unarmed = MapSet.new(mod.unarmed_parry_msgs())

      assert MapSet.size(unarmed) > 0, "#{stem} 空手表为空"
      assert Enum.all?(1..50, fn _ -> mod.query_parry_msg(true) in armed end)
      assert Enum.all?(1..50, fn _ -> mod.query_parry_msg(false) in unarmed end)
    end
  end

  test "LPC switch 分支的色码被剥离，占位符与换行保留" do
    assert "$n不退反进，右手食指径直指向$N胸前大穴，$N一惊，连忙回身自救。\n" in
             module("canhe_zhi").parry_msgs()

    assert Enum.all?(module("liumai_shenjian").parry_msgs(), fn msg ->
             String.ends_with?(msg, "\n") and not String.contains?(msg, ["HIY", "NOR", "WHT"])
           end)
  end
end
