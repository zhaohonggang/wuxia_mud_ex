defmodule Kantele.World.Story.ChallengeNameGeneratorTest do
  use ExUnit.Case, async: true

  alias Kantele.World.Story.ChallengeNameGenerator

  # LPC include/npc/japanese.c 的姓氏键集（33 个）
  @jp_surnames [
    "白木",
    "北条",
    "川岛",
    "村正",
    "东",
    "东条",
    "丰臣",
    "服部",
    "高桥",
    "黑田",
    "酒井",
    "濑川",
    "毛利",
    "木下",
    "青木",
    "齐藤",
    "松下",
    "山本",
    "手冢",
    "田中",
    "藤泽",
    "土肥",
    "武宫",
    "小山",
    "小林",
    "小渊",
    "细川",
    "依田",
    "织田",
    "阵内",
    "中田",
    "竹中",
    "最上"
  ]

  # LPC include/npc/indian.c 的姓氏键集（22 个）
  @in_surnames [
    "萨",
    "拉",
    "阿",
    "乌",
    "阿比",
    "亚比",
    "尤利",
    "戡挞",
    "思戈",
    "亨达",
    "腾格",
    "佛答",
    "西戈",
    "沙戈",
    "帕鲁",
    "科纳",
    "摩利",
    "干亚",
    "玛曼可",
    "斯坎挞",
    "玛斯鲁",
    "曼克雅"
  ]

  # LPC include/npc/european.c 的名/姓键集
  @e_givens [
    "罗伯特",
    "戴维得",
    "罗德",
    "阿贝尔",
    "肯尼",
    "丹尼尔",
    "大卫",
    "戴维恩",
    "道恩",
    "怀特",
    "布鲁克",
    "巴克",
    "查里斯",
    "克里斯特",
    "克里斯托尔",
    "克里弗德",
    "克拉克",
    "埃里维斯",
    "弗德",
    "哈里",
    "希曼",
    "杰克",
    "杰夫",
    "约翰",
    "朱里安",
    "兰伯特",
    "迈克斯",
    "迈克尔",
    "威廉",
    "菲利浦"
  ]
  @e_surnames [
    "皮克克",
    "阿伯特",
    "艾思比特",
    "里格特索思",
    "维斯",
    "布拉蒂",
    "拉斯特曼",
    "比恩弗德",
    "巴纳蒂",
    "兰伯",
    "布鲁斯蒂恩",
    "费思格勒",
    "艾格特",
    "弗格拉斯",
    "艾丁格",
    "格林姆逊",
    "伍德斯",
    "汉森",
    "汉贝尔",
    "哈拉里克",
    "内瓦蒂亚",
    "塞吉维克",
    "威格斯勒",
    "沃尔夫"
  ]

  describe "generate_jp_name/1（日本，对应 include/npc/japanese.c）" do
    test "返回非空且非默认名的日本姓名" do
      name = ChallengeNameGenerator.generate_jp_name()

      refute name == nil
      refute name == ""
      refute name == "神秘挑战者"
      assert is_binary(name)
    end

    test "姓氏来自 jp_sname 键集" do
      Enum.each(1..200, fn _ ->
        name = ChallengeNameGenerator.generate_jp_name()
        matched = Enum.any?(@jp_surnames, fn s -> String.starts_with?(name, s) end)
        assert matched, "日本姓名 #{inspect(name)} 的姓氏不在 jp_sname 池中"
      end)
    end

    test "固定 rng 产生确定输出" do
      rng = fn n -> 1 end
      name1 = ChallengeNameGenerator.generate_jp_name(rng)
      name2 = ChallengeNameGenerator.generate_jp_name(rng)
      assert name1 == name2
    end
  end

  describe "generate_in_name/1（天竺，对应 include/npc/indian.c）" do
    test "返回非空且非默认名的天竺姓名" do
      name = ChallengeNameGenerator.generate_in_name()

      refute name == nil
      refute name == ""
      refute name == "神秘挑战者"
      assert is_binary(name)
    end

    test "姓氏来自 ma_sname_i 键集" do
      Enum.each(1..200, fn _ ->
        name = ChallengeNameGenerator.generate_in_name()
        matched = Enum.any?(@in_surnames, fn s -> String.starts_with?(name, s) end)
        assert matched, "天竺姓名 #{inspect(name)} 的姓氏不在 ma_sname_i 池中"
      end)
    end

    test "固定 rng 产生确定输出" do
      rng = fn n -> 1 end
      name1 = ChallengeNameGenerator.generate_in_name(rng)
      name2 = ChallengeNameGenerator.generate_in_name(rng)
      assert name1 == name2
    end
  end

  describe "generate_e_name/1（欧洲/英吉利，对应 include/npc/european.c）" do
    test "返回「名·姓」格式，包含中间点" do
      name = ChallengeNameGenerator.generate_e_name()

      refute name == nil
      refute name == ""
      refute name == "神秘挑战者"
      assert String.contains?(name, "·")
      assert is_binary(name)
    end

    test "名来自 e_gname，姓来自 e_sname" do
      Enum.each(1..200, fn _ ->
        name = ChallengeNameGenerator.generate_e_name()
        [given, surname] = String.split(name, "·")
        assert given in @e_givens
        assert surname in @e_surnames
      end)
    end

    test "固定 rng 产生确定输出" do
      rng = fn n -> 1 end
      name1 = ChallengeNameGenerator.generate_e_name(rng)
      name2 = ChallengeNameGenerator.generate_e_name(rng)
      assert name1 == name2
    end
  end

  describe "generate_name/2（按国籍派发，对应 npcd.c::create_npc switch）" do
    test "日本 → generate_jp_name" do
      name = ChallengeNameGenerator.generate_name("日本")
      refute name == nil
      refute name == "神秘挑战者"
    end

    test "天竺 → generate_in_name" do
      name = ChallengeNameGenerator.generate_name("天竺")
      refute name == nil
      refute name == "神秘挑战者"
    end

    test "英吉利 → generate_e_name（含中间点）" do
      name = ChallengeNameGenerator.generate_name("英吉利")
      refute name == nil
      assert String.contains?(name, "·")
    end

    test "法兰西/西班牙/葡萄牙/比利时/荷兰 → generate_e_name" do
      for nation <- ["法兰西", "西班牙", "葡萄牙", "比利时", "荷兰"] do
        name = ChallengeNameGenerator.generate_name(nation)
        refute name == nil
        assert String.contains?(name, "·")
      end
    end

    test "未知国籍返回 nil" do
      assert ChallengeNameGenerator.generate_name("中国") == nil
      assert ChallengeNameGenerator.generate_name("未知国") == nil
    end

    test "可传入固定 rng" do
      rng = fn n -> 1 end
      name1 = ChallengeNameGenerator.generate_name("日本", rng)
      name2 = ChallengeNameGenerator.generate_name("日本", rng)
      assert name1 == name2
    end
  end

  describe "与 challenge.ex 集成" do
    test "challenge_lines 用实际姓名渲染，不含 {name} 占位符" do
      name = ChallengeNameGenerator.generate_name("日本")
      lines = Kantele.World.Story.Challenge.challenge_lines(name, "日本")

      assert length(lines) == 3

      Enum.each(lines, fn line ->
        assert String.contains?(line, name)
        refute String.contains?(line, "{name}")
      end)
    end
  end
end
