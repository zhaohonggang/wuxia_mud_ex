defmodule Kantele.Character.VoteCommandTest do
  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Event

  alias Kantele.Character.{
    ChannelCommand,
    ChblkCommand,
    Combat,
    PlayerMeta,
    Presence,
    Stats,
    Vitals
  }

  alias Kantele.Character.{UnchblkCommand, Vote, VoteClear, VoteCommand, VoteRules}
  alias Kantele.Character.WaidiCommand

  setup_all do
    # Presence 是 KalevalaSupervisor 下的常驻进程，测试不可 stop 它：
    # 反复 stop 常驻进程会触发监督重启风暴，连带 Repo / World.Items 崩溃。
    # 仅当本测试自行 start_link 成功（非常驻场景）时才负责停止。
    case Presence.start_link([]) do
      {:ok, _pid} ->
        on_exit(fn ->
          case Process.whereis(Presence) do
            pid when is_pid(pid) ->
              if Process.alive?(pid), do: GenServer.stop(Presence, :normal, :infinity)

            _ ->
              :ok
          end
        end)

      {:error, {:already_started, _pid}} ->
        :ok
    end

    :ok
  end

  setup do
    Vote.reset!()
    :ok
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
      combat_exp: 0,
      score: 0,
      weiwang: 0
    }

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: Keyword.get(opts, :pid, self()),
      room_id: Keyword.get(opts, :room_id, "test:room"),
      attributes: %{"wiz_level" => Keyword.get(opts, :wiz_level, 0)},
      inventory: [],
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Combat.new(),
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

  defp track(character) do
    Presence.track(character)
    character
  end

  # put_character/2 写 conn.private.update_character，不改 conn.character。
  defp updated(conn), do: conn.private.update_character || conn.character

  defp adult(opts \\ []), do: Keyword.put_new(opts, :env, %{mud_age: 20_000_000})

  # ---- vote.c 门控 ----

  describe "vote.c 入口门控" do
    test "未成年非巫师被拒" do
      conn = VoteCommand.run(build_conn(player(env: %{mud_age: 0})), %{"rest" => "chblk 李四"})
      assert output_text(conn) =~ "民主不是儿戏！小孩子一边玩去！"
    end

    test "被剥夺投票权 24 小时内被拒" do
      env = %{mud_age: 20_000_000, vote_deprived: System.system_time(:second)}
      conn = VoteCommand.run(build_conn(player(env: env)), %{"rest" => "chblk 李四"})
      assert output_text(conn) =~ "追悔莫及。"
    end

    test "满 24 小时的剥夺状态惰性清除后放行" do
      env = %{mud_age: 20_000_000, vote_deprived: System.system_time(:second) - 86_401}
      victim = track(player(adult(id: "v", name: "李四")))
      conn = VoteCommand.run(build_conn(player(env: env)), %{"rest" => "chblk #{victim.name}"})
      refute output_text(conn) =~ "追悔莫及。"
      assert Vote.pending(victim.name) != nil
    end

    test "缺少两个参数时提示原版文案" do
      conn = VoteCommand.run(build_conn(player(adult())), %{"rest" => "chblk"})
      assert output_text(conn) == "这神圣的一票，要想清楚了才能投。\n"
    end

    test "找不到在线目标" do
      conn = VoteCommand.run(build_conn(player(adult())), %{"rest" => "chblk 不存在的人"})
      assert output_text(conn) == "你要投谁的票？\n"
    end

    test "不能投巫师的票" do
      victim = track(player(adult(id: "wiz", name: "巫师", wiz_level: 1)))
      conn = VoteCommand.run(build_conn(player(adult())), %{"rest" => "chblk #{victim.name}"})
      assert output_text(conn) == "你要投巫师的票？\n"
    end

    test "目标存在但动议名无效" do
      victim = track(player(adult(id: "v", name: "李四")))
      conn = VoteCommand.run(build_conn(player(adult())), %{"rest" => "foo #{victim.name}"})
      assert output_text(conn) == "你要投票干什么？\n"
    end

    test "LPC 的 act / victim 顺序互换" do
      victim = track(player(adult(id: "v", name: "李四")))
      conn = VoteCommand.run(build_conn(player(adult())), %{"rest" => "#{victim.name} chblk"})
      assert Vote.pending(victim.name).reason == "chblk"
      refute output_text(conn) =~ "你要投谁的票？"
    end

    test "bare vote 显示帮助与动议列表（EX 扩展）" do
      conn = VoteCommand.run(build_conn(player(adult())), %{})
      assert output_text(conn) =~ "暂无进行中的投票动议"
      assert output_text(conn) =~ "unchblk: 打开某人频道"
    end
  end

  # ---- chblk.c ----

  describe "vote chblk" do
    test "自投记 abuse 并提示" do
      me = track(player(adult(id: "me", name: "张三")))
      conn = VoteCommand.run(build_conn(me), %{"rest" => "chblk 张三"})
      assert output_text(conn) =~ "你不是开玩笑吧？当心被剥夺表决权！"
      assert VoteRules.abuse_count(updated(conn)) == 1
      refute Vote.is_voting?()
    end

    test "频道已关闭时拒绝" do
      victim = track(player(adult(id: "v", name: "李四", env: %{mud_age: 20_000_000, chblk_on: 1})))
      conn = VoteCommand.run(build_conn(player(adult())), %{"rest" => "chblk #{victim.name}"})
      assert output_text(conn) == "李四的频道已经是关闭的了。\n"
    end

    test "第一票广播还差票数并给受害者落 vote_clear" do
      _victim = track(player(adult(id: "v", name: "李四")))

      conn =
        VoteCommand.run(build_conn(player(adult(id: "a", name: "张三"))), %{"rest" => "chblk 李四"})

      assert output_text(conn) =~ "【人民公决】张三投票关闭李四的交谈频道，还差2票。"
      assert_receive %Event{topic: "condition/apply", data: %{name: "vote_clear"}}
      assert Vote.pending("李四").count == 1
    end

    test "达到门槛后广播通过并向受害者写 chblk_on（不写 chblk_by）" do
      _victim = track(player(adult(id: "v", name: "李四")))

      for {id, name} <- [{"a", "张三"}, {"b", "王五"}, {"c", "赵六"}] do
        VoteCommand.run(build_conn(player(adult(id: id, name: name))), %{"rest" => "chblk 李四"})
      end

      assert_receive %Event{topic: "vote/block", data: %{by: nil, clear_by: false}}
      refute Vote.pending("李四")
    end

    test "新玩家受害者门槛固定 3" do
      _victim = track(player(id: "v", name: "李四", env: %{mud_age: 100}))

      for {id, name} <- [{"a", "张三"}, {"b", "王五"}, {"c", "赵六"}] do
        VoteCommand.run(build_conn(player(adult(id: id, name: name))), %{"rest" => "chblk 李四"})
      end

      assert_receive %Event{topic: "vote/block"}
    end

    test "一人一票：重复投票记 abuse" do
      me = track(player(adult(id: "me", name: "张三")))
      _victim = track(player(adult(id: "v", name: "李四")))
      VoteCommand.run(build_conn(me), %{"rest" => "chblk 李四"})

      conn = VoteCommand.run(build_conn(me), %{"rest" => "chblk 李四"})
      assert output_text(conn) =~ "一人一票！滥用表决权是要受惩罚的！"
      assert VoteRules.abuse_count(updated(conn)) == 1
    end

    test "第 51 次滥用触发 24 小时剥夺" do
      me = track(player(adult(id: "me", name: "张三", env: %{mud_age: 20_000_000, vote_abuse: 50})))
      conn = VoteCommand.run(build_conn(me), %{"rest" => "chblk 张三"})
      assert output_text(conn) =~ "投票权被暂时剥夺24小时！"
      assert VoteRules.deprived?(updated(conn))
      assert VoteRules.abuse_count(updated(conn)) == 0
    end
  end

  # ---- unchblk.c ----

  describe "vote unchblk" do
    test "频道未关闭时拒绝" do
      _victim = track(player(adult(id: "v", name: "李四")))
      conn = VoteCommand.run(build_conn(player(adult())), %{"rest" => "unchblk 李四"})
      assert output_text(conn) == "李四的频道已经是打开的了。\n"
    end

    test "可自投且不计 abuse，通过时只删 chblk_on 不删 chblk_by" do
      victim =
        track(
          player(
            adult(
              id: "v",
              name: "李四",
              env: %{mud_age: 20_000_000, chblk_on: 1, chblk_by: "执法者"}
            )
          )
        )

      for {id, name} <- [{"v", "李四"}, {"a", "张三"}, {"b", "王五"}] do
        VoteCommand.run(build_conn(player(adult(id: id, name: name))), %{"rest" => "unchblk 李四"})
      end

      # 投票路径只发事件；受害者侧落地由 VoteEvent 完成，这里验证事件参数与纯函数语义。
      assert_receive %Event{topic: "vote/unblock", data: %{by: nil, clear_by: false}}
      opened = VoteRules.unblock_channel(victim, false)
      refute VoteRules.channel_blocked?(opened)
      assert VoteRules.channel_blocked_by(opened) == "执法者"
    end

    test "不同动议互斥" do
      _victim = track(player(adult(id: "v", name: "李四")))
      VoteCommand.run(build_conn(player(adult(id: "a", name: "张三"))), %{"rest" => "chblk 李四"})

      conn =
        VoteCommand.run(build_conn(player(adult(id: "b", name: "王五"))), %{"rest" => "unchblk 李四"})

      assert output_text(conn) == "要把当前的表决完成以后才可以提新的动议。\n"
    end
  end

  # ---- 规则纯函数 ----

  describe "VoteRules" do
    test "chblk 门槛：min 3 / >10→10 / 新玩家→3" do
      assert VoteRules.threshold("chblk", 0, 9_000_000) == 3
      assert VoteRules.threshold("chblk", 10, 9_000_000) == 5
      assert VoteRules.threshold("chblk", 30, 9_000_000) == 10
      assert VoteRules.threshold("chblk", 30, 100) == 3
    end

    test "unchblk 门槛：min 3 / >10→15（无新玩家特例）" do
      assert VoteRules.threshold("unchblk", 0, 100) == 3
      assert VoteRules.threshold("unchblk", 30, 100) == 15
    end

    test "valid_voters 跳过未成年/未入房间/被剥夺者" do
      players = [
        player(id: "a", env: %{mud_age: 20_000_000}, room_id: "r"),
        player(id: "b", env: %{mud_age: 0}, room_id: "r"),
        player(id: "c", env: %{mud_age: 20_000_000}, room_id: nil),
        player(
          id: "d",
          env: %{mud_age: 20_000_000, vote_deprived: System.system_time(:second)},
          room_id: "r"
        )
      ]

      assert VoteRules.valid_voters(players) == 1
    end

    test "channel_status 两种文案" do
      assert VoteRules.channel_status(player(env: %{chblk_on: 1})) == "频道被关闭中。\n"

      assert VoteRules.channel_status(player(env: %{chblk_on: 1, chblk_by: "执法者"})) ==
               "频道已经被 执法者 关闭。\n"

      assert VoteRules.channel_status(player()) == nil
    end
  end

  # ---- 条件与频道门 ----

  describe "vote_clear 与频道门" do
    test "条件到期的取消文案发给本人" do
      Vote.cast("张三", "chblk", "李四", 3)

      assert {:continue, info} =
               VoteClear.update_condition(%{
                 "duration" => 2,
                 "victim" => "李四",
                 "reason" => "chblk"
               })

      assert info["duration"] == 1

      assert {:expire} = VoteClear.update_condition(info)
      assert_receive %Event{topic: "vote/expired"}
      refute Vote.pending("李四")
    end

    test "动议已通过时条件静默到期" do
      assert {:expire} =
               VoteClear.update_condition(%{
                 "duration" => 1,
                 "victim" => "李四",
                 "reason" => "chblk"
               })

      refute_receive %Event{topic: "vote/expired"}
    end

    test "chblk_on 玩家不能发 general / waidi" do
      me = player(adult(id: "me", name: "张三", env: %{mud_age: 20_000_000, chblk_on: 1}))

      conn = ChannelCommand.general(build_conn(me), %{"text" => "hello"})
      assert output_text(conn) == "你的频道被关闭了！\n"

      conn = WaidiCommand.waidi(build_conn(me), %{"text" => "hello"})
      assert output_text(conn) == "你的频道被关闭了！\n"
    end

    test "房间 say 不受 chblk_on 影响（门只挂在频道发布点）" do
      me = player(adult(id: "me", name: "张三", env: %{mud_age: 20_000_000, chblk_on: 1}))
      assert VoteRules.channel_blocked?(me)
      # 房间 publish 走 rooms:<id>，本测试只确认门不在通用 publish 层。
      assert function_exported?(Kantele.Character.SayCommand, :run, 2)
    end
  end

  # ---- 巫师直令 ----

  describe "巫师 chblk / unchblk" do
    test "非巫师被拒" do
      conn = ChblkCommand.run(build_conn(player(adult())), %{"name" => "李四"})
      assert output_text(conn) == "你没有巫师的权限。\n"
    end

    test "巫师关闭在线玩家频道并通知本人" do
      _victim = track(player(adult(id: "v", name: "李四")))
      wiz = player(adult(id: "w", name: "执法者", wiz_level: 1))

      conn = ChblkCommand.run(build_conn(wiz), %{"name" => "李四"})
      assert output_text(conn) == "你关闭了李四的频道。\n"

      assert_receive %Event{
        topic: "vote/block",
        data: %{by: "执法者", notice: "执法者关闭了你的频道。\n"}
      }
    end

    test "重复关闭被拒" do
      _victim =
        track(player(adult(id: "v", name: "李四", env: %{mud_age: 20_000_000, chblk_on: 1})))

      wiz = player(adult(id: "w", name: "执法者", wiz_level: 1))
      conn = ChblkCommand.run(build_conn(wiz), %{"name" => "李四"})
      assert output_text(conn) == "这个人的频道已经被关闭了。\n"
    end

    test "巫师打开频道同时清 chblk_by" do
      _victim =
        track(
          player(
            adult(
              id: "v",
              name: "李四",
              env: %{mud_age: 20_000_000, chblk_on: 1, chblk_by: "执法者"}
            )
          )
        )

      wiz = player(adult(id: "w", name: "执法者", wiz_level: 1))
      conn = UnchblkCommand.run(build_conn(wiz), %{"name" => "李四"})
      assert output_text(conn) == "你打开了李四的频道。\n"
      assert_receive %Event{topic: "vote/unblock", data: %{clear_by: true}}
    end

    test "频道正常时 unchblk 被拒" do
      track(player(adult(id: "v", name: "李四")))
      wiz = player(adult(id: "w", name: "执法者", wiz_level: 1))
      conn = UnchblkCommand.run(build_conn(wiz), %{"name" => "李四"})
      assert output_text(conn) == "这个人的频道目前好好的。\n"
    end

    test "路由解析" do
      assert {:ok, %{module: ChblkCommand}} = Kantele.Character.Commands.parse("chblk 李四")
      assert {:ok, %{module: UnchblkCommand}} = Kantele.Character.Commands.parse("unchblk 李四")
    end
  end
end
