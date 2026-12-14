defmodule Kantele.Character.SecurityCommandTest do
  @moduledoc """
  Task #8 W3：ban/blockade/kickout/wizlock/board 的安全管理命令测试。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Character
  alias Kalevala.Character.Conn
  alias Kantele.Admin.SecurityState
  alias Kantele.Character.{AdminKickoutEvent, BanCommand, Commands, PlayerMeta, SecurityCommand}

  defp player(opts) do
    %Character{
      id: Keyword.get(opts, :id, "w3-player"),
      name: Keyword.get(opts, :name, "张三"),
      pid: Keyword.get(opts, :pid, self()),
      room_id: Keyword.get(opts, :room_id, "test:w3:room"),
      attributes: %{"wiz_level" => Keyword.get(opts, :wiz_level, 0)},
      meta: %PlayerMeta{}
    }
  end

  defp arch(opts \\ []), do: player(Keyword.merge([wiz_level: 2], opts))
  defp admin(opts \\ []), do: player(Keyword.merge([wiz_level: 3], opts))
  defp mortal(opts \\ []), do: player(Keyword.merge([wiz_level: 0], opts))

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp with_private(conn, key, value) do
    Map.put(conn, :private, Map.put(conn.private || %{}, key, value))
  end

  setup do
    ban_file = Path.join(System.tmp_dir!(), "w3_ban_#{System.unique_integer([:positive])}")
    boards_file = Path.join(System.tmp_dir!(), "w3_boards_#{System.unique_integer([:positive])}")
    log_file = Path.join(System.tmp_dir!(), "w3_kickout_#{System.unique_integer([:positive])}")

    File.write!(boards_file, Jason.encode!(build_boards(), pretty: true))

    wizlock = SecurityState.wizlock()
    madlock = SecurityState.madlock?()

    on_exit(fn ->
      Enum.each([ban_file, boards_file, log_file], &File.rm/1)
      SecurityState.set_wizlock(wizlock)
      SecurityState.set_madlock(madlock)
    end)

    {:ok, ban_file: ban_file, boards_file: boards_file, log_file: log_file}
  end

  defp build_boards do
    [
      %{
        key: "player_b",
        name: "江湖恩怨留言板",
        location: "test:w3:room",
        board_id: "player_b",
        capacity: 100
      },
      %{key: "bug_b", name: "BUG 留言版", location: "", board_id: "bug_b", capacity: 100}
    ]
  end

  describe "路由与权限" do
    test "W3 四个新动词命中 SecurityCommand，ban 仍走 BanCommand 分流" do
      for verb <- ["blockade", "kickout", "wizlock", "board"] do
        assert {:ok, parsed} = Commands.parse(verb)
        assert parsed.module == SecurityCommand, "#{verb} 路由错误"
      end

      assert {:ok, parsed} = Commands.parse("ban + 1.2.3.4")
      assert parsed.module == BanCommand
    end

    test "arch 以上才可通过 ban/kickout/wizlock/board，失败时 LPC 静默返回" do
      conn = build_conn(mortal())

      assert output_text(SecurityCommand.ban(conn, %{})) == ""
      assert output_text(SecurityCommand.kickout(conn, %{"arg" => "李四"})) == ""
      assert output_text(SecurityCommand.wizlock(conn, %{"arg" => "player"})) == ""
      assert output_text(SecurityCommand.board(conn, %{})) == ""
    end

    test "blockade 权限失败有 LPC 文案" do
      conn = build_conn(player(wiz_level: 1)) |> SecurityCommand.blockade(%{})

      assert output_text(conn) == "只有 (arch) 以上的巫师才能封住时空\n"
    end
  end

  describe "ban" do
    test "无参列出空名单", %{ban_file: ban_file} do
      conn = build_conn(arch()) |> with_private(:ban_file, ban_file)
      conn = SecurityCommand.ban(conn, %{})

      assert output_text(conn) == "现在没有禁止任何IP上本站点。\n"
    end

    test "增删 IP 与 C 段并持久化", %{ban_file: ban_file} do
      conn = build_conn(arch()) |> with_private(:ban_file, ban_file)

      conn = SecurityCommand.ban(conn, %{"arg" => "+ 192.168.1.2"})
      assert output_text(conn) == "Ok.\n"
      assert SecurityState.ban_sites(file: ban_file) == ["192.168.1.2"]

      conn = build_conn(arch()) |> with_private(:ban_file, ban_file)
      _conn = SecurityCommand.ban(conn, %{"arg" => "+ 10.0.0.*"})
      assert SecurityState.ban_sites(file: ban_file) == ["192.168.1.2", "10.0.0.*"]

      assert SecurityState.banned?("10.0.0.77", file: ban_file)
      refute SecurityState.banned?("10.0.1.77", file: ban_file)

      conn = build_conn(arch()) |> with_private(:ban_file, ban_file)
      conn = SecurityCommand.ban(conn, %{"arg" => "- 192.168.1.2"})
      assert output_text(conn) == ""
      assert SecurityState.ban_sites(file: ban_file) == ["10.0.0.*"]
    end

    test "非法网段与格式提示", %{ban_file: ban_file} do
      conn = build_conn(arch()) |> with_private(:ban_file, ban_file)

      assert output_text(SecurityCommand.ban(conn, %{"arg" => "+ example.com"})) ==
               "你只能禁止一个IP地址或是一个C类网段(?.?.?.*)地址。\n"

      assert output_text(SecurityCommand.ban(conn, %{"arg" => "random"})) ==
               "指令格式：ban [+|- site]\n"
    end

    test "arch 玩家通过 BanCommand 分流到安全 ban", %{ban_file: ban_file} do
      conn =
        build_conn(arch())
        |> with_private(:ban_file, ban_file)
        |> BanCommand.run(%{"rest" => "+ 8.8.8.8"})

      assert output_text(conn) == "Ok.\n"
      assert SecurityState.banned?("8.8.8.8", file: ban_file)
    end
  end

  describe "blockade" do
    test "保存全部角色，设置 madlock 并广播系统文案" do
      targets = [player(id: "a", pid: self()), player(id: "b", pid: self())]
      saved = :ets.new(:w3_saved, [:set, :public])

      conn =
        build_conn(arch(name: "无痕"))
        |> with_private(:security_targets, targets)
        |> with_private(:security_saver, fn character ->
          :ets.insert(saved, {character.id, true})
          :ok
        end)

      conn = SecurityCommand.blockade(conn, %{})
      text = output_text(conn)

      assert text =~ "处理中："
      assert text =~ "成功的封住了时空。"
      assert SecurityState.madlock?()
      assert :ets.lookup(saved, "a") == [{"a", true}]
      assert_receive {:room_message, broadcast}
      assert broadcast =~ "无痕正在封锁时空."
      assert broadcast =~ "严酷的考验就要来临"

      :ets.delete(saved)
    end

    test "任一保存失败则解锁并报失败" do
      target = player(id: "bad")

      conn =
        build_conn(admin())
        |> with_private(:security_targets, [target])
        |> with_private(:security_saver, fn _ -> :error end)

      conn = SecurityCommand.blockade(conn, %{})

      assert output_text(conn) =~ "时空封锁失败了！！"
      refute SecurityState.madlock?()
    end
  end

  describe "kickout" do
    test "无参/自己/更高级目标/非玩家分别返回 LPC 文案" do
      conn = build_conn(arch())

      assert output_text(SecurityCommand.kickout(conn, %{})) == "你要踢谁？\n"

      assert output_text(SecurityCommand.kickout(conn, %{"arg" => "张三"})) ==
               "你的大脑是不是进了水？\n"

      higher = player(id: "higher", name: "李四", wiz_level: 3)
      conn = build_conn(arch()) |> with_private(:room, %{characters: [higher]})

      assert output_text(SecurityCommand.kickout(conn, %{"arg" => "李四"})) ==
               "“当啷”的一声，你踢到铁板。\n"

      npc = %{player(id: "npc", name: "小二") | meta: %{}}
      conn = build_conn(arch()) |> with_private(:room, %{characters: [npc]})

      assert output_text(SecurityCommand.kickout(conn, %{"arg" => "小二"})) ==
               "你只能把玩家踢出去。\n"
    end

    test "成功时发 admin/kickout 事件并广播 rumor" do
      target = player(id: "target", name: "李四")

      conn =
        build_conn(arch(name: "无痕"))
        |> with_private(:room, %{characters: [target]})
        |> with_private(:rumor_announcer, fn channel, text ->
          send(self(), {:announce, channel, text})
        end)

      conn = SecurityCommand.kickout(conn, %{"arg" => "李四"})

      assert output_text(conn) == "你把李四踢了出去！\n"
      assert_receive %Kalevala.Event{topic: "admin/kickout", data: %{from: "无痕"}}
      assert_receive {:announce, "rumor", text}
      assert text =~ "李四被无痕踢出了泥潭"
    end

    test "目标事件落盘、显示文案并断线", %{log_file: log_file} do
      conn =
        build_conn(player(name: "李四"))
        |> with_private(:kickout_log_file, log_file)
        |> AdminKickoutEvent.run(%{data: %{from: "无痕"}})

      assert output_text(conn) == "你被无痕踢了出去。\n"
      assert conn.private.halt? == true
      assert File.read!(log_file) =~ "无痕 kickout 李四"
    end
  end

  describe "wizlock" do
    test "数字与名称都按 LPC 等级刻度解析" do
      assert SecurityState.parse_level("3") == {:ok, 3}
      assert SecurityState.parse_level("(arch)") == {:ok, 4}
      assert SecurityState.parse_level("admin") == {:ok, 5}
      assert SecurityState.parse_level("(player)") == {:ok, 0}
      assert SecurityState.parse_level("bogus") == :error
    end

    test "arch 不能设定比自己等级更高的锁，admin 可以" do
      arch_conn = build_conn(arch())

      assert output_text(SecurityCommand.wizlock(arch_conn, %{"arg" => "admin"})) ==
               "上线权限设定失败。\n"

      assert SecurityState.wizlock() == 0

      admin_conn = build_conn(admin())
      assert output_text(SecurityCommand.wizlock(admin_conn, %{"arg" => "arch"})) == "Ok.\n"
      assert SecurityState.wizlock() == 4
    end

    test "无参给格式提示" do
      assert output_text(SecurityCommand.wizlock(build_conn(arch()), %{})) ==
               "指令格式：wizlock <巫师等级>\n"
    end
  end

  describe "board" do
    test "列出留言板目录", %{boards_file: boards_file} do
      conn = build_conn(arch()) |> with_private(:boards_file, boards_file)
      text = output_text(SecurityCommand.board(conn, %{}))

      assert text =~ "的留言版有以下这些："
      assert text =~ "江湖恩怨留言板"
      assert text =~ "用 board n 去看你想看的留言板。"
    end

    test "无效编号返回 LPC 文案", %{boards_file: boards_file} do
      conn = build_conn(arch()) |> with_private(:boards_file, boards_file)

      assert output_text(SecurityCommand.board(conn, %{"arg" => "99"})) ==
               "没有这个留言板。\n"
    end

    test "可用房间编号触发瞬移", %{boards_file: boards_file} do
      conn =
        build_conn(arch())
        |> with_private(:boards_file, boards_file)
        |> with_private(:room_loaded, fn _room_id -> true end)

      conn = SecurityCommand.board(conn, %{"arg" => "1"})

      assert conn.private.update_character.room_id == "test:w3:room"
    end

    test "生成的目录覆盖全部 60 个 LPC 留言板定义" do
      assert length(SecurityState.boards()) == 60
    end
  end
end
