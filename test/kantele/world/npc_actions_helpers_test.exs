defmodule Kantele.World.NpcActions.HelpersTest do
  use ExUnit.Case, async: true

  alias Kantele.World.NpcActions.Helpers

  # ---- gender_pronoun/1（LPC gender.c:8）----

  describe "gender_pronoun/1" do
    test "男性返回「他」" do
      assert Helpers.gender_pronoun("男性") == "他"
    end

    test "女性返回「她」" do
      assert Helpers.gender_pronoun("女性") == "她"
    end

    test "中性神返回「他」" do
      assert Helpers.gender_pronoun("中性神") == "他"
    end

    test "无性返回「他」" do
      assert Helpers.gender_pronoun("无性") == "他"
    end

    test "雄性返回「它」" do
      assert Helpers.gender_pronoun("雄性") == "它"
    end

    test "雌性返回「它」" do
      assert Helpers.gender_pronoun("雌性") == "它"
    end

    test "未知性别返回「它」" do
      assert Helpers.gender_pronoun(nil) == "它"
      assert Helpers.gender_pronoun("") == "它"
    end
  end

  # ---- gender_self/1（LPC gender.c:3）----

  describe "gender_self/1" do
    test "任意性别恒返回「你」" do
      assert Helpers.gender_self("男性") == "你"
      assert Helpers.gender_self("女性") == "你"
      assert Helpers.gender_self(nil) == "你"
    end
  end

  # ---- self/1（LPC rankd.c:923-992）----

  describe "self/1（自称）" do
    test "nil 返回兜底「老头子」" do
      assert Helpers.self(nil) == "老头子"
    end

    test "女性 bonze 年轻：贫尼" do
      char = character(%{gender: "女性", class: "bonze", age: 25})
      assert Helpers.self(char) == "贫尼"
    end

    test "女性 bonze 年长：老尼" do
      char = character(%{gender: "女性", class: "bonze", age: 60})
      assert Helpers.self(char) == "老尼"
    end

    test "女性 taoist：贫道" do
      char = character(%{gender: "女性", class: "taoist", age: 40})
      assert Helpers.self(char) == "贫道"
    end

    test "女性 默认 年轻：小女子" do
      char = character(%{gender: "女性", age: 15})
      assert Helpers.self(char) == "小女子"
    end

    test "女性 默认 年长：老身" do
      char = character(%{gender: "女性", age: 60})
      assert Helpers.self(char) == "老身"
    end

    test "女性 默认 中年：妾身" do
      char = character(%{gender: "女性", age: 35})
      assert Helpers.self(char) == "妾身"
    end

    test "男性 bonze 年轻：小衲" do
      char = character(%{gender: "男性", class: "bonze", age: 15})
      assert Helpers.self(char) == "小衲"
    end

    test "男性 bonze 中年：贫僧" do
      char = character(%{gender: "男性", class: "bonze", age: 30})
      assert Helpers.self(char) == "贫僧"
    end

    test "男性 bonze 年长：老衲" do
      char = character(%{gender: "男性", class: "bonze", age: 60})
      assert Helpers.self(char) == "老衲"
    end

    test "男性 taoist 年轻：小道" do
      char = character(%{gender: "男性", class: "taoist", age: 15})
      assert Helpers.self(char) == "小道"
    end

    test "男性 taoist 中年：贫道" do
      char = character(%{gender: "男性", class: "taoist", age: 25})
      assert Helpers.self(char) == "贫道"
    end

    test "男性 taoist 年长：老道" do
      char = character(%{gender: "男性", class: "taoist", age: 60})
      assert Helpers.self(char) == "老道"
    end

    test "男性 scholar 年轻：晚生" do
      char = character(%{gender: "男性", class: "scholar", age: 25})
      assert Helpers.self(char) == "晚生"
    end

    test "男性 scholar 年长：不才" do
      char = character(%{gender: "男性", class: "scholar", age: 60})
      assert Helpers.self(char) == "不才"
    end

    test "男性 默认 年轻：在下" do
      char = character(%{gender: "男性", age: 30})
      assert Helpers.self(char) == "在下"
    end

    test "男性 默认 年长：老头子" do
      char = character(%{gender: "男性", age: 60})
      assert Helpers.self(char) == "老头子"
    end

    test "缺省年龄 20：女性默认 → 妾身，男性默认 → 在下" do
      assert Helpers.self(character(%{gender: "女性"})) == "妾身"
      assert Helpers.self(character(%{gender: "男性"})) == "在下"
    end
  end

  # ---- self_rude/1（LPC rankd.c:994-1050+）----

  describe "self_rude/1（粗鲁自称）" do
    test "nil 返回兜底「老不死」" do
      assert Helpers.self_rude(nil) == "老不死"
    end

    test "女性 bonze 年轻：贫尼" do
      char = character(%{gender: "女性", class: "bonze", age: 25})
      assert Helpers.self_rude(char) == "贫尼"
    end

    test "女性 bonze 年长：老尼" do
      char = character(%{gender: "女性", class: "bonze", age: 60})
      assert Helpers.self_rude(char) == "老尼"
    end

    test "女性 taoist：本仙姑" do
      char = character(%{gender: "女性", class: "taoist", age: 40})
      assert Helpers.self_rude(char) == "本仙姑"
    end

    test "女性 默认 年轻：本姑娘" do
      char = character(%{gender: "女性", age: 15})
      assert Helpers.self_rude(char) == "本姑娘"
    end

    test "女性 默认 中年：本姑奶奶" do
      char = character(%{gender: "女性", age: 25})
      assert Helpers.self_rude(char) == "本姑奶奶"
    end

    test "女性 默认 年长：老娘" do
      char = character(%{gender: "女性", age: 60})
      assert Helpers.self_rude(char) == "老娘"
    end

    test "男性 bonze 年轻：大和尚我" do
      char = character(%{gender: "男性", class: "bonze", age: 25})
      assert Helpers.self_rude(char) == "大和尚我"
    end

    test "男性 bonze 年长：老和尚我" do
      char = character(%{gender: "男性", class: "bonze", age: 60})
      assert Helpers.self_rude(char) == "老和尚我"
    end

    test "男性 taoist 年轻：本山人" do
      char = character(%{gender: "男性", class: "taoist", age: 25})
      assert Helpers.self_rude(char) == "本山人"
    end

    test "男性 taoist 年长：老道我" do
      char = character(%{gender: "男性", class: "taoist", age: 60})
      assert Helpers.self_rude(char) == "老道我"
    end

    test "男性 scholar 年轻：本相公" do
      char = character(%{gender: "男性", class: "scholar", age: 25})
      assert Helpers.self_rude(char) == "本相公"
    end

    test "男性 scholar 年长：老夫子我" do
      char = character(%{gender: "男性", class: "scholar", age: 60})
      assert Helpers.self_rude(char) == "老夫子我"
    end

    test "男性 默认 年轻：本少爷我" do
      char = character(%{gender: "男性", age: 15})
      assert Helpers.self_rude(char) == "本少爷我"
    end

    test "男性 默认 中年：本老公我" do
      char = character(%{gender: "男性", age: 30})
      assert Helpers.self_rude(char) == "本老公我"
    end

    test "男性 默认 年长：老不死" do
      char = character(%{gender: "男性", age: 60})
      assert Helpers.self_rude(char) == "老不死"
    end
  end

  # ---- short/1（LPC chatter.c:383-397）----

  describe "short/1（chatter.c short() 等价）" do
    test "无 nickname 无 title：name(id)" do
      char = %{name: "张三", id: "zhangsan", meta: %{}}
      assert Helpers.short(char) == "张三(zhangsan)"
    end

    test "仅 nickname：「nick」name(id)" do
      char = %{name: "张三", id: "zhangsan", meta: %{nickname: "铁手"}}
      assert Helpers.short(char) == "「铁手」张三(zhangsan)"
    end

    test "仅 title：title name(id)" do
      char = %{name: "张三", id: "zhangsan", meta: %{title: "大侠"}}
      assert Helpers.short(char) == "大侠 张三(zhangsan)"
    end

    test "nickname + title：「nick」title name(id)" do
      char = %{name: "张三", id: "zhangsan", meta: %{nickname: "铁手", title: "大侠"}}
      assert Helpers.short(char) == "「铁手」大侠张三(zhangsan)"
    end

    test "string 形式 nickname/title 也生效" do
      char = %{
        name: "李四",
        id: "lisi",
        meta: %{"nickname" => "快剑", "title" => "剑客"}
      }

      assert Helpers.short(char) == "「快剑」剑客李四(lisi)"
    end

    test "short/2 字符串便捷形式" do
      assert Helpers.short("张三", "zhangsan") == "张三(zhangsan)"
      assert Helpers.short("张三") == "张三"
    end
  end

  defp character(meta_overrides) do
    meta = Map.merge(%{env: %{}}, meta_overrides)
    %Kalevala.Character{name: "测试者", id: "ceshizhe", meta: meta}
  end
end
