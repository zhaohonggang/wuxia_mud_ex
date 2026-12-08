defmodule Kantele.World.Story.ChallengeCombatTest do
  use ExUnit.Case, async: true

  alias Kantele.World.Story.ChallengeCombat

  describe "LPC generate 类开赛/昏迷台词" do
    test "competition_with() 的 say 文案逐字落位" do
      assert ChallengeCombat.competition_say("japanese") == "八格呀路，你死去吧！\n"
      assert ChallengeCombat.competition_say("indian") == "好吧！我们就比划比划，勿伤和气。\n"
      assert ChallengeCombat.competition_say("english") == "太好了，我们就分个高低看看！\n"
      assert ChallengeCombat.competition_say("european") == "好吧！我们就分个高低看看！\n"
      assert ChallengeCombat.competition_vision("田中", "japanese") == "田中说道：八格呀路，你死去吧！\n"
    end

    test "unconcious()：天竺空覆写，其余喊话后 die()" do
      assert ChallengeCombat.unconcious("japanese") == {"八格呀路！", true}
      assert ChallengeCombat.unconcious("indian") == {nil, false}
      assert ChallengeCombat.unconcious("english") == {"啊！怎么……怎么这么厉害？", true}
      assert ChallengeCombat.unconcious("european") == {"啊！怎么……怎么这么厉害？", true}
    end

    test "国籍到 generate 类的映射覆盖 npcd.c 的 10 国权重表" do
      assert ChallengeCombat.generate_class("日本") == "japanese"
      assert ChallengeCombat.generate_class("天竺") == "indian"
      assert ChallengeCombat.generate_class("英吉利") == "english"

      for nation <- ["法兰西", "西班牙", "葡萄牙", "比利时", "荷兰"] do
        assert ChallengeCombat.generate_class(nation) == "european"
      end
    end
  end

  describe "base challenger 胜负文案与威望惩罚" do
    test "chat_lost/chat_win 保留天竺专属文案" do
      assert ChallengeCombat.chat_lost("indian") == "中原武学真是名不虚传。"
      assert ChallengeCombat.chat_win("indian") == "嗯…看来这个人武功还没有学到家，还是改日再来吧。"
      assert ChallengeCombat.chat_lost("japanese") == "岂有此理！怎么…怎么可能会这样？"
      assert ChallengeCombat.chat_win("japanese") == "中原武林，不堪一击！"
    end

    test "rumor 逐字对齐 inherit/char/challenger.c" do
      assert ChallengeCombat.lost_rumor("张三", "田中") ==
               "听说张三打败了田中，捍卫了中原武林的尊严。"

      assert ChallengeCombat.win_rumor("张三", "田中") ==
               "听说张三输给了田中，丢尽了中原武林的脸面。"
    end

    test "win() 的 weiwang 罚为 -weiwang/25（LPC 整数除法）" do
      assert ChallengeCombat.win_weiwang(100) == 96
      assert ChallengeCombat.win_weiwang(1) == 1
      assert ChallengeCombat.win_weiwang(0) == 0
    end
  end

  describe "lost() 奖励公式（npcd.c::check_level + challenger.c:86-101）" do
    test "check_level 按 26 档 exp 门槛取索引，等于门槛时进入下一档" do
      assert ChallengeCombat.npc_check_level(49_999) == 0
      assert ChallengeCombat.npc_check_level(50_000) == 1
      assert ChallengeCombat.npc_check_level(3_000_000) == 11
      assert ChallengeCombat.npc_check_level(120_000_000) == 26
    end

    test "四项奖励与 random(n) 口径一致，中文数字文案逐字" do
      reward =
        ChallengeCombat.lost_reward(3_000_000,
          rolls: %{score: 1, weiwang: 1, exp: 1, potential: 1}
        )

      assert reward == %{score: 100, weiwang: 100, exp: 5_000, potential: 8_000}

      assert ChallengeCombat.reward_text(reward) ==
               "你获得了五千点经验、八千点潜能，并增加了一百点威望、一百点江湖阅历。\n"
    end

    test "随机骰上界与 LPC 一致（random(n)=0..n-1）" do
      reward =
        ChallengeCombat.lost_reward(3_000_000,
          rolls: %{score: 6_000, weiwang: 15_000, exp: 1_000, potential: 5_000}
        )

      assert reward == %{score: 6_099, weiwang: 15_099, exp: 5_999, potential: 12_999}
    end
  end

  describe "generate 类 lost() 赠礼池与 vision" do
    test "天竺六件赠礼与双手合十文案" do
      gift = ChallengeCombat.lost_gift("indian", 1)

      assert gift == %{
               item_id: "clone_lib:puti4",
               name: "菩提子",
               unit: "颗",
               mode: :give
             }

      assert ChallengeCombat.lost_vision("天竺人", "indian", gift) ==
               "天竺人双手合十，叹道：中原武学真是博大精深，这颗菩提子就算是我求学的赠礼吧。\n"
    end

    test "英吉利/西洋四件 prize 池与掉地文案" do
      english = ChallengeCombat.lost_gift("english", 2)

      assert english.item_id == "liuxi:etc/prize2"
      assert english.mode == :drop

      assert ChallengeCombat.lost_vision("英国人", "english", english) ==
               "英国人身子一退，掉下一枚聖騎士勳章 Shengqishi Xunzhang。\n\n"

      european = ChallengeCombat.lost_gift("european", 4)

      assert european.item_id == "liuxi:etc/prize5"

      assert ChallengeCombat.lost_vision("西洋人", "european", european) ==
               "西洋人身子一退，掉下一瓶神聖血清 Shengxueqing。\n\n"
    end

    test "日本无 lost() 覆写，不产生赠礼" do
      assert ChallengeCombat.lost_gift("japanese", 1) == nil
      assert ChallengeCombat.lost_vision("田中", "japanese", nil) == nil
    end
  end
end
