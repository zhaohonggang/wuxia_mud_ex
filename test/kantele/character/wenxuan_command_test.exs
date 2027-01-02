defmodule Kantele.Character.WenxuanCommandTest do
  use ExUnit.Case, async: false

  import Ecto.Query
  import Kalevala.ConnTest

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Character.WenxuanCommand
  alias Kantele.World.Analecta
  alias Kantele.World.AnalectaService
  alias Kantele.World.BoardService
  alias Kantele.World.Boards
  alias Kantele.World.GameTime.Calendar

  setup do
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(ExVenture.Repo)
    allow(Kantele.World.AnalectaService)
    allow(Kantele.World.BoardService)
    :ok
  end

  defp allow(name) do
    pid = Process.whereis(name)
    assert is_pid(pid)
    allow_pid(pid, 100)
  end

  # 受监督的 GenServer 跨测试常驻：上一个测试进程退出后，sandbox manager 处理
  # :DOWN 存在竞态；若 allow 早于清理完成会返回 {:already, :allowed} 但仍指向
  # 旧连接，此时需要短暂等待重试直到真正共享本测试的连接。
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

  defp current_year do
    Calendar.real_localtime(System.system_time(:second)).year
  end

  defp player(opts \\ []) do
    vitals = %Vitals{
      jing: 2000,
      jingli: 2000,
      neili: 9000,
      max_neili: 10000,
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

    combat = Kantele.Character.Combat.new()

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "test:room"),
      inventory: [],
      attributes: Keyword.get(opts, :attributes, %{}),
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: combat,
        env: Keyword.get(opts, :env, %{})
      }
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

  defp add_analecta(year, subject, author_name, author_id, content, opts \\ []) do
    :ok =
      AnalectaService.add_analecta(year, %{
        subject: subject,
        author_name: author_name,
        author_id: author_id,
        content: content,
        board: Keyword.get(opts, :board, "留言板"),
        time: Keyword.get(opts, :time, 1_700_000_000)
      })
  end

  # LPC add_time = time()（秒级）；测试用固定 inserted_at 精确控制 add_time 先后。
  defp set_inserted_at(subject, naive_datetime) do
    ExVenture.Repo.update_all(
      from(a in Analecta, where: a.subject == ^subject),
      set: [inserted_at: naive_datetime]
    )
  end

  defp conn_with_board(character, board_key \\ "baituo_b") do
    board = Boards.by_key(board_key)
    item = Boards.item_definition(board)

    instance = %Kalevala.World.Item.Instance{
      id: "test-board-instance",
      item_id: item.id,
      item: item,
      created_at: DateTime.utc_now()
    }

    conn = build_conn(character)
    %{conn | private: Map.put(conn.private, :room, %{item_instances: [instance]})}
  end

  describe "wenxuan 列表与阅读" do
    test "无任何文选时提示还没有文章" do
      conn = WenxuanCommand.run(build_conn(player()), %{"arg" => ""})
      text = strip_ansi(output_text(conn))

      assert text =~ "现在还没有任何文章被收集。"
    end

    test "非法参数在无本年度文选时列出年份提示，而非帮助" do
      conn = WenxuanCommand.run(build_conn(player()), %{"arg" => "foo"})
      text = strip_ansi(output_text(conn))

      assert text =~ "现在还没有任何文章被收集。"
    end

    test "列表按添加顺序升序显示标题与作者" do
      year = current_year()
      add_analecta(year, "第一篇", "李四", "lisi", "内容一")
      add_analecta(year, "第二篇", "王五", "wangwu", "内容二")

      conn = WenxuanCommand.run(build_conn(player()), %{"arg" => ""})
      text = strip_ansi(output_text(conn))

      assert text =~ "炎黃群俠傳(YHMUD)文章选集："
      assert text =~ "年度 #{year} 的文选有："
      assert text =~ "第一篇"
      assert text =~ "李四-lisi"
      assert text =~ "第二篇"
      assert text =~ "王五-wangwu"

      first_pos = :binary.match(text, "第一篇") |> elem(0)
      second_pos = :binary.match(text, "第二篇") |> elem(0)
      assert first_pos < second_pos
    end

    test "按年度与 1-based 序号阅读并更新已读时间" do
      add_analecta(2024, "甲", "甲作者", "jia", "甲正文")
      add_analecta(2024, "乙", "乙作者", "yi", "乙正文")

      p = player()
      conn = WenxuanCommand.run(build_conn(p), %{"arg" => "2024 2"})
      text = strip_ansi(output_text(conn))

      assert text =~ "[  2]"
      assert text =~ "乙"
      assert text =~ "乙作者-yi"
      assert text =~ "乙正文"

      read_map = get_in(conn.private.update_character.meta.env, [:analecta_last_read]) || %{}

      second_time =
        AnalectaService.add_time(Enum.at(AnalectaService.query_analecta_list(2024), 1))

      assert read_map[2024] == second_time
    end

    test "序号超出范围与年度不存在提示" do
      add_analecta(2024, "甲", "甲作者", "jia", "甲正文")

      conn = WenxuanCommand.run(build_conn(player()), %{"arg" => "2024 9"})
      assert strip_ansi(output_text(conn)) =~ "年度 2024 没有 9 这个序号的文选。"

      conn = WenxuanCommand.run(build_conn(player()), %{"arg" => "1999 1"})
      assert strip_ansi(output_text(conn)) =~ "没有 1999 这个年度的文选。"

      conn = WenxuanCommand.run(build_conn(player()), %{"arg" => "1999"})
      assert strip_ansi(output_text(conn)) =~ "没有 1999 这个年度或者本年这个序号的文选。"
    end

    test "new 阅读最早一篇未读并逐篇推进" do
      add_analecta(2024, "一", "甲", "jia", "正文一")
      set_inserted_at("一", ~N[2024-01-01 00:00:00])
      add_analecta(2024, "二", "乙", "yi", "正文二")
      set_inserted_at("二", ~N[2024-01-02 00:00:00])

      p = player()
      conn = WenxuanCommand.run(build_conn(p), %{"arg" => "new 2024"})
      assert strip_ansi(output_text(conn)) =~ "正文一"

      updated = conn.private.update_character
      conn2 = WenxuanCommand.run(build_conn(updated), %{"arg" => "new 2024"})
      assert strip_ansi(output_text(conn2)) =~ "正文二"

      updated2 = conn2.private.update_character
      conn3 = WenxuanCommand.run(build_conn(updated2), %{"arg" => "new 2024"})
      assert strip_ansi(output_text(conn3)) =~ "2024 年没有任何新的文选供你阅读。"
    end
  end

  describe "wenxuan del" do
    test "非巫师无权删除" do
      add_analecta(2024, "甲", "甲作者", "jia", "甲正文")

      conn = WenxuanCommand.run(build_conn(player()), %{"arg" => "del 2024 1"})
      assert strip_ansi(output_text(conn)) =~ "你尚无权力删除文选。"
      assert length(AnalectaService.query_analecta_list(2024)) == 1
    end

    test "巫师按序号删除" do
      add_analecta(2024, "甲", "甲作者", "jia", "甲正文")
      add_analecta(2024, "乙", "乙作者", "yi", "乙正文")

      wizard = player(attributes: %{"wiz_level" => 1})
      conn = WenxuanCommand.run(build_conn(wizard), %{"arg" => "del 2024 1"})
      assert strip_ansi(output_text(conn)) =~ "年度 2024 编号 1 的文选已经被成功删除。"

      remaining = AnalectaService.query_analecta_list(2024)
      assert length(remaining) == 1
      assert hd(remaining).subject == "乙"

      conn = WenxuanCommand.run(build_conn(wizard), %{"arg" => "del 2024 5"})
      assert strip_ansi(output_text(conn)) =~ "没有 2024 这个年度的文选或该年度没有 5 这个序号的文选。"
    end
  end

  describe "wenxuan add" do
    test "非巫师无权添加" do
      conn = WenxuanCommand.run(build_conn(player()), %{"arg" => "add 1 from board"})
      assert strip_ansi(output_text(conn)) =~ "你尚无权力添加文选。"
    end

    test "房间内找不到留言板" do
      wizard = player(attributes: %{"wiz_level" => 1})
      conn = WenxuanCommand.run(build_conn(wizard), %{"arg" => "add 1 from board"})
      assert strip_ansi(output_text(conn)) =~ "这里没有 board 这块留言板。"
    end

    test "从房间留言板按序号添加留言" do
      wizard = player(attributes: %{"wiz_level" => 1}, name: "巫师", id: "wiz")
      conn = conn_with_board(wizard)

      {:ok, _} =
        BoardService.add_note("baituo_b", %{
          title: "留言标题",
          author: "张三-player-1",
          msg: "留言正文"
        })

      conn = WenxuanCommand.run(conn, %{"arg" => "add 1 from board"})
      assert strip_ansi(output_text(conn)) =~ "已经成功的添加了欧阳世家留言板的 1 号留言进入本年度文选。"

      [analecta] = AnalectaService.query_analecta_list(current_year())
      assert analecta.subject == "留言标题"
      assert analecta.author_name == "张三"
      assert analecta.author_id == "player-1"
      assert analecta.content == "留言正文"
      assert analecta.board == "欧阳世家留言板"
      assert analecta.source_board == "baituo_b"
      assert analecta.source_note_index == 1
    end

    test "留言序号不存在" do
      wizard = player(attributes: %{"wiz_level" => 1})
      conn = conn_with_board(wizard)

      conn = WenxuanCommand.run(conn, %{"arg" => "add 1 from board"})
      assert strip_ansi(output_text(conn)) =~ "没有这张留言。"
    end
  end

  describe "wenxuan convert" do
    test "目录不存在与目录存在提示" do
      conn = WenxuanCommand.run(build_conn(player()), %{"arg" => "convert /no/such/dir"})
      assert strip_ansi(output_text(conn)) =~ "没有 /no/such/dir 这个目录可供转换。"

      conn = WenxuanCommand.run(build_conn(player()), %{"arg" => "convert ."})
      assert strip_ansi(output_text(conn)) =~ "mix kantele.import_analecta"
    end
  end

  test "wenxuan 路由解析" do
    {:ok, parsed} = Kantele.Character.Commands.parse("wenxuan 2024")
    assert parsed.module == WenxuanCommand
  end
end
