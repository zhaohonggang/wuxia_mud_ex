defmodule Kantele.World.BoardSystemTest do
  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Character.Controllers.BoardEditorController
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.BoardDisplay
  alias Kantele.World.BoardService
  alias Kantele.World.Boards
  alias Kantele.World.ItemActionDispatcher

  setup do
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(ExVenture.Repo)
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

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "baituo:dating"),
      inventory: [],
      attributes: Keyword.get(opts, :attributes, %{}),
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Kantele.Character.Combat.new(),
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

  defp board_item(board_key) do
    board = Boards.by_key(board_key)
    Boards.item_definition(board)
  end

  defp conn_with_board(character, board_key \\ "baituo_b") do
    item = board_item(board_key)

    instance = %Kalevala.World.Item.Instance{
      id: "test-board-instance",
      item_id: item.id,
      item: item,
      created_at: DateTime.utc_now()
    }

    conn = build_conn(character)
    %{conn | private: Map.put(conn.private, :room, %{item_instances: [instance]})}
  end

  describe "Boards 目录" do
    test "全量 62 块留言板含 mudren_b/wiz_b" do
      boards = Boards.all()
      assert length(boards) == 62
      assert Enum.any?(boards, &(&1.key == "mudren_b"))
      assert Enum.any?(boards, &(&1.key == "wiz_b"))
      assert Enum.any?(boards, &(&1.key == "honghua_b" and &1.board_id == "soo_b"))
    end

    test "目录带 aliases 与 description" do
      baituo = Boards.by_key("baituo_b")
      assert baituo.aliases == ["board"]
      assert baituo.description =~ "欧阳世家"
      assert baituo.location == "baituo:dating"

      wiz = Boards.by_key("wiz_b")
      assert wiz.aliases == ["wall"]
      assert wiz.name == "九天黄金壁"
    end

    test "attach 注入物品定义与房间实例" do
      world = %Kantele.World{
        rooms: [%{id: "baituo:dating", item_instances: []}],
        items: []
      }

      attached = Boards.attach(world)
      assert length(attached.items) == 62

      [room] = attached.rooms

      assert Enum.any?(room.item_instances, fn inst ->
               inst.item_id == "board:baituo_b"
             end)
    end
  end

  describe "BoardService 留言存取" do
    test "留言时间单调递增" do
      {:ok, first} = BoardService.add_note("baituo_b", %{title: "一", author: "甲-jia", msg: "正文一"})

      {:ok, second} = BoardService.add_note("baituo_b", %{title: "二", author: "乙-yi", msg: "正文二"})

      assert second.time > first.time
      assert length(BoardService.notes("baituo_b")) == 2
    end

    test "空标题归一化为无标题" do
      {:ok, note} = BoardService.add_note("baituo_b", %{title: "   ", author: "甲-jia", msg: "x"})
      assert note.title == "无标题"
    end

    test "超容量截断（LPC notes[capacity/2..capacity]）" do
      # liuxi_b 容量 40；写入 41 条后保留 40 - 20 + 1 = 21 条
      for i <- 1..41 do
        {:ok, _} =
          BoardService.add_note("liuxi_b", %{
            title: "标题#{i}",
            author: "甲-jia",
            msg: "正文#{i}"
          })
      end

      notes = BoardService.notes("liuxi_b")
      assert length(notes) == 21
      assert hd(notes).title == "标题21"
      assert List.last(notes).title == "标题41"
    end

    test "按 1-based 序号读取与删除" do
      {:ok, _} = BoardService.add_note("baituo_b", %{title: "一", author: "甲-jia", msg: "正文一"})
      {:ok, _} = BoardService.add_note("baituo_b", %{title: "二", author: "乙-yi", msg: "正文二"})

      assert {:ok, note} = BoardService.get_note("baituo_b", 2)
      assert note.title == "二"
      assert {:error, :not_found} = BoardService.get_note("baituo_b", 3)

      assert :ok = BoardService.delete_note("baituo_b", 1)
      assert [remaining] = BoardService.notes("baituo_b")
      assert remaining.title == "二"
    end
  end

  describe "留言板动作 post" do
    test "无标题提示" do
      conn = ItemActionDispatcher.dispatch(conn_with_board(player()), "post")
      assert {:handled, conn} = conn
      assert output_text(conn) =~ "留言请指定一个标题。"
    end

    test "进入编辑器并保存正文（含签名）" do
      p = player(env: %{"sign1" => "——$HIW$张三$NOR$"})
      conn = conn_with_board(p)

      assert {:handled, conn} = ItemActionDispatcher.dispatch(conn, "post 测试标题")
      assert conn.private.next_controller == BoardEditorController
      assert conn.private.board_editor.title == "测试标题"

      conn = BoardEditorController.recv(conn, "第一行")
      conn = BoardEditorController.recv(conn, "第二行")
      conn = BoardEditorController.recv(conn, ".")
      assert output_text(conn) =~ "留言完毕。"

      [note] = BoardService.notes("baituo_b")
      assert note.title == "测试标题"
      assert note.author == "张三-player-1"
      assert note.msg =~ "第一行\n第二行\n"
      assert strip_ansi(note.msg) =~ "——张三"
      refute conn.private.next_controller == nil
    end

    test "取消编辑不保存" do
      conn = conn_with_board(player())
      assert {:handled, conn} = ItemActionDispatcher.dispatch(conn, "post 标题")
      conn = BoardEditorController.recv(conn, "正文")
      conn = BoardEditorController.recv(conn, "~q")

      assert output_text(conn) =~ "输入取消。"
      assert BoardService.notes("baituo_b") == []
    end
  end

  describe "留言板动作 read" do
    test "空留言板、缺参数与非法编号提示" do
      conn = conn_with_board(player())
      {:handled, conn} = ItemActionDispatcher.dispatch(conn, "read 1")
      assert output_text(conn) =~ "留言板上目前没有任何留言。"

      {:ok, _} = BoardService.add_note("baituo_b", %{title: "一", author: "甲-jia", msg: "正文一"})

      conn = conn_with_board(player())
      {:handled, conn} = ItemActionDispatcher.dispatch(conn, "read")
      assert output_text(conn) =~ "指令格式：read <留言编号>|new|next"

      conn = conn_with_board(player())
      {:handled, conn} = ItemActionDispatcher.dispatch(conn, "read 5")
      assert output_text(conn) =~ "没有这张留言。"

      conn = conn_with_board(player())
      {:handled, conn} = ItemActionDispatcher.dispatch(conn, "read abc")
      assert output_text(conn) =~ "你要读第几张留言？"
    end

    test "按编号阅读并更新 board_last_read" do
      {:ok, _} = BoardService.add_note("baituo_b", %{title: "一", author: "甲-jia", msg: "正文一"})
      {:ok, second} = BoardService.add_note("baituo_b", %{title: "二", author: "乙-yi", msg: "正文二"})

      conn = conn_with_board(player())
      {:handled, conn} = ItemActionDispatcher.dispatch(conn, "read 2")
      text = strip_ansi(output_text(conn))

      assert text =~ "[2] 二"
      assert text =~ "乙-yi"
      assert text =~ "正文二"

      updated = conn.private.update_character
      assert Boards.board_last_read(updated, "baituo_b") == second.time
    end

    test "new/next 读取下一条未读，全部已读后提示没有这张留言" do
      {:ok, first} = BoardService.add_note("baituo_b", %{title: "一", author: "甲-jia", msg: "正文一"})
      {:ok, second} = BoardService.add_note("baituo_b", %{title: "二", author: "乙-yi", msg: "正文二"})

      conn = conn_with_board(player())
      {:handled, conn} = ItemActionDispatcher.dispatch(conn, "read new")
      assert strip_ansi(output_text(conn)) =~ "正文一"
      updated = conn.private.update_character
      assert Boards.board_last_read(updated, "baituo_b") == first.time

      conn = conn_with_board(updated)
      {:handled, conn} = ItemActionDispatcher.dispatch(conn, "read next")
      assert strip_ansi(output_text(conn)) =~ "正文二"
      updated2 = conn.private.update_character
      assert Boards.board_last_read(updated2, "baituo_b") == second.time

      conn = conn_with_board(updated2)
      {:handled, conn} = ItemActionDispatcher.dispatch(conn, "read new")
      assert output_text(conn) =~ "没有这张留言。"
    end

    test "noname_room 非巫师不可读" do
      {:ok, _} = BoardService.add_note("noname_b", %{title: "一", author: "甲-jia", msg: "正文一"})

      conn = conn_with_board(player(room_id: "wizard:noname_room"), "noname_b")
      {:handled, conn} = ItemActionDispatcher.dispatch(conn, "read 1")
      assert output_text(conn) =~ "该留言版只有巫师才能查阅。"

      wizard =
        player(
          room_id: "wizard:noname_room",
          attributes: %{"wiz_level" => 1}
        )

      conn = conn_with_board(wizard, "noname_b")
      {:handled, conn} = ItemActionDispatcher.dispatch(conn, "read 1")
      assert strip_ansi(output_text(conn)) =~ "正文一"
    end
  end

  describe "留言板动作 discard" do
    test "非法参数与不存在编号" do
      conn = conn_with_board(player())
      {:handled, conn} = ItemActionDispatcher.dispatch(conn, "discard")
      assert output_text(conn) =~ "指令格式：discard <留言编号>"

      {:handled, conn} = ItemActionDispatcher.dispatch(conn, "discard 1")
      assert output_text(conn) =~ "没有这张留言。"
    end

    test "仅作者或 arch/admin 可删" do
      {:ok, _} =
        BoardService.add_note("baituo_b", %{title: "一", author: "张三-player-1", msg: "正文一"})

      conn = conn_with_board(player(name: "李四", id: "lisi"))
      {:handled, conn} = ItemActionDispatcher.dispatch(conn, "discard 1")
      assert output_text(conn) =~ "这个留言不是你写的。"

      conn = conn_with_board(player(name: "张三", id: "player-1"))
      {:handled, conn} = ItemActionDispatcher.dispatch(conn, "discard 1")
      assert output_text(conn) =~ "删除第 1 号留言....Ok。"
      assert BoardService.notes("baituo_b") == []

      {:ok, _} =
        BoardService.add_note("baituo_b", %{title: "二", author: "张三-player-1", msg: "正文二"})

      arch = player(name: "巫师", id: "wiz", attributes: %{"wiz_level" => 2})
      conn = conn_with_board(arch)
      {:handled, conn} = ItemActionDispatcher.dispatch(conn, "discard 1")
      assert output_text(conn) =~ "删除第 1 号留言....Ok。"
      assert BoardService.notes("baituo_b") == []
    end
  end

  describe "BoardDisplay" do
    test "short_text 显示留言数与未读数" do
      item = board_item("baituo_b")

      assert BoardDisplay.short_text(item, player()) == "欧阳世家留言板 [ 没有任何留言 ]"

      {:ok, first} = BoardService.add_note("baituo_b", %{title: "一", author: "甲-jia", msg: "正文一"})

      {:ok, _second} =
        BoardService.add_note("baituo_b", %{title: "二", author: "乙-yi", msg: "正文二"})

      text = strip_ansi(BoardDisplay.short_text(item, player()))
      assert text == "欧阳世家留言板 [ 2 张留言，2 张未读]"

      read_player = player()

      read_player = %{
        read_player
        | meta: %{read_player.meta | env: %{board_last_read: %{"baituo_b" => first.time}}}
      }

      text2 = strip_ansi(BoardDisplay.short_text(item, read_player))
      assert text2 == "欧阳世家留言板 [ 2 张留言，1 张未读]"
    end

    test "long_text 显示使用说明与留言列表" do
      item = board_item("baituo_b")
      assert BoardDisplay.long_text(item, player(), "baituo:dating") =~ "这是一个供欧阳世家弟子交流的留言板。"
      refute BoardDisplay.long_text(item, player(), "baituo:dating") =~ "使用方法"

      {:ok, _} = BoardService.add_note("baituo_b", %{title: "一", author: "甲-jia", msg: "正文一"})

      text = strip_ansi(BoardDisplay.long_text(item, player(), "baituo:dating"))
      assert text =~ "留言版的使用方法请见 help board。"
      assert text =~ "[ 1]  一"
      assert text =~ "甲-jia"

      assert BoardDisplay.long_text(
               item,
               player(room_id: "wizard:noname_room"),
               "wizard:noname_room"
             ) =~
               "该留言版只有巫师才能查阅。"
    end
  end
end
