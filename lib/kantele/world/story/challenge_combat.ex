defmodule Kantele.World.Story.ChallengeCombat do
  @moduledoc """
  摆擂挑战者的 generate 类战斗回调（LPC `kungfu/class/generate/*.c` +
  `inherit/char/challenger.c` 的逐项移植）。

  S-05 主体只移植了 `adm/daemons/story/challenge.c` 的叙事状态机；本模块补齐
  其调用的 NPC 侧回调：

  - `competition_with/ob`：各国籍开赛台词；
  - `unconcious()`：日本/英吉利/西洋喊话后 `die()`，天竺空实现；
  - `lost()`：base challenger 的 rumor、exp/potential/weiwang/score 与
    `state/challenge_win`，叠加天竺赠礼 / 英吉利与西洋掉宝；
  - `win()`：威望罚 `weiwang/25`、狂笑、`chat_win` 与 rumor。

  文案与公式均按 LPC 原文；颜色宏在 ex 侧不参与纯文本输出。`rolls` 参数只供
  定向测试注入确定性骰值，生产路径使用均匀随机。
  """

  alias Kantele.Util.ChineseNumber

  # LPC adm/daemons/npcd.c:243-274 的 levels 表（按 combat_exp 升序）。
  @level_thresholds [
    50_000,
    100_000,
    200_000,
    400_000,
    500_000,
    800_000,
    1_200_000,
    1_600_000,
    2_000_000,
    2_500_000,
    3_000_000,
    4_000_000,
    5_500_000,
    7_500_000,
    9_000_000,
    15_000_000,
    20_000_000,
    28_000_000,
    35_000_000,
    42_000_000,
    52_000_000,
    62_000_000,
    73_000_000,
    86_000_000,
    100_000_000,
    120_000_000
  ]

  @european_nations ["法兰西", "西班牙", "葡萄牙", "比利时", "荷兰"]

  @default_chat_lost "岂有此理！怎么…怎么可能会这样？"
  @default_chat_win "中原武林，不堪一击！"

  @indian_chat_lost "中原武学真是名不虚传。"
  @indian_chat_win "嗯…看来这个人武功还没有学到家，还是改日再来吧。"

  # LPC generate 类 `new()` 的赠礼池；item_id 为 ex 数据层对应 id。
  @gifts %{
    "indian" => [
      %{item_id: "clone_lib:puti4", name: "菩提子", unit: "颗", mode: :give},
      %{item_id: "clone_lib:sheli4", name: "圣舍利", unit: "颗", mode: :give},
      %{item_id: "liuxi:gift/str2", name: "白虎赐元丹", unit: "颗", mode: :give},
      %{item_id: "liuxi:gift/int2", name: "青龙炼睿丹", unit: "颗", mode: :give},
      %{item_id: "liuxi:gift/con2", name: "玄武铸骨丹", unit: "颗", mode: :give},
      %{item_id: "liuxi:gift/dex2", name: "朱雀玲珑丹", unit: "颗", mode: :give}
    ],
    "english" => [
      %{item_id: "liuxi:etc/prize1", name: "獨角獸之角 Dujiaoshou Zhijiao", unit: "根", mode: :drop},
      %{item_id: "liuxi:etc/prize2", name: "聖騎士勳章 Shengqishi Xunzhang", unit: "枚", mode: :drop},
      %{item_id: "liuxi:etc/prize3", name: "赤龍之瞳 Chilong Zhitong", unit: "顆", mode: :drop},
      %{item_id: "liuxi:etc/prize4", name: "聖杯 Shengbei", unit: "只", mode: :drop}
    ],
    "european" => [
      %{item_id: "liuxi:etc/prize1", name: "獨角獸之角 Dujiaoshou Zhijiao", unit: "根", mode: :drop},
      %{item_id: "liuxi:etc/prize3", name: "赤龍之瞳 Chilong Zhitong", unit: "顆", mode: :drop},
      %{item_id: "liuxi:etc/prize4", name: "聖杯 Shengbei", unit: "只", mode: :drop},
      %{item_id: "liuxi:etc/prize5", name: "神聖血清 Shengxueqing", unit: "瓶", mode: :drop}
    ]
  }

  @doc false
  def generate_class(nation) when nation in @european_nations, do: "european"

  def generate_class("日本"), do: "japanese"
  def generate_class("天竺"), do: "indian"
  def generate_class("英吉利"), do: "english"
  def generate_class(_nation), do: "european"

  @doc false
  def chat_lost("indian"), do: @indian_chat_lost
  def chat_lost(_class), do: @default_chat_lost

  @doc false
  def chat_win("indian"), do: @indian_chat_win
  def chat_win(_class), do: @default_chat_win

  @doc false
  # LPC `competition_with(object ob)` 中各国籍的 `command("say ...")`。
  def competition_say("japanese"), do: "八格呀路，你死去吧！\n"
  def competition_say("indian"), do: "好吧！我们就比划比划，勿伤和气。\n"
  def competition_say("english"), do: "太好了，我们就分个高低看看！\n"
  def competition_say("european"), do: "好吧！我们就分个高低看看！\n"

  @doc false
  def competition_vision(name, class) do
    "#{name}说道：#{competition_say(class)}"
  end

  @doc false
  # LPC `unconcious()`：`{chat 文案, 是否 die()}`。天竺覆写为空函数。
  def unconcious("japanese"), do: {"八格呀路！", true}
  def unconcious("indian"), do: {nil, false}
  def unconcious("english"), do: {"啊！怎么……怎么这么厉害？", true}
  def unconcious("european"), do: {"啊！怎么……怎么这么厉害？", true}

  @doc false
  def lost_rumor(player_name, challenger_name) do
    "听说#{player_name}打败了#{challenger_name}，捍卫了中原武林的尊严。"
  end

  @doc false
  def win_rumor(player_name, challenger_name) do
    "听说#{player_name}输给了#{challenger_name}，丢尽了中原武林的脸面。"
  end

  @doc false
  # LPC `ob->add("weiwang", -ob->query("weiwang") / 25)`。
  def win_weiwang(current) when is_integer(current), do: current - div(current, 25)
  def win_weiwang(_current), do: 0

  @doc false
  # LPC `NPC_D->check_level(ob)`：combat_exp 小于第 N 个门槛即返回 N（0 起）。
  def npc_check_level(combat_exp) when is_integer(combat_exp) do
    case Enum.find_index(@level_thresholds, &(combat_exp < &1)) do
      nil -> length(@level_thresholds)
      level -> level
    end
  end

  def npc_check_level(_combat_exp), do: 0

  @doc false
  # base challenger.c:86-89 的四项奖励，骰值口径与 LPC `random(n)` 一致（0..n-1）。
  def lost_reward(combat_exp, opts \\ [])

  def lost_reward(combat_exp, opts) when is_integer(combat_exp) do
    rolls = Keyword.get(opts, :rolls, %{})
    level = npc_check_level(combat_exp)

    %{
      score: 100 + random_below(div(combat_exp, 500), Map.get(rolls, :score)),
      weiwang: 100 + random_below(div(combat_exp, 200), Map.get(rolls, :weiwang)),
      exp: 5_000 + random_below(level * 1_000, Map.get(rolls, :exp)),
      potential: 8_000 + random_below(5_000, Map.get(rolls, :potential))
    }
  end

  def lost_reward(_combat_exp, _opts), do: lost_reward(0)

  @doc false
  def reward_text(%{exp: exp, potential: pot, weiwang: ww, score: sc}) do
    "你获得了#{ChineseNumber.to_chinese(exp)}点经验、" <>
      "#{ChineseNumber.to_chinese(pot)}点潜能，并增加了" <>
      "#{ChineseNumber.to_chinese(ww)}点威望、" <>
      "#{ChineseNumber.to_chinese(sc)}点江湖阅历。\n"
  end

  @doc false
  def lost_gift("japanese", _roll), do: nil

  def lost_gift(class, roll) do
    case Map.get(@gifts, class) do
      nil -> nil
      gifts -> pick(gifts, roll)
    end
  end

  @doc false
  # `message_vision` 的 `$N` 由 ex 侧直接替换为本 NPC 名；颜色宏不参与纯文本。
  def lost_vision(_name, "japanese", _gift), do: nil

  def lost_vision(name, "indian", %{name: item_name, unit: unit}) do
    "#{name}双手合十，叹道：中原武学真是博大精深，这#{unit}#{item_name}就算是我求学的赠礼吧。\n"
  end

  def lost_vision(name, class, %{name: item_name, unit: unit})
      when class in ["english", "european"] do
    "#{name}身子一退，掉下一#{unit}#{item_name}。\n\n"
  end

  def lost_vision(_name, _class, _gift), do: nil

  defp random_below(max, roll) when is_integer(max) and max > 0 do
    case roll do
      n when is_integer(n) and n >= 1 and n <= max -> n - 1
      _ -> :rand.uniform(max + 1) - 1
    end
  end

  defp random_below(_max, _roll), do: 0

  defp pick(list, roll) when is_list(list) and list != [] do
    index =
      case roll do
        n when is_integer(n) and n >= 1 -> rem(n - 1, length(list))
        _ -> :rand.uniform(length(list)) - 1
      end

    Enum.at(list, index)
  end

  defp pick(_list, _roll), do: nil
end
