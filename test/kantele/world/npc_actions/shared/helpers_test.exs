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

  # ---- respect/1（LPC rankd.c:748-831）----

  describe "respect/1（敬称）" do
    test "nil 返回兜底「大侠」" do
      assert Helpers.respect(nil) == "大侠"
    end

    test "rank_info/respect override 优先返回" do
      char = %Kalevala.Character{
        name: "测试者",
        id: "ceshizhe",
        attributes: %{"rank_info/respect" => "圣侠"},
        meta: %{env: %{}, gender: "男性", age: 30}
      }

      assert Helpers.respect(char) == "圣侠"
    end

    test "mudren 返回「仙尊」" do
      char = %Kalevala.Character{
        name: "木道人",
        id: "mudren",
        meta: %{env: %{}, gender: "男性", age: 30}
      }

      assert Helpers.respect(char) == "仙尊"
    end

    test "女性 bonze 年轻：小师太，年长：师太" do
      assert Helpers.respect(character(%{gender: "女性", class: "bonze", age: 15})) == "小师太"
      assert Helpers.respect(character(%{gender: "女性", class: "bonze", age: 25})) == "师太"
    end

    test "女性 taoist：小仙姑 / 仙姑" do
      assert Helpers.respect(character(%{gender: "女性", class: "taoist", age: 15})) == "小仙姑"
      assert Helpers.respect(character(%{gender: "女性", class: "taoist", age: 25})) == "仙姑"
    end

    test "女性 默认分段：小姑娘 / 姑娘 / 大婶 / 婆婆" do
      assert Helpers.respect(character(%{gender: "女性", age: 15})) == "小姑娘"
      assert Helpers.respect(character(%{gender: "女性", age: 25})) == "姑娘"
      assert Helpers.respect(character(%{gender: "女性", age: 35})) == "大婶"
      assert Helpers.respect(character(%{gender: "女性", age: 60})) == "婆婆"
    end

    test "男性 bonze：小师父 / 大师" do
      assert Helpers.respect(character(%{gender: "男性", class: "bonze", age: 15})) == "小师父"
      assert Helpers.respect(character(%{gender: "男性", class: "bonze", age: 25})) == "大师"
    end

    test "男性 taoist：道兄 / 道长" do
      assert Helpers.respect(character(%{gender: "男性", class: "taoist", age: 15})) == "道兄"
      assert Helpers.respect(character(%{gender: "男性", class: "taoist", age: 25})) == "道长"
    end

    test "男性 scholar：小相公 / 相公 / 老先生" do
      assert Helpers.respect(character(%{gender: "男性", class: "scholar", age: 15})) == "小相公"
      assert Helpers.respect(character(%{gender: "男性", class: "scholar", age: 30})) == "相公"
      assert Helpers.respect(character(%{gender: "男性", class: "scholar", age: 60})) == "老先生"
    end

    test "男性 fighter/swordsman：小老弟 / 壮士 / 老前辈" do
      assert Helpers.respect(character(%{gender: "男性", class: "fighter", age: 15})) == "小老弟"
      assert Helpers.respect(character(%{gender: "男性", class: "swordsman", age: 30})) == "壮士"
      assert Helpers.respect(character(%{gender: "男性", class: "fighter", age: 60})) == "老前辈"
    end

    test "男性 默认：小兄弟 / 壮士 / 老爷子" do
      assert Helpers.respect(character(%{gender: "男性", age: 15})) == "小兄弟"
      assert Helpers.respect(character(%{gender: "男性", age: 30})) == "壮士"
      assert Helpers.respect(character(%{gender: "男性", age: 60})) == "老爷子"
    end
  end

  # ---- query_rank/1（LPC rankd.c:8-746）----

  describe "query_rank/1（等级称号）" do
    test "rank_info/rank override 优先返回" do
      char = %Kalevala.Character{
        name: "测试者",
        id: "ceshizhe",
        attributes: %{"rank_info/rank" => "【自定义】"},
        meta: %{env: %{}, stats: %{combat_exp: 60_000_000}}
      }

      assert Helpers.query_rank(char) == "【自定义】"
    end

    test "reborn 返回「元神X转」" do
      env = Map.put(%{reborn: true}, String.to_atom("reborn/count"), 3)
      char = character(%{env: env, stats: %{combat_exp: 100}})
      assert Helpers.query_rank(char) == "【元神三转】"
    end

    test "无性 5000万+ 返回「九千岁」" do
      char = character(%{gender: "无性", stats: %{combat_exp: 60_000_000}})
      assert Helpers.query_rank(char) == "【九千岁】"
    end

    test "少林派 5000万+ 返回「【 圣  僧 】」" do
      char = character(%{gender: "男性", family: %{name: "少林派"}, stats: %{combat_exp: 60_000_000}})
      assert Helpers.query_rank(char) == "【 圣  僧 】"
    end

    test "1000万-5000万 无性：【大内高手】" do
      char = character(%{gender: "无性", stats: %{combat_exp: 20_000_000}})
      assert Helpers.query_rank(char) == "【大内高手】"
    end

    test "100万-500万 少林派：【 罗  汉 】" do
      char = character(%{gender: "男性", family: %{name: "少林派"}, stats: %{combat_exp: 2_000_000}})
      assert Helpers.query_rank(char) == "【 罗  汉 】"
    end

    test "10万以下 少林派：【 比  丘 】" do
      char = character(%{gender: "男性", family: %{name: "少林派"}, stats: %{combat_exp: 50_000}})
      assert Helpers.query_rank(char) == "【 比  丘 】"
    end

    test "未知门派 10万以下：【初入武林】" do
      char = character(%{gender: "男性", stats: %{combat_exp: 50_000}})
      assert Helpers.query_rank(char) == "【初入武林】"
    end

    test "combat_exp 为 0 时返回 novice 分段【初入武林】" do
      char = character(%{gender: "男性", stats: %{combat_exp: 0}})
      assert Helpers.query_rank(char) == "【初入武林】"
    end
  end

  # ---- query_close/3（LPC rankd.c:1062-1085）----

  describe "query_close/3（年龄比较称谓）" do
    test "女性，a1 >= a2 → 妹妹；a1 < a2 → 姐姐" do
      char = character(%{gender: "女性"})
      assert Helpers.query_close(char, 30, 20) == "妹妹"
      assert Helpers.query_close(char, 20, 30) == "姐姐"
      assert Helpers.query_close(char, 30, 30) == "妹妹"
    end

    test "男性，a1 >= a2 → 弟弟；a1 < a2 → 哥哥" do
      char = character(%{gender: "男性"})
      assert Helpers.query_close(char, 30, 20) == "弟弟"
      assert Helpers.query_close(char, 20, 30) == "哥哥"
      assert Helpers.query_close(char, 30, 30) == "弟弟"
    end

    test "缺省性别按男性处理" do
      char = character(%{})
      assert Helpers.query_close(char, 30, 20) == "弟弟"
      assert Helpers.query_close(char, 20, 30) == "哥哥"
    end
  end

  # ---- query_self_close/4（LPC rankd.c:1087-1110）----

  describe "query_self_close/4（年龄比较自称）" do
    test "女性，a1 >= a2 → 姐姐我；a1 < a2 → 小妹我" do
      char = character(%{gender: "女性"})
      assert Helpers.query_self_close(char, nil, 30, 20) == "姐姐我"
      assert Helpers.query_self_close(char, nil, 20, 30) == "小妹我"
      assert Helpers.query_self_close(char, nil, 30, 30) == "姐姐我"
    end

    test "男性，a1 >= a2 → 愚兄我；a1 < a2 → 小弟我" do
      char = character(%{gender: "男性"})
      assert Helpers.query_self_close(char, nil, 30, 20) == "愚兄我"
      assert Helpers.query_self_close(char, nil, 20, 30) == "小弟我"
      assert Helpers.query_self_close(char, nil, 30, 30) == "愚兄我"
    end

    test "缺省性别按男性处理" do
      char = character(%{})
      assert Helpers.query_self_close(char, nil, 30, 20) == "愚兄我"
      assert Helpers.query_self_close(char, nil, 20, 30) == "小弟我"
    end
  end
end
