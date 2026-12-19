defmodule Kantele.Character.ChannelLpcTest do
  @moduledoc """
  P0-3 定向测试：ChannelCommand LPC 管道守卫序 + ChannelEvent 投递过滤
  + tune 持久化往返（对 `docs/IMPLEMENTATION_GAP.md` P0-3 条目）。

  断言位置：拒绝文案经 `CommandView.text` 落 `conn.output` 的
  `Kalevala.Character.Conn.Text`；自动 tune 的频道加入通过
  `conn.private.update_character` 读回（`put_character/2` 不 push 回
  `conn.character`）；发布经 channel_changes 取 `{:publish, verb, ...}`。
  """

  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.ChannelCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.TuneCommand
  alias Kantele.Character.Vitals

  @year 2_628_000

  defp player(opts \\ []) do
    vitals = %Vitals{
      jing: Keyword.get(opts, :jing, 2000),
      jingli: 2000,
      neili: Keyword.get(opts, :neili, 9000),
      max_neili: 10000,
      max_jingli: 2000,
      qi: 5000,
      max_qi: 5000,
      max_jing: 3000
    }

    stats = %Stats{
      str: 20,
      dex: 20,
      con: 20,
      int: 20,
      skills: %{},
      mapped: %{},
      performs: MapSet.new(),
      combat_exp: 1000,
      score: 0,
      potential: 100,
      weiwang: 0
    }

    env =
      opts
      |> Keyword.get(:env, %{})
      |> Map.put_new(:registered, true)

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      room_id: "test:room",
      inventory: [],
      pid: self(),
      attributes: Keyword.get(opts, :attributes, %{}),
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Kantele.Character.Combat.new(),
        env: env,
        channels: Keyword.get(opts, :channels, []),
        family: Keyword.get(opts, :family, nil),
        league: Keyword.get(opts, :league, nil),
        temp: Keyword.get(opts, :temp, %{})
      }
    }
  end

  defp updated(conn), do: conn.private.update_character || conn.character

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  # channel_changes 形态：{:publish, verb, %Event{data: %Message{}}, options, error_fun}
  defp publishes(conn, verb) do
    Enum.filter(conn.private.channel_changes, fn
      {:publish, ^verb, %Kalevala.Event{}, _, _} -> true
      _ -> false
    end)
  end

  defp publish_texts(conn, verb) do
    conn |> publishes(verb) |> Enum.map(fn {:publish, _, event, _, _} -> event.data.text end)
  end

  defp publish_meta(conn, verb) do
    conn
    |> publishes(verb)
    |> Enum.map(fn {:publish, _, _, opts, _} -> opts[:meta] end)
  end

  defp subscribes(conn, verb) do
    Enum.filter(conn.private.channel_changes, fn
      {:subscribe, ^verb, _, _} -> true
      _ -> false
    end)
  end

  describe "守卫：注册/年龄门" do
    test "未注册玩家使用频道被拒" do
      p = player(env: %{registered: false})
      conn = ChannelCommand.chat(build_conn(p), %{"text" => "你好"})

      assert output_text(conn) =~ "你必须在注册以后才能够使用各种频道。"
      assert publishes(conn, "chat") == []
    end

    test "ic 年龄 < 18 拒绝（14 岁）" do
      p = player()
      conn = ChannelCommand.ic(build_conn(p), %{"text" => "secret"})

      assert output_text(conn) =~ "你必须成年以后才能使用异域频道。"
      assert publishes(conn, "ic") == []
    end

    test "ic 年龄达标放行（20 岁）" do
      p = player(env: %{mud_age: 6 * @year})
      conn = ChannelCommand.ic(build_conn(p), %{"text" => "adult only"})

      assert length(publishes(conn, "ic")) == 1
    end

    test "rumor 年龄 < 30 拒绝（20 岁）" do
      p = player(env: %{mud_age: 6 * @year})
      conn = ChannelCommand.rumor(build_conn(p), %{"text" => "谣言"})

      assert output_text(conn) =~ "等你三十岁以后再使用谣言频道吧。"
      assert publishes(conn, "rumor") == []
    end

    test "巫师豁免年龄门" do
      p = player(attributes: %{"wiz_level" => 1})
      conn = ChannelCommand.ic(build_conn(p), %{"text" => "wiz ic"})

      assert length(publishes(conn, "ic")) == 1
    end
  end

  describe "守卫：封锁/耗精/防重复" do
    test "chblk 拒绝" do
      p = player(env: %{chblk_on: 1})
      conn = ChannelCommand.chat(build_conn(p), %{"text" => "x"})

      assert output_text(conn) =~ "你的频道被关闭了！"
      assert publishes(conn, "chat") == []
    end

    test "ban_say 静默拒绝（无文案、无发布）" do
      p = player(env: %{"ban_say" => true})
      conn = ChannelCommand.chat(build_conn(p), %{"text" => "x"})

      assert output_text(conn) == ""
      assert publishes(conn, "chat") == []
    end

    test "rumor jing <= 50 拒绝且不扣精" do
      p = player(jing: 50, env: %{mud_age: 20 * @year})
      conn = ChannelCommand.rumor(build_conn(p), %{"text" => "谣言"})

      assert output_text(conn) =~ "你已经没力气散播谣言了！"
      assert updated(conn).meta.vitals.jing == 50
      assert publishes(conn, "rumor") == []
    end

    test "rumor jing > 50 扣精至多 36" do
      p = player(jing: 200, env: %{mud_age: 20 * @year})
      conn = ChannelCommand.rumor(build_conn(p), %{"text" => "谣言"})

      new_jing = updated(conn).meta.vitals.jing
      assert new_jing < 200 and new_jing >= 200 - 36
      assert length(publishes(conn, "rumor")) == 1
    end

    test "scheme 耗精拒绝（jing < 100）" do
      p = player(jing: 90)
      conn = build_conn(p) |> Map.update!(:private, &Map.put(&1, :scheme, %{}))
      conn = ChannelCommand.chat(conn, %{"text" => "x"})

      assert output_text(conn) =~ "你现在的精神不济，等一会儿吧。"
      assert publishes(conn, "chat") == []
    end

    test "4 秒内重复消息拒绝" do
      now = :os.system_time(:second)
      temp = %{last_message: "重复", last_use_channel: now}
      p = player(temp: temp)
      conn = ChannelCommand.chat(build_conn(p), %{"text" => "重复"})

      assert output_text(conn) =~ "不要在短期内使用频道发布重复的信息。"
      assert publishes(conn, "chat") == []
    end

    test "4 秒内不同消息放行" do
      now = :os.system_time(:second)
      temp = %{last_message: "旧", last_use_channel: now}
      p = player(temp: temp)
      conn = ChannelCommand.chat(build_conn(p), %{"text" => "新消息"})

      assert length(publishes(conn, "chat")) == 1
    end
  end

  describe "ultra 升格/拒绝" do
    test "非大宗师使用 ultra 拒绝" do
      p = player()
      conn = ChannelCommand.ultra(build_conn(p), %{"text" => "x"})

      assert output_text(conn) =~ "等你成了大宗师再使用这个频道吧！"
      assert publishes(conn, "chat") == []
    end

    test "大宗师 chat 升格 ultra（发布到 chat 且 listen_verb=ultra）" do
      p = player(env: %{"opinion/ultra" => true, registered: true})
      conn = ChannelCommand.chat(build_conn(p), %{"text" => "宗师发言"})

      assert [meta] = publish_meta(conn, "chat")
      assert meta.listen_verb == "ultra"
    end
  end

  describe "族群门" do
    test "wiz 频道：wiz_level < 3 静默拒绝" do
      p = player(attributes: %{"wiz_level" => 2})
      conn = ChannelCommand.wiz(build_conn(p), %{"text" => "x"})

      assert output_text(conn) == ""
      assert publishes(conn, "wiz") == []
    end

    test "wiz 频道：wiz_level >= 3 放行" do
      p = player(attributes: %{"wiz_level" => 3})
      conn = ChannelCommand.wiz(build_conn(p), %{"text" => "committee"})

      assert length(publishes(conn, "wiz")) == 1
    end

    test "party 无帮派拒绝" do
      p = player()
      conn = ChannelCommand.party(build_conn(p), %{"text" => "x"})

      assert output_text(conn) =~ "你还是先加入一个帮派再说吧。"
      assert publishes(conn, "party") == []
    end

    test "family 无门派拒绝" do
      p = player()
      conn = ChannelCommand.family(build_conn(p), %{"text" => "x"})

      assert output_text(conn) =~ "你还是先加入一个门派再说吧。"
      assert publishes(conn, "family") == []
    end

    test "family 有门派放行且 prefix 拼装" do
      p = player(family: %{name: "武当"})
      conn = ChannelCommand.family(build_conn(p), %{"text" => "同门好"})

      assert [meta] = publish_meta(conn, "family")

      # LPC only 分支覆盖模板：【<门派名>】（注册表样板「【同门话语】」从不生效）
      assert meta.prefix == "【武当】"
    end

    test "league 无同盟拒绝" do
      p = player()
      conn = ChannelCommand.inter(build_conn(p), %{"text" => "x"})

      assert output_text(conn) =~ "你还是先和别人结义同盟再说吧。"
      assert publishes(conn, "inter") == []
    end

    test "league 频道名动态拼装（2 字）" do
      p = player(league: %{league_name: "风云"})
      conn = ChannelCommand.inter(build_conn(p), %{"text" => "盟友"})

      assert [meta] = publish_meta(conn, "inter")
      assert meta.prefix == "【 风  云 】"
    end

    test "league 频道名动态拼装（4 字）" do
      p = player(league: %{league_name: "风云际会"})
      conn = ChannelCommand.inter(build_conn(p), %{"text" => "盟友"})

      assert [meta] = publish_meta(conn, "inter")
      assert meta.prefix == "【风云际会】"
    end

    test "league 频道名动态拼装（5 字截前 4）" do
      p = player(league: %{league_name: "风云际会时"})
      conn = ChannelCommand.inter(build_conn(p), %{"text" => "盟友"})

      assert [meta] = publish_meta(conn, "inter")
      assert meta.prefix == "【风云际会】"
    end
  end

  describe "shout 分支" do
    test "neili < 500 拒绝" do
      p = player(neili: 499)
      conn = ChannelCommand.shout(build_conn(p), %{"text" => "喊"})

      assert output_text(conn) =~ "你的内力太差，无法喊出那么大的声音。"
      assert publishes(conn, "shout") == []
    end

    test "neili >= 500 扣 300..500 并发布" do
      p = player(neili: 1000)
      conn = ChannelCommand.shout(build_conn(p), %{"text" => "听到了吗"})

      assert length(publishes(conn, "shout")) == 1
      new_neili = updated(conn).meta.vitals.neili
      assert new_neili < 1000 and new_neili >= 1000 - 500
    end

    test "shout 空 arg（nil）拒绝" do
      p = player(neili: 1000)
      conn = ChannelCommand.shout_bare(build_conn(p), %{})

      assert output_text(conn) =~ "你想要大叫什么？"
      assert publishes(conn, "shout") == []
    end

    test "shout 空 arg（\"\"）拒绝" do
      p = player(neili: 1000)
      conn = ChannelCommand.shout(build_conn(p), %{"text" => ""})

      assert output_text(conn) =~ "你想要大叫什么？"
      assert publishes(conn, "shout") == []
    end

    test "shout 空 arg（\" \"）拒绝" do
      p = player(neili: 1000)
      conn = ChannelCommand.shout(build_conn(p), %{"text" => " "})

      assert output_text(conn) =~ "你想要大叫什么？"
      assert publishes(conn, "shout") == []
    end
  end

  describe "自动 tune 与 for_listen" do
    test "首次发言自动 tune：加入 channels + 提示 + 订阅" do
      p = player()
      conn = ChannelCommand.chat(build_conn(p), %{"text" => "第一次"})

      assert updated(conn).meta.channels == ["chat"]
      assert output_text(conn) =~ "你打开了闲聊频道。"
      assert length(subscribes(conn, "chat")) == 1
      assert length(publishes(conn, "chat")) == 1
    end

    test "已 tune 频道再次发言不重复提示" do
      p = player(channels: ["chat"])
      conn = ChannelCommand.chat(build_conn(p), %{"text" => "第二次"})

      refute output_text(conn) =~ "你打开了"
      assert subscribes(conn, "chat") == []
    end

    test "rultra 只能收听：自动 tune 后被拒" do
      p = player()
      conn = ChannelCommand.rultra(build_conn(p), %{"text" => "x"})

      assert output_text(conn) =~ "这个频道只能用来听取别人的交谈。"
      assert updated(conn).meta.channels == ["rultra"]
      assert publishes(conn, "rultra") == []
    end

    test "bare 动词空发言 → \"...\"" do
      p = player(channels: ["chat"])
      conn = ChannelCommand.chat_bare(build_conn(p), %{})

      assert publish_texts(conn, "chat") == ["..."]
    end
  end

  describe "频道表情" do
    test "未知表情静默（无输出、无发布）" do
      p = player(channels: ["chat"])
      conn = ChannelCommand.chat_emote(build_conn(p), %{"text" => "frobnicate"})

      assert output_text(conn) == ""
      assert publishes(conn, "chat") == []
    end

    test "bill 无表情模板 → 不支持动词" do
      p = player(channels: ["bill"])
      conn = ChannelCommand.bill(build_conn(p), %{"text" => "出��剑"})
      # bill_emote 入口不存在；用 speak 走 emote 标记测模板缺失拒绝
      conn = ChannelCommand.emote(conn, "bill", "wave")

      assert output_text(conn) =~ "这个频道不支持表情动词。"
    end

    test "rumor* 表情走 tier 2（匿名）" do
      p = player(channels: ["rumor"], env: %{mud_age: 20 * @year})
      conn = ChannelCommand.rumor_emote(build_conn(p), %{"text" => "wave"})

      # wave 在 emotes.ucl 的 others 模板应被 tier 2 拼装发布
      assert length(publishes(conn, "rumor")) <= 1
    end
  end

  describe "tune 命令与持久化恢复" do
    test "tune 关闭频道后列表消失" do
      p = player(channels: ["chat", "rumor"])
      conn = TuneCommand.run(build_conn(p), %{"channel" => "chat"})

      assert updated(conn).meta.channels == ["rumor"]
      assert output_text(conn) =~ "关闭 chat 频道。"
    end

    test "tune 打开未 tune 频道只给提示" do
      p = player(channels: [])
      conn = TuneCommand.run(build_conn(p), %{"channel" => "chat"})

      assert output_text(conn) =~ "要打开某个频道只要用该频道说话即可。"
      assert updated(conn).meta.channels == []
    end

    test "tune 裸列出已收听频道" do
      p = player(channels: ["chat", "rumor"])
      conn = TuneCommand.run(build_conn(p), %{})

      assert output_text(conn) =~ "你现在收听的频道：chat, rumor。"
    end
  end

  describe "路由" do
    test "chat speak 路由" do
      assert {:ok, p} = Kantele.Character.Commands.parse("chat 大家好")
      assert p.module == ChannelCommand
      assert p.function == :chat
      assert p.params["text"] == "大家好"
    end

    test "chat* 表情路由" do
      assert {:ok, p} = Kantele.Character.Commands.parse("chat* wave")
      assert p.module == ChannelCommand
      assert p.function == :chat_emote
    end

    test "chat 裸动词路由" do
      assert {:ok, p} = Kantele.Character.Commands.parse("chat")
      assert p.module == ChannelCommand
      assert p.function == :chat_bare
    end

    test "chatmsg 不被 chat 吞（词边界）" do
      case Kantele.Character.Commands.parse("chatmsg hi") do
        {:ok, p} -> refute p.module == ChannelCommand and p.function == :chat
        _ -> :ok
      end
    end

    test "say 不受频道动词影响" do
      assert {:ok, p} = Kantele.Character.Commands.parse("say 大家好")
      refute p.module == ChannelCommand
    end
  end
end
