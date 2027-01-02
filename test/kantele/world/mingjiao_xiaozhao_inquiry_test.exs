defmodule Kantele.World.MingjiaoXiaozhaoInquiryTest do
  @moduledoc """
  UG-05 GAP #949 定向测试：小昭 `kungfu/class/mingjiao/xiaozhao.c:101-140`
  五个函数式 inquiry 的 `say()` / `command("say"/"sigh"/"nod")` 广播与
  `ask_ge` 长诗换行排版。
  
  对应新通用 handler `kind = "lpc_say"`；LPC 五问均不 `write`，只房间广播。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.{PlayerMeta, Stats, Vitals}
  alias Kantele.World.InquiryHandlers.LpcSay
  alias Kantele.World.Loader

  setup_all do
    world = Kantele.World.TestWorld.load()

    xiao =
      Enum.find(world.characters, fn c ->
        c.name == "小昭" and c.room_id == "mingjiao:neishi"
      end) || raise "小昭 not found"

    %{
      configs: %{
        "张无忌" => Map.fetch!(xiao.meta.inquiries, "张无忌"),
        "wuji" => Map.fetch!(xiao.meta.inquiries, "wuji"),
        "倚天剑" => Map.fetch!(xiao.meta.inquiries, "倚天剑"),
        "jian" => Map.fetch!(xiao.meta.inquiries, "jian"),
        "黄金" => Map.fetch!(xiao.meta.inquiries, "黄金"),
        "gold" => Map.fetch!(xiao.meta.inquiries, "gold"),
        "歌" => Map.fetch!(xiao.meta.inquiries, "歌"),
        "ge" => Map.fetch!(xiao.meta.inquiries, "ge"),
        "乾坤大挪移" => Map.fetch!(xiao.meta.inquiries, "乾坤大挪移"),
        "乾坤大挪移心法" => Map.fetch!(xiao.meta.inquiries, "乾坤大挪移心法")
      }
    }
  end

  defp conn do
    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "mingjiao:neishi",
        inventory: [],
        meta: %PlayerMeta{
          vitals: %Vitals{qi: 100},
          stats: %Stats{},
          env: %{gender: "女性", age: 15}
        }
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp data do
    %{
      asker_id: "player:test",
      asker_name: "测试玩家",
      npc_id: "npc:xiaozhao",
      npc_name: "小昭",
      npc_pid: self(),
      npc_room_id: "mingjiao:neishi"
    }
  end

  # Conn.publish_message/5 cons 到表头，故 LPC 输出顺序要 reverse 才是正序。
  defp broadcast_texts(conn) do
    conn.private.channel_changes
    |> Enum.map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.reject(&(&1 == ""))
    |> Enum.reverse()
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %Conn.Text{data: text} -> text
      %Conn.EventText{text: %Conn.Text{data: text}} -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  test "十个 inquiry 键全部切到 lpc_say，raw/command 与 emote 逐字段落位", %{configs: configs} do
    assert map_size(configs) == 10

    for {key, config} <- configs do
      assert config["kind"] == "lpc_say", "#{key} kind"
      assert config["say_mode"] in ["raw", "command"], "#{key} say_mode"
      assert is_list(config["say"]) and length(config["say"]) > 0, "#{key} say"
    end

    wuji = configs["张无忌"]

    assert wuji["say_mode"] == "raw"
    assert wuji["say"] == ["小昭幽幽地说：天涯思君不可忘，东西永隔如参商。{nl}"]
    assert wuji["emote"]["target"] == "{npc_name}看着你，深深地叹了口气。{nl}"
    assert wuji["emote"]["others"] == "{npc_name}看着{name}，深深地叹了口气。{nl}"

    assert configs["wuji"] == wuji

    ge = configs["歌"]

    assert ge["say_mode"] == "raw"
    assert length(ge["say"]) == 8
    assert hd(ge["say"]) == "小昭曼声唱道：{nl}{nl}"
    assert Enum.at(ge["say"], 1) == "世情推物理  人生贵适意{nl}{nl}"
    assert List.last(ge["say"]) == "百岁光阴  七十者稀  急急流年  滔滔逝水{nl}{nl}"
    assert ge["emote"]["target"] == "{npc_name}对着你点了点头。{nl}"
    assert ge["emote"]["others"] == "{npc_name}对着{name}点了点头。{nl}"
    assert configs["ge"] == ge

    for key <- ["倚天剑", "jian", "黄金", "gold"] do
      assert configs[key]["say_mode"] == "command"
    end

    qiankun = configs["乾坤大挪移"]

    assert qiankun["say_mode"] == "command"

    assert qiankun["say"] == [
             "自上代教主阳顶天离奇失踪，乾坤大挪移心法已经失落很久了。",
             "后来张公子才在密道里面找了回来。"
           ]

    assert configs["乾坤大挪移心法"] == qiankun
  end

  test "ask_wuji：sigh 动作（提问者专属文案 + 房间广播）→ say 原文", %{configs: configs} do
    result = LpcSay.run(conn(), configs["张无忌"], data())
    texts = broadcast_texts(result)

    assert texts == [
             "小昭看着测试玩家，深深地叹了口气。\n",
             "小昭幽幽地说：天涯思君不可忘，东西永隔如参商。\n"
           ]

    assert output_text(result) == "小昭看着你，深深地叹了口气。\n"
  end

  test "ask_jian / ask_gold：command(say) 广播，不私发", %{configs: configs} do
    for {key, expected} <- [
          {"倚天剑", "小昭说道：我不知道在哪里...别问我。\n"},
          {"jian", "小昭说道：我不知道在哪里...别问我。\n"},
          {"黄金", "小昭说道：不行啊，这不能随便给人。\n"},
          {"gold", "小昭说道：不行啊，这不能随便给人。\n"}
        ] do
      result = LpcSay.run(conn(), configs[key], data())
      assert broadcast_texts(result) == [expected]
      assert output_text(result) == ""
    end
  end

  test "ask_ge：nod 动作 → 八行诗逐行广播，每行间保留空行", %{configs: configs} do
    result = LpcSay.run(conn(), configs["歌"], data())
    texts = broadcast_texts(result)

    assert length(texts) == 9
    assert Enum.at(texts, 0) == "小昭对着测试玩家点了点头。\n"
    assert Enum.at(texts, 1) == "小昭曼声唱道：\n\n"
    assert Enum.at(texts, 2) == "世情推物理  人生贵适意\n\n"
    assert Enum.at(texts, 3) == "想人间造物搬兴废  吉藏凶 凶藏吉  富贵那能长富贵\n\n"
    assert Enum.at(texts, 4) == "日盈昃  月满亏蚀  地下东南  天高西北  天地尚无完体\n\n"
    assert Enum.at(texts, 5) == "展放愁眉  休争闲气  今日容颜  老于昨日  古往今来  尽须如此\n\n"
    assert Enum.at(texts, 6) == "管他贤的愚的  贫的和富的  到头这一身  难逃那一日\n\n"
    assert Enum.at(texts, 7) == "受用了一朝  一朝便宜\n\n"
    assert Enum.at(texts, 8) == "百岁光阴  七十者稀  急急流年  滔滔逝水\n\n"

    assert output_text(result) == "小昭对着你点了点头。\n"
  end

  test "ask_qiankun：两句 command(say) 顺序与逐字文案", %{configs: configs} do
    for key <- ["乾坤大挪移", "乾坤大挪移心法"] do
      result = LpcSay.run(conn(), configs[key], data())

      assert broadcast_texts(result) == [
               "小昭说道：自上代教主阳顶天离奇失踪，乾坤大挪移心法已经失落很久了。\n",
               "小昭说道：后来张公子才在密道里面找了回来。\n"
             ]

      assert output_text(result) == ""
    end
  end
end
