defmodule Kantele.World.EmeiThreeNpcsTest do
  @moduledoc """
  #856 峨眉三名 NPC（丁敏君/郭襄/纪晓芙）数据完整性。

  核查结论：三人块**均已存在于 clone_lib**（#856 描述的「ex 全库无对应角色」已过时，
  属其他克隆库批次的移植成果）；本批补齐的真实缺口是：

  - 三人 `chat_chance_combat`/`chat_msg_combat`（LPC 各有 4-5 条绝招/心法 emote）；
  - 纪晓芙 5 条 `inquiry` 纯文本（倚天剑/屠龙刀/杨不悔/杨逍/灭绝）。

  **纪晓芙动态生成事件不实现**：`dgtsheshenya.c:clone_ji` 条件是
  `me->query("marks/ji")`，而全树**无任何 `set("marks/ji")` 写入点**——
  LPC 侧永不触发（死代码，属 UG-11 类）。

  三人均无房间放置（LPC 全树亦无 `new()` 引用）→ 原型存在但未实例化，
  与 LPC 等价，故只能按 UCL 源断言。
  """

  use ExUnit.Case, async: true

  @ucl_path "data/world/clone_lib.ucl"

  defp block(name) do
    text = File.read!(@ucl_path)
    idx = :binary.match(text, ~s(name = "#{name}")) |> elem(0)

    start =
      text
      |> binary_part(0, idx)
      |> then(&(:binary.matches(&1, ~s(characters ")) |> List.last() |> elem(0)))

    rest = binary_part(text, idx, byte_size(text) - idx)
    stop = :binary.match(rest, "\n    characters \"") |> elem(0)
    binary_part(text, start, idx - start + stop)
  end

  describe "三人块存在性" do
    test "丁敏君/郭襄/纪晓芙均在 clone_lib" do
      text = File.read!(@ucl_path)

      for name <- ["丁敏君", "郭襄", "纪晓芙"] do
        assert String.contains?(text, ~s(name = "#{name}")), "#{name} 块缺失"
      end
    end
  end

  describe "chat_msg_combat 回填（LPC chat_msg_combat 逐条）" do
    test "丁敏君：sword.xian / strike.xing / recover / powerup" do
      blk = block("丁敏君")
      assert blk =~ "chat_chance_combat = 120"
      assert blk =~ ~s("sword.xian")
      assert blk =~ ~s("strike.xing")
      assert blk =~ ~s("recover")
      assert blk =~ ~s("powerup")
    end

    test "郭襄：strike.yun / strike.zhao / recover / shield / powerup" do
      blk = block("郭襄")

      for emote <- ["strike.yun", "strike.zhao", "recover", "shield", "powerup"] do
        assert blk =~ ~s("#{emote}")
      end
    end

    test "纪晓芙：sword.xian / strike.xing / recover / powerup" do
      blk = block("纪晓芙")

      for emote <- ["sword.xian", "strike.xing", "recover", "powerup"] do
        assert blk =~ ~s("#{emote}")
      end
    end
  end

  describe "纪晓芙 inquiry 五条（LPC ji.c:16-22 逐字）" do
    test "五键文案逐字" do
      blk = block("纪晓芙")

      assert blk =~ ~s({ key = "倚天剑" value = "这是我们郭师祖传下来的镇派之宝，可听说被夺走了。" })
      assert blk =~ ~s({ key = "屠龙刀" value = "武林至尊，宝刀屠龙。" })
      assert blk =~ ~s({ key = "杨不悔" value = "我的女儿啊。她在哪里？你知道么？" })
      assert blk =~ ~s({ key = "杨逍" value = "我这辈子是不指望见到他了。" })
      assert blk =~ ~s({ key = "灭绝" value = "师父就是太偏心。" })
    end
  end

  describe "郭襄不收徒（LPC attempt_apprentice 逐字）" do
    test "deny_all + deny_msg" do
      blk = block("郭襄")
      assert blk =~ "deny_all = true"
      assert blk =~ "我不收徒，你还是找别人吧。"
    end
  end
end
