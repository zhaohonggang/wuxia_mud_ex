defmodule Kantele.World.Story.LpcTextTest do
  @moduledoc """
  锁定 13 篇剧情正文的 LPC 行数、首末行与 action 步位置。

  历史教训：早期「简化赠礼版」把多数剧情改写成 4–6 行泛化文案，
  文档却误标「文案逐字一致」。本测试用行数和边界文本阻止再次退化。
  """
  use ExUnit.Case, async: true

  alias Kantele.World.Story

  @inner %{name: "张三", id: "player:1", room_id: "test:room", family: "少林寺"}

  # {模块, 正文行数, action 所在步, 首行, 末行（$N 已按 @inner 替换）}
  @cases [
    {Story.Laojun, 9, 9, "玉皇大帝：老君，你那儿有没有治笨病的药？", "玉皇大帝：算了算了，不就一颗丹嘛，再给我一颗就是了。"},
    {Story.Liandan, 10, 10, "两个童子拼命的煽火，只见炼丹炉中的火愈来愈旺。", "太上老君长叹一声，道：还是丢下去给凡人试试吧。"},
    {Story.Nanji, 10, 8, "赤脚大仙：南极仙翁！您生日好。", "赤脚大仙：唉！"},
    {Story.Guanzhang, 11, 11, "关羽：听说三弟你在长板桥一下子吓跑了几十万大军，好厉害啊。", "关羽狠狠的把赐元丹扔了出去。"},
    {Story.Bizhen, 25, 25, "只听那那黑衣高个儿怒喝：“吴道通，你是决计不交出来的啦？”",
     "张三心道：“此地不宜久留，我这就找谢烟客去。”说罢，悄然飘失在夜幕中。"},
    {Story.Guigu, 24, 24, "三军蜿蜒而行。", "“嗯？鬼谷神算？”"},
    {Story.Huanyin, 22, 22, "谢逊：成昆！休走，今天我就和你做一了段！",
     "成昆：今天承蒙相救，老夫感激不尽，无以为赠，这路幻阴指法乃在下精研，阁下如果有意，也可参详一番。"},
    {Story.Mengzi, 18, 18, "大旱，民饥。", "“我大字不识一个，要这破书作甚？”想到这里，张三把书随手一丢，收起锅走路。"},
    {Story.Sanfenjian, 29, 29, "只听“镪铛”一声，阎世章五行双轮一招「指天划地」，挡开了霍青桐的长剑。",
     "霍青桐又道：“若你我有缘，他日可上天山找我，将此套剑法的绝招传授予你。”"},
    {Story.Feng, 9, 9, "路人：这位大哥，这附近最近有什么奇怪的事情发生吗？", "呼~~~~~~~~"},
    {Story.Water, 9, 9, "红孩儿：菩萨！大事不好了！唐僧他们又惹祸了。", "「滴答」"},
    {Story.Sun, 11, 11, "后羿：哪里跑！", "后羿抹了抹汗：好险！"},
    {Story.Lighting, 9, 9, "电母：这...这是啥？", "噼哑！！！！！！！！！！！~~~~~~~~~~"}
  ]

  test "13 篇剧情行数、首末行与 action 步对齐 LPC" do
    Enum.each(@cases, fn {module, count, action_at, first, last} ->
      last_at = if action_at < count, do: count, else: count - 1
      done_at = if action_at < count, do: last_at + 1, else: count + 1

      assert {:text, ^first, _inner} = module.step(0, @inner), "#{inspect(module)} 首行不符"
      assert {:text, ^last, _inner} = module.step(last_at, @inner), "#{inspect(module)} 末行不符"

      assert {:action, fun, _inner} = module.step(action_at, @inner),
             "#{inspect(module)} action 步不符"

      assert is_function(fun, 0)
      assert {:done, _inner} = module.step(done_at, @inner), "#{inspect(module)} 收尾步不符"
    end)
  end

  test "LPC 原笔误照录，不按常识改写" do
    assert {:text, laojun, _} = Story.Laojun.step(4, @inner)
    assert laojun =~ "潘桃园"

    assert {:text, guanzhang, _} = Story.Guanzhang.step(0, @inner)
    assert guanzhang =~ "长板桥"

    assert {:text, bizhen, _} = Story.Bizhen.step(0, @inner)
    assert bizhen =~ "只听那那"
  end
end
