defmodule Kantele.Character.NewsCommandTest do
  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Character.Commands
  alias Kantele.Character.Controllers.NewsEditorController
  alias Kantele.Character.NewsAutoNoticeEvent
  alias Kantele.Character.NewsCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.News
  alias Kantele.World.NewsPrompt
  alias Kantele.World.NewsService

  setup do
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(ExVenture.Repo)
    allow(NewsService)
    :ok
  end

  defp allow(name) do
    pid = Process.whereis(name)
    assert is_pid(pid)
    allow_pid(pid, 100)
  end

  defp allow_pid(_pid, 0), do: flunk("sandbox allow 超时：服务进程未能共享当前测试连接")

  defp allow_pid(pid, attempts) do
    case Ecto.Adapters.SQL.Sandbox.allow(ExVenture.Repo, self(), pid) do
      :ok ->
        :ok

      {:already, :allowed} ->
        Process.sleep(1)
        allow_pid(pid, attempts - 1)
    end
  end

  defp player(opts \\ []) do
    vitals = %Vitals{
      jing: 2000,
      jingli: 2000,
      neili: 9000,
      max_neili: 10_000,
      max_jingli: 2000,
      qi: 5000,
      max_qi: 5000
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

    meta = %PlayerMeta{
      vitals: vitals,
      stats: stats,
      combat: Kantele.Character.Combat.new(),
      env: Keyword.get(opts, :env, %{})
    }

    meta =
      case Keyword.get(opts, :last_news) do
        nil -> meta
        ts -> PlayerMeta.put_temp(meta, "last_news", ts)
      end

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: self(),
      room_id: "test:room",
      inventory: [],
      attributes: Keyword.get(opts, :attributes, %{}),
      meta: meta
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp strip_ansi(text), do: Regex.replace(~r/\e\[[0-9;]*m/, text, "")

  defp add_news(title, author_name, author_id, content, time) do
    {:ok, note} =
      NewsService.add_news(%{
        title: title,
        author_name: author_name,
        author_id: author_id,
        content: content,
        time: time
      })

    note
  end

  defp wizard(opts \\ []) do
    player(Keyword.put(opts, :attributes, %{"wiz_level" => 1}))
  end

  defp release_conn(character) do
    conn = build_conn(character)
    %{conn | private: Map.put(conn.private, :release_server, true)}
  end

  describe "NewsService 存储" do
    test "时间单调递增与 1-based 删除" do
      first = add_news("一", "甲", "jia", "正文一", 1000)
      second = add_news("二", "乙", "yi", "正文二", 1000)

      assert first.time == 1000
      assert second.time == 1001
      assert NewsService.count() == 2

      assert {:ok, note} = NewsService.get_note(2)
      assert note.title == "二"

      assert :ok = NewsService.delete_note(1)
      assert [remaining] = NewsService.all_notes()
      assert remaining.title == "二"
      assert {:error, :not_found} = NewsService.get_note(2)
    end

    test "超过 1000 条按 notes[250..1000] 截断为 751 条" do
      now = System.system_time(:second)

      rows =
        for i <- 1..1000 do
          %{
            title: "旧#{i}",
            author_name: "甲",
            author_id: "jia",
            content: "正文#{i}",
            time: i,
            category: "general",
            inserted_at: NaiveDateTime.truncate(NaiveDateTime.utc_now(), :second),
            updated_at: NaiveDateTime.truncate(NaiveDateTime.utc_now(), :second)
          }
        end

      ExVenture.Repo.insert_all(News, rows)

      {:ok, newest} =
        NewsService.add_news(%{
          title: "新",
          author_name: "乙",
          author_id: "yi",
          content: "最新",
          time: now
        })

      notes = NewsService.all_notes()
      assert length(notes) == 751
      assert hd(notes).title == "旧251"
      assert List.last(notes).id == newest.id
    end
  end

  describe "news 列表与阅读" do
    test "空列表提示并附带格式提示" do
      conn = NewsCommand.run(build_conn(player()), %{"arg" => ""})
      text = strip_ansi(output_text(conn))

      assert text =~ "目前没有任何新闻。"
      assert text =~ "阅读新闻指令格式："
      assert text =~ "搜索新闻指令格式："
    end

    test "默认只显示未读（倒序，遇已读即停），all 显示全部" do
      add_news("第一篇", "甲", "jia", "正文一", 100)
      add_news("第二篇", "乙", "yi", "正文二", 200)

      conn = NewsCommand.run(build_conn(player()), %{"arg" => ""})
      text = strip_ansi(output_text(conn))

      assert text =~ "目前武林中的最新消息如下。"
      assert text =~ "[  2] 第二篇"
      assert text =~ "[  1] 第一篇"
      assert :binary.match(text, "第二篇") |> elem(0) < (:binary.match(text, "第一篇") |> elem(0))

      # 已读第一篇：默认只显示第二篇
      p = player(env: %{last_read_news: 100})
      conn = NewsCommand.run(build_conn(p), %{"arg" => ""})
      text = strip_ansi(output_text(conn))
      assert text =~ "第二篇"
      refute text =~ "第一篇"

      # all 显示全部
      conn = NewsCommand.run(build_conn(p), %{"arg" => "all"})
      text = strip_ansi(output_text(conn))
      assert text =~ "第一篇"
      assert text =~ "第二篇"

      # 全部已读时默认提示没有任何未读过的新闻
      p_all = player(env: %{last_read_news: 200})
      conn = NewsCommand.run(build_conn(p_all), %{"arg" => ""})
      text = strip_ansi(output_text(conn))
      assert text =~ "武林中总共发布过二条新闻，目前没有任何未读过的新闻。"
    end

    test "按序号阅读并更新 last_read_news" do
      add_news("第一篇", "甲", "jia", "正文一", 100)
      add_news("第二篇", "乙", "yi", "正文二", 200)

      conn = NewsCommand.run(build_conn(player()), %{"arg" => "2"})
      text = strip_ansi(output_text(conn))

      assert text =~ "[2] 第二篇"
      assert text =~ "乙-yi"
      assert text =~ "正文二"

      updated = conn.private.update_character
      assert updated.meta.env[:last_read_news] == 200
    end

    test "new/next 推进未读与边界文案" do
      add_news("第一篇", "甲", "jia", "正文一", 100)
      add_news("第二篇", "乙", "yi", "正文二", 200)

      conn = NewsCommand.run(build_conn(wizard()), %{"arg" => "new"})
      assert strip_ansi(output_text(conn)) =~ "正文一"
      updated = conn.private.update_character
      assert updated.meta.env[:last_read_news] == 100

      conn = NewsCommand.run(build_conn(updated), %{"arg" => "next"})
      assert strip_ansi(output_text(conn)) =~ "正文二"
      updated2 = conn.private.update_character
      assert updated2.meta.env[:last_read_news] == 200

      conn = NewsCommand.run(build_conn(updated2), %{"arg" => "new"})
      assert strip_ansi(output_text(conn)) =~ "没有这条新闻。"

      conn = NewsCommand.run(build_conn(player()), %{"arg" => "abc"})
      assert strip_ansi(output_text(conn)) =~ "你要读第几条新闻？"

      conn = NewsCommand.run(build_conn(player()), %{"arg" => "9"})
      assert strip_ansi(output_text(conn)) =~ "没有这条新闻。"
    end
  end

  describe "news 冷却" do
    test "非巫师 3 秒内二次调用被拒，巫师不受限" do
      p = player(last_news: System.system_time(:second))
      conn = NewsCommand.run(build_conn(p), %{"arg" => ""})
      assert output_text(conn) =~ "系统气喘嘘地叹道：慢慢来 ...."

      w = wizard(last_news: System.system_time(:second))
      conn = NewsCommand.run(build_conn(w), %{"arg" => ""})
      refute output_text(conn) =~ "慢慢来"
    end
  end

  describe "news search" do
    test "按标题/作者/内容搜索与无结果/非法字段文案" do
      add_news("转世系统说明", "张三", "zhangsan", "内容一", 100)
      add_news("门派更新", "李四", "lisi", "包含转世系统关键字", 200)

      conn = NewsCommand.run(build_conn(player()), %{"arg" => "search title 转世"})
      text = strip_ansi(output_text(conn))
      assert text =~ "根据 转世 搜索 标题 得到如下符合条件新闻："
      assert text =~ "[  1] 转世系统说明"
      refute text =~ "门派更新"

      conn = NewsCommand.run(build_conn(player()), %{"arg" => "search author 李四"})
      assert strip_ansi(output_text(conn)) =~ "李四-lisi"

      conn = NewsCommand.run(build_conn(player()), %{"arg" => "find document 关键字"})
      text = strip_ansi(output_text(conn))
      assert text =~ "根据 关键字 搜索 内容 得到如下符合条件新闻："
      assert text =~ "[  2] 门派更新"

      conn = NewsCommand.run(build_conn(player()), %{"arg" => "search title 不存在"})
      assert strip_ansi(output_text(conn)) =~ "根据 不存在 搜索 标题 没有找到符合要求的新闻。"

      conn = NewsCommand.run(build_conn(player()), %{"arg" => "search foo 转世"})
      assert strip_ansi(output_text(conn)) =~ "你只能搜索标题(title)、作者(author)、内容(document)。"

      conn = NewsCommand.run(build_conn(player()), %{"arg" => "search"})
      assert strip_ansi(output_text(conn)) =~ "你要读第几条新闻？"
    end

    test "超过 100 条匹配时截断并提示" do
      rows =
        for i <- 1..101 do
          %{
            title: "搜索目标#{i}",
            author_name: "甲",
            author_id: "jia",
            content: "正文",
            time: i,
            category: "general",
            inserted_at: NaiveDateTime.truncate(NaiveDateTime.utc_now(), :second),
            updated_at: NaiveDateTime.truncate(NaiveDateTime.utc_now(), :second)
          }
        end

      ExVenture.Repo.insert_all(News, rows)

      conn = NewsCommand.run(build_conn(player()), %{"arg" => "search title 搜索目标"})
      text = strip_ansi(output_text(conn))
      assert text =~ "只显示一百条新闻"
      # LPC 从最新向旧遍历，累计到 100 条即停：显示 [101]..[2]，不含 [1]
      assert text =~ "[101] 搜索目标101"
      assert text =~ "[  2] 搜索目标2"
      refute text =~ "[  1] 搜索目标1"
    end
  end

  describe "news discard" do
    test "参数/范围/权限与成功文案" do
      add_news("一", "张三", "player-1", "正文一", 100)

      conn = NewsCommand.run(build_conn(player()), %{"arg" => "discard abc"})
      assert strip_ansi(output_text(conn)) =~ "你想去掉拿一条新闻？"

      conn = NewsCommand.run(build_conn(player()), %{"arg" => "discard 9"})
      assert strip_ansi(output_text(conn)) =~ "没有这条新闻。"

      other = player(name: "李四", id: "lisi")
      conn = NewsCommand.run(build_conn(other), %{"arg" => "discard 1"})
      assert strip_ansi(output_text(conn)) =~ "只有天神才能去掉他人发布的新闻。"
      assert NewsService.count() == 1

      admin = player(name: "天神", id: "admin", attributes: %{"wiz_level" => 3})
      conn = NewsCommand.run(build_conn(admin), %{"arg" => "discard 1"})
      assert strip_ansi(output_text(conn)) =~ "你删除了第 1 条新闻。"
      assert NewsService.count() == 0

      add_news("二", "张三", "player-1", "正文二", 200)
      conn = NewsCommand.run(build_conn(player()), %{"arg" => "del 1"})
      assert strip_ansi(output_text(conn)) =~ "你删除了第 1 条新闻。"
      assert NewsService.count() == 0
    end
  end

  describe "news post" do
    test "发布站点/巫师门槛" do
      conn = NewsCommand.run(build_conn(wizard()), %{"arg" => "post 标题"})
      assert strip_ansi(output_text(conn)) =~ "只有在版本发布的站点才能发布新闻。"

      conn = NewsCommand.run(release_conn(player()), %{"arg" => "post 标题"})
      assert strip_ansi(output_text(conn)) =~ "只有巫师才能发布新闻。"
    end

    test "进入编辑器、签名、完成写入与取消" do
      p = wizard(env: %{"sign1" => "——$HIW$张三$NOR$"})
      conn = release_conn(p)

      conn = NewsCommand.run(conn, %{"arg" => "post 测试标题"})
      assert conn.private.next_controller == NewsEditorController
      assert strip_ansi(conn.private.news_editor.title) == "测试标题"

      conn = NewsEditorController.recv(conn, "第一行")
      conn = NewsEditorController.recv(conn, "第二行")
      conn = NewsEditorController.recv(conn, ".")

      assert output_text(conn) =~ "新闻发布完毕。"

      [note] = NewsService.all_notes()
      assert strip_ansi(note.title) == "测试标题"
      assert note.author_name == "张三"
      assert note.author_id == "player-1"
      assert note.content =~ "第一行\n第二行\n"
      assert strip_ansi(note.content) =~ "——张三"

      # 取消不保存
      conn = release_conn(wizard())
      conn = NewsCommand.run(conn, %{"arg" => "post 取消标题"})
      conn = NewsEditorController.recv(conn, "正文")
      conn = NewsEditorController.recv(conn, "~q")
      assert output_text(conn) =~ "输入取消。"
      assert length(NewsService.all_notes()) == 1
    end

    test "标题颜色转换与 with 指定签名编号" do
      p = wizard(env: %{"sign2" => "$HIG$签名二$NOR$"})
      conn = release_conn(p)

      conn = NewsCommand.run(conn, %{"arg" => "post $RED$标题$NOR$ with 2"})
      assert conn.private.next_controller == NewsEditorController
      assert conn.private.news_editor.title == "\e[31m标题\e[0m\e[0m"
      assert conn.private.news_editor.sign_index == 2

      conn = NewsEditorController.recv(conn, "正文")
      conn = NewsEditorController.recv(conn, ".")
      assert output_text(conn) =~ "新闻发布完毕。"

      [note] = NewsService.all_notes()
      assert strip_ansi(note.content) =~ "签名二"
    end
  end

  describe "NewsPrompt 登录提示" do
    test "首次登录欢迎并写入 last_read_news" do
      {text, updated} = NewsPrompt.on_login(player())

      assert strip_ansi(text) =~ "欢迎您进入炎黃群俠傳"
      assert strip_ansi(text) =~ "今后请使用 news 命令查阅发布的新闻信息。"
      assert is_integer(updated.meta.env[:last_read_news])
      assert updated.meta.env[:last_read_news] > 0
    end

    test "已有记录：无未读与有未读提示" do
      add_news("一", "甲", "jia", "正文一", 100)
      add_news("二", "乙", "yi", "正文二", 200)
      add_news("三", "丙", "bing", "正文三", 300)

      {text_none, _} = NewsPrompt.on_login(player(env: %{last_read_news: 300}))
      assert strip_ansi(text_none) =~ "你目前没有未曾阅读过的新闻。"

      {text_two, _} = NewsPrompt.on_login(player(env: %{last_read_news: 100}))
      assert strip_ansi(text_two) =~ "你目前一共有二条新闻还没有阅读，请使用(news)命令阅读。"
    end
  end

  describe "NewsAutoNoticeEvent 离线新闻定时提醒" do
    test "character/news_auto_notice 经玩家 Events 路由派发" do
      add_news("第一篇", "甲", "jia", "正文一", 100)
      add_news("第二篇", "乙", "yi", "正文二", 200)

      conn = build_conn(player(env: %{last_read_news: 100}))

      result =
        Kantele.Character.Events.call(conn, %Kalevala.Event{
          topic: "character/news_auto_notice",
          data: %{}
        })

      assert strip_ansi(output_text(result)) =~ "正文二"
    end

    test "展示最早未读并推进 last_read_news" do
      add_news("第一篇", "甲", "jia", "正文一", 100)
      add_news("第二篇", "乙", "yi", "正文二", 200)
      add_news("第三篇", "丙", "bing", "正文三", 300)

      conn = NewsAutoNoticeEvent.step(build_conn(player(env: %{last_read_news: 100})), %{})
      text = strip_ansi(output_text(conn))

      assert text =~ "在你离线期间「炎黄群侠传之炎黄武魂」有过更新，请认真阅读以下新闻。"
      assert text =~ "[2] 第二篇"
      assert text =~ "正文二"
      refute text =~ "正文三"

      updated = conn.private.update_character
      assert updated.meta.env[:last_read_news] == 200
    end

    test "全部已读或无新闻时不输出不推进" do
      add_news("第一篇", "甲", "jia", "正文一", 100)

      conn = NewsAutoNoticeEvent.step(build_conn(player(env: %{last_read_news: 100})), %{})
      assert output_text(conn) == ""
      assert conn.private.update_character == nil
    end

    test "block_msg/all 或非活体时本次不显示也不推进" do
      add_news("第一篇", "甲", "jia", "正文一", 100)
      add_news("第二篇", "乙", "yi", "正文二", 200)

      p = player(env: %{last_read_news: 100})
      p = %{p | meta: PlayerMeta.put_temp(p.meta, "block_msg/all", 1)}

      conn = NewsAutoNoticeEvent.step(build_conn(p), %{})
      assert output_text(conn) == ""
      assert conn.private.update_character == nil
    end
  end

  test "news 路由解析" do
    {:ok, parsed} = Commands.parse("news new")
    assert parsed.module == NewsCommand
  end
end
