defmodule Kantele.Quest.MilestoneGifts do
  @moduledoc """
  LPC `adm/daemons/questd.c::special_bonus/3` 的里程碑物品奖励池。

  纯函数模块：按「完成后连续任务数」和玩家 `combat_exp` 选出一个待交换物品，
  返回 `%{obj: item_id, gongxian: cost, pool: n}`；真正的领取沿用已有
  `quest_gift` temp + `answer Y|N` 通道（`AnswerCommand`）。

  ## 与 LPC 的逐点对齐

  - 完成 30/50/100/200/300/400/500/600/700/800/900/1000 次时必触发。
  - 完成次数 ≥100 时另有 `random(200) == 1` 的随机触发；此时 `special = 0`，
    LPC 落入 `special_bonus` 的 else 分支，使用 `ob1_list`、门贡 1。
  - 900/800/700/600/500 档分别要求 `combat_exp` ≥ 90万/80万/70万/60万/50万；
    不达标时同样落入 else 分支（`ob1_list`、门贡 1），而不是无奖励。
  - 1000 档基础为 `ob13_list`、门贡 500；经验 ≥1000万/2000万/5000万/1亿 时
    依次改用累积池 `ob14`/`ob15`/`ob16`/`ob17`，门贡仍为 500。
  - 重复条目（如 `danS_4` 两次）保留，以匹配 LPC `random(sizeof(list))` 权重。

  池内 id 已按 ex 的 UCL 命名空间归一；技能残页使用 `skpaper_*` 前缀，避免与
  `blade1` / `sword1` 等既有武器 id 冲突。
  """

  @milestones [30, 50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 1000]

  @ob1 [
    "beijing:danA_5",
    "beijing:danB_6",
    "beijing:danC_5",
    "beijing:danD_6",
    "beijing:danM_9",
    "beijing:danS_1",
    "beijing:danS_2",
    "beijing:danS_4",
    "beijing:danS_4",
    "beijing:danS_5",
    "clone_lib:full1",
    "clone_lib:linghui1",
    "clone_lib:linghui2",
    "clone_lib:puti1",
    "clone_lib:sheli1",
    "clone_lib:neili1",
    "clone_lib:va1",
    "clone_lib:va2",
    "clone_lib:va3",
    "clone_lib:va4",
    "clone_lib:va5",
    "clone_lib:va6"
  ]

  @ob2 [
    "clone_lib:puti2",
    "clone_lib:sheli2",
    "clone_lib:linghui2",
    "clone_lib:food1",
    "clone_lib:neili2"
  ]

  @ob3 [
    "clone_lib:puti3",
    "clone_lib:sheli3",
    "clone_lib:cdiamond",
    "clone_lib:cagate",
    "clone_lib:ccrystal",
    "clone_lib:cjade"
  ]

  @ob4 [
    "clone_lib:puti4",
    "clone_lib:sheli4",
    "clone_lib:str1",
    "clone_lib:int1",
    "clone_lib:con1",
    "clone_lib:dex1",
    "clone_lib:handan",
    "shenfeng:bixue",
    "clone_lib:zijin",
    "clone_lib:wujin",
    "clone_lib:taijin",
    "clone_lib:renshen1",
    "clone_lib:lingzhi1",
    "clone_lib:xuelian1"
  ]

  @ob5 [
    "clone_lib:lv5a",
    "clone_lib:lv5b",
    "clone_lib:lv5c",
    "clone_lib:lv5d",
    "clone_lib:lv5e",
    "clone_lib:renshen2",
    "clone_lib:lingzhi2",
    "clone_lib:xuelian2"
  ]

  @ob6 [
    "clone_lib:str2",
    "clone_lib:int2",
    "clone_lib:con2",
    "clone_lib:dex2",
    "clone_lib:renshen3",
    "clone_lib:lingzhi3",
    "clone_lib:xuelian3",
    "clone_lib:zhenlong",
    "clone_lib:jiulei"
  ]

  @ob7 [
    "clone_lib:buttock1",
    "clone_lib:buttock2",
    "clone_lib:buttock3",
    "clone_lib:buttock4",
    "clone_lib:buttock5",
    "clone_lib:buttock6",
    "clone_lib:buttock7",
    "clone_lib:buttock8"
  ]

  @ob8 [
    "clone_lib:str2",
    "clone_lib:int2",
    "clone_lib:con2",
    "clone_lib:dex2",
    "clone_lib:renshen3",
    "clone_lib:lingzhi3",
    "clone_lib:xuelian3",
    "clone_lib:lv7a",
    "clone_lib:lv7b",
    "clone_lib:lv7c",
    "clone_lib:lv7d"
  ]

  @ob9 [
    "clone_lib:body1",
    "clone_lib:body2",
    "clone_lib:body3",
    "clone_lib:body4",
    "clone_lib:body5",
    "clone_lib:body6",
    "clone_lib:body7",
    "clone_lib:body8",
    "clone_lib:body9",
    "clone_lib:body10"
  ]

  @ob10 [
    "clone_lib:yulu",
    "clone_lib:dimai",
    "clone_lib:renshen4",
    "clone_lib:lingzhi4",
    "clone_lib:xuelian4",
    "clone_lib:baxian",
    "clone_lib:kunlun",
    "clone_lib:haoyue",
    "clone_lib:leihuo",
    "clone_lib:yinzhu"
  ]

  @ob11 [
    "clone_lib:spcs1",
    "clone_lib:spcs2",
    "clone_lib:spcs3",
    "clone_lib:spcs4",
    "clone_lib:spcs5",
    "clone_lib:spcs6",
    "clone_lib:spcs7",
    "clone_lib:spcs8",
    "clone_lib:spcs9",
    "clone_lib:spcs10"
  ]

  @ob12 [
    "clone_lib:skpaper_blade1",
    "clone_lib:skpaper_claw1",
    "clone_lib:skpaper_club1",
    "clone_lib:skpaper_cuff1",
    "clone_lib:skpaper_dagger1",
    "clone_lib:skpaper_finger1",
    "clone_lib:skpaper_hammer1",
    "clone_lib:skpaper_hand1",
    "clone_lib:skpaper_parry1",
    "clone_lib:skpaper_staff1",
    "clone_lib:skpaper_strike1",
    "clone_lib:skpaper_sword1",
    "clone_lib:skpaper_throwing1",
    "clone_lib:skpaper_unarmed1",
    "clone_lib:skpaper_whip1"
  ]

  @ob13 [
    "clone_lib:str3",
    "clone_lib:int3",
    "clone_lib:con3",
    "clone_lib:dex3",
    "clone_lib:yanluo",
    "clone_lib:lihuo",
    "signature:qiankun_stone"
  ]

  @ob14 [
          "clone_lib:spc1",
          "clone_lib:spc2",
          "clone_lib:spc3",
          "clone_lib:spc4",
          "clone_lib:spc5",
          "clone_lib:spc6",
          "clone_lib:spc7",
          "clone_lib:spc8",
          "clone_lib:spc9",
          "clone_lib:spc10"
        ] ++ @ob13

  @ob15 [
          "clone_lib:bipo",
          "clone_lib:huanshi",
          "clone_lib:binghuozhu",
          "clone_lib:leishenzhu",
          "clone_lib:bless_water",
          "clone_lib:spc11",
          "clone_lib:spc12",
          "clone_lib:spc13"
        ] ++ @ob14

  @ob16 [
          "clone_lib:guo",
          "clone_lib:tianshu1",
          "clone_lib:tianshu2"
        ] ++ @ob15

  @ob17 [
          "death:tianjing"
        ] ++ @ob16

  @pools %{
    1 => @ob1,
    2 => @ob2,
    3 => @ob3,
    4 => @ob4,
    5 => @ob5,
    6 => @ob6,
    7 => @ob7,
    8 => @ob8,
    9 => @ob9,
    10 => @ob10,
    11 => @ob11,
    12 => @ob12,
    13 => @ob13,
    14 => @ob14,
    15 => @ob15,
    16 => @ob16,
    17 => @ob17
  }

  @doc "里程碑完成次数（LPC special = 1 的档位）"
  def milestones, do: @milestones

  @doc "是否命中必发档位"
  def milestone?(count) when is_integer(count), do: count in @milestones

  @doc "LPC ob1_list..ob17_list 对应的 ex 物品 id 池"
  def pools, do: @pools

  @doc "单个池（未知编号返回空列表）"
  def pool(n), do: Map.get(@pools, n, [])

  @doc """
  生成一次任务完成后的物品交换提议。

  - `combat_exp` 只影响 1000 档的累积池选择。
  - `opts[:roll_200]`：0..199 的随机数，仅用于 ≥100 次的 1/200 随机触发。
  - `opts[:picker]`：接收池列表、返回其中一个 id 的函数，默认 `Enum.random/1`；
    测试可注入 `fn ids -> hd(ids) end` 得到确定性结果。

  返回 `nil` 或 `%{obj: item_id, gongxian: cost, pool: pool_number}`。
  """
  def offer(quest_count, combat_exp \\ 0, opts \\ []) when is_integer(quest_count) do
    milestone? = milestone?(quest_count)

    random_hit? = quest_count >= 100 and not milestone? and roll_200(opts) == 1

    if milestone? or random_hit? do
      {tier, cost} = tier_and_cost(quest_count, combat_exp || 0)
      picker = Keyword.get(opts, :picker, &Enum.random/1)
      %{obj: picker.(pool(tier)), gongxian: cost, pool: tier}
    else
      nil
    end
  end

  # 注入值优先；不注入时才掷 0..199，避免测试注入仍消耗全局随机数。
  defp roll_200(opts) do
    case Keyword.fetch(opts, :roll_200) do
      {:ok, roll} -> roll
      :error -> :rand.uniform(200) - 1
    end
  end

  defp tier_and_cost(1000, exp), do: {exp_tier(exp), 500}
  defp tier_and_cost(900, exp) when exp >= 900_000, do: {12, 450}
  defp tier_and_cost(800, exp) when exp >= 800_000, do: {11, 400}
  defp tier_and_cost(700, exp) when exp >= 700_000, do: {10, 350}
  defp tier_and_cost(600, exp) when exp >= 600_000, do: {9, 300}
  defp tier_and_cost(500, exp) when exp >= 500_000, do: {8, 250}
  defp tier_and_cost(400, _exp), do: {7, 200}
  defp tier_and_cost(300, _exp), do: {6, 150}
  defp tier_and_cost(200, _exp), do: {5, 100}
  defp tier_and_cost(100, _exp), do: {4, 50}
  defp tier_and_cost(50, _exp), do: {3, 25}
  defp tier_and_cost(30, _exp), do: {2, 15}
  defp tier_and_cost(_count, _exp), do: {1, 1}

  # LPC 1000 档：四个 exp 门槛逐个覆盖，高门槛池包含低门槛池全部条目。
  defp exp_tier(exp) when exp >= 100_000_000, do: 17
  defp exp_tier(exp) when exp >= 50_000_000, do: 16
  defp exp_tier(exp) when exp >= 20_000_000, do: 15
  defp exp_tier(exp) when exp >= 10_000_000, do: 14
  defp exp_tier(_exp), do: 13
end
