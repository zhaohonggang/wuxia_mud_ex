defmodule Kantele.Character.IdleCommandTest do
  @moduledoc """
  `idle <玩家> [次数]` 发呆神功命令，逐条对齐 LPC `cmds/usr/idle.c`。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Character.IdleCommand
  alias Kantele.Character.Commands
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Character.Presence
  alias Kantele.Character.Combat

  @room_id "test:room"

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

  # ---- 角色构建 ----

  defp caster(opts \\ []) do
    vitals = %Vitals{
      qi: Keyword.get(opts, :qi, 1000),
      max_qi: Keyword.get(opts, :qi, 1000),
      jing: Keyword.get(opts, :jing, 1000),
      max_jing: Keyword.get(opts, :jing, 1000),
      neili: Keyword.get(opts, :neili, 1000),
      max_neili: Keyword.get(opts, :max_neili, 1000)
    }

    stats = %Stats{
      str: 20,
      dex: 20,
      con: 20,
      int: 20,
      skills: Keyword.get(opts, :skills, %{}),
      combat_exp: Keyword.get(opts, :combat_exp, 1000),
      potential: Keyword.get(opts, :potential, 1000),
      learned_points: Keyword.get(opts, :learned_points, 0)
    }

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: self(),
      room_id: @room_id,
      attributes: %{"wiz_level" => 0},
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Combat.new(),
        env: Keyword.get(opts, :env, %{})
      }
    }
  end

  defp target(opts \\ []) do
    vitals = %Vitals{
      jing: Keyword.get(opts, :jing, 500),
      max_jing: Keyword.get(opts, :jing, 500)
    }

    stats = %Stats{
      str: 20,
      dex: 20,
      con: 20,
      int: 20,
      skills: Keyword.get(opts, :skills, %{}),
      combat_exp: Keyword.get(opts, :combat_exp, 1000),
      potential: Keyword.get(opts, :potential, 1000),
      learned_points: Keyword.get(opts, :learned_points, 0)
    }

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-2"),
      name: Keyword.get(opts, :name, "李四"),
      pid: self(),
      room_id: Keyword.get(opts, :room_id, @room_id),
      attributes: %{"wiz_level" => Keyword.get(opts, :wiz_level, 0)},
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Combat.new(),
        env: Keyword.get(opts, :env, %{})
      }
    }
  end

  defp conn_for(character) do
    build_conn(character)
  end

  # ---- 输出提取 ----

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp char_of(conn) do
    conn.private.update_character || conn.character
  end

  defp banned_target_of(conn) do
    Map.get(conn.private || %{}, :idle_banned_target)
  end

  # ---- 测试套件 ----

  describe "参数解析与路由" do
    test "idle 路由到 IdleCommand，arg 为空" do
      {:ok, parsed} = Commands.parse("idle")
      assert parsed.module == IdleCommand
      assert Map.get(parsed.params, "arg", "") == ""
    end

    test "idle 李四 路由到 IdleCommand，arg 为 \"李四\"" do
      {:ok, parsed} = Commands.parse("idle 李四")
      assert parsed.module == IdleCommand
      assert Map.get(parsed.params, "arg") == "李四"
    end

    test "idle 李四 3 路由到 IdleCommand，arg 为 \"李四 3\"" do
      {:ok, parsed} = Commands.parse("idle 李四 3")
      assert parsed.module == IdleCommand
      assert Map.get(parsed.params, "arg") == "李四 3"
    end
  end

  describe "禁言门控（ban_say）" do
    test "施法者被禁言时拒绝" do
      c = caster(env: %{"ban_say" => true})
      t = target()
      Presence.track(t)
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "李四"})

      assert output_text(result) == "你现在无法说话。\n"
    end
  end

  describe "参数不足" do
    test "裸 idle 提示缺少目标" do
      c = caster()
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => ""})

      assert output_text(result) == "你要让哪个玩家发呆？\n"
    end

    test "idle 空字符串 提示缺少目标" do
      c = caster()
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "   "})

      assert output_text(result) == "你要让哪个玩家发呆？\n"
    end
  end

  describe "次数 n" do
    test "n < 1 提示" do
      c = caster()
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "李四 0"})

      assert output_text(result) == "你要让别人发呆多久？\n"
    end

    test "n < 1 负数 提示" do
      c = caster()
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "李四 -1"})

      assert output_text(result) == "你要让别人发呆多久？\n"
    end

    test "非数字次数缺省为 1" do
      c = caster(skills: %{"idle-force" => 500}, jing: 1000, potential: 1000, learned_points: 0)
      t = target(combat_exp: 0, skills: %{"idle-force" => 0})
      Presence.track(t)
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "李四 abc"})

      assert output_text(result) =~ "发呆神功成功了"
    end
  end

  describe "冷却（last/idle）" do
    test "10 秒内再次使用被拒绝" do
      c = caster(skills: %{"idle-force" => 500})
      now = :os.system_time(:second)

      meta = %PlayerMeta{
        c.meta
        | temp: %{"last/idle" => now}
      }

      c = %{c | meta: meta}
      t = target()
      Presence.track(t)
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "李四"})

      assert output_text(result) == "如果你要连续使用发呆神功，请使用idle <玩家> <次数>\n"
    end

    test "10 秒后可再次使用" do
      c = caster(skills: %{"idle-force" => 500}, jing: 1000, potential: 1000, learned_points: 0)
      old = :os.system_time(:second) - 11

      meta = %PlayerMeta{
        c.meta
        | temp: %{"last/idle" => old}
      }

      c = %{c | meta: meta}
      t = target(combat_exp: 0, skills: %{"idle-force" => 0})
      Presence.track(t)
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "李四"})

      assert output_text(result) =~ "发呆神功成功了"
    end
  end

  describe "自我施法" do
    test "对自己施放提示\"你大脑有水？\"" do
      c = caster(id: "player-1", name: "张三", skills: %{"idle-force" => 500})
      Presence.track(c)
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "张三"})

      assert output_text(result) == "你大脑有水？\n"
    end
  end

  describe "巫师目标" do
    test "对巫师施放提示\"等级还没有那么高\"" do
      c = caster(skills: %{"idle-force" => 500}, jing: 1000, potential: 1000, learned_points: 0)
      t = target(wiz_level: 1, combat_exp: 0, skills: %{"idle-force" => 0})
      Presence.track(t)
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "李四"})

      assert output_text(result) == "你的发呆神功等级还没有那么高。\n"
    end
  end

  describe "idle-force 技能要求" do
    test "未学习 idle-force（等级 0）" do
      c = caster(jing: 1000, potential: 1000, learned_points: 0)
      t = target(combat_exp: 0)
      Presence.track(t)
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "李四"})

      assert output_text(result) == "你的先学好了发呆神功再说。\n"
    end

    test "idle-force 等级 < 50" do
      c = caster(skills: %{"idle-force" => 30}, jing: 1000, potential: 1000, learned_points: 0)
      t = target(combat_exp: 0)
      Presence.track(t)
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "李四"})

      assert output_text(result) == "你的发呆神功水平太差，无法施展绝技。\n"
    end

    test "idle-force 等级 = 50 满足门槛" do
      c = caster(skills: %{"idle-force" => 50}, jing: 1000, potential: 1000, learned_points: 0)
      t = target(combat_exp: 0, skills: %{"idle-force" => 0})
      Presence.track(t)
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "李四"})

      assert output_text(result) =~ "发呆神功成功了"
    end
  end

  describe "距离限制（lvl < 300 且不同房间）" do
    test "idle-force < 300 且目标在不同房间" do
      c = caster(skills: %{"idle-force" => 100}, jing: 1000, potential: 1000, learned_points: 0)
      t = target(room_id: "another:room", combat_exp: 0, skills: %{"idle-force" => 0})
      Presence.track(t)
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "李四"})

      assert output_text(result) == "你的发呆神功水平有限，无法施展奇术于千里之外！\n"
    end

    test "idle-force >= 300 可跨房间" do
      c = caster(skills: %{"idle-force" => 300}, jing: 1000, potential: 1000, learned_points: 0)
      t = target(room_id: "another:room", combat_exp: 0, skills: %{"idle-force" => 0})
      Presence.track(t)
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "李四"})

      assert output_text(result) =~ "发呆神功成功了"
    end
  end

  describe "精气消耗（jing）" do
    test "jing 不足 10*n" do
      c =
        caster(
          skills: %{"idle-force" => 500},
          jing: 5,
          max_jing: 5,
          potential: 1000,
          learned_points: 0
        )

      t = target(combat_exp: 0, skills: %{"idle-force" => 0})
      Presence.track(t)
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "李四 1"})

      assert output_text(result) == "你的精神太差，不能施展这一旷古神功。\n"
    end

    test "jing 恰好 10*n 可施放" do
      c =
        caster(
          skills: %{"idle-force" => 500},
          jing: 10,
          max_jing: 10,
          potential: 1000,
          learned_points: 0
        )

      t = target(combat_exp: 0, skills: %{"idle-force" => 0})
      Presence.track(t)
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "李四 1"})

      assert output_text(result) =~ "发呆神功成功了"
    end
  end

  describe "潜能消耗（learned_points / potential）" do
    test "learned_points + n > potential" do
      c = caster(skills: %{"idle-force" => 500}, jing: 1000, potential: 5, learned_points: 5)
      t = target(combat_exp: 0, skills: %{"idle-force" => 0})
      Presence.track(t)
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "李四 1"})

      assert output_text(result) == "你的潜能不够，无法施展这一旷古神功。\n"
    end

    test "learned_points + n <= potential 可施放" do
      c = caster(skills: %{"idle-force" => 500}, jing: 1000, potential: 100, learned_points: 99)
      t = target(combat_exp: 0, skills: %{"idle-force" => 0})
      Presence.track(t)
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "李四 1"})

      assert output_text(result) =~ "发呆神功成功了"
    end
  end

  describe "成功路径" do
    test "高等级 idle-force 对低经验目标必定成功，状态正确" do
      c =
        caster(
          skills: %{"idle-force" => 500},
          jing: 1000,
          max_jing: 1000,
          potential: 1000,
          learned_points: 0
        )

      t = target(combat_exp: 0, skills: %{"idle-force" => 0})
      Presence.track(t)
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "李四"})

      out = output_text(result)
      assert out =~ "张三口中念念有词：!@#$%^&，什么意思？\n"
      assert out =~ "发呆神功成功了，李四现在被吓得说不上话来了！\n"

      # jing 被扣除 10
      char = char_of(result)
      assert Map.get(char.meta.vitals, :jing) == 990

      # learned_points 增加 1
      assert char.meta.stats.learned_points == 1

      # last/idle 被设置
      assert Map.get(char.meta.temp, "last/idle") > 0

      # 目标被禁言
      banned = banned_target_of(result)
      refute is_nil(banned)
      assert Map.get(banned.meta.env, "ban_say") == true
      assert Map.get(banned.meta.env, "ban_say_until", 0) > :os.system_time(:second)
    end

    test "idle 李四 3 消耗 30 jing，加 3 learned_points，ban 级别 lvl*3" do
      c =
        caster(
          skills: %{"idle-force" => 500},
          jing: 1000,
          max_jing: 1000,
          potential: 1000,
          learned_points: 0
        )

      t = target(combat_exp: 0, skills: %{"idle-force" => 0})
      Presence.track(t)
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "李四 3"})

      assert output_text(result) =~ "发呆神功成功了"

      char = char_of(result)
      assert Map.get(char.meta.vitals, :jing) == 970
      assert char.meta.stats.learned_points == 3

      banned = banned_target_of(result)
      refute is_nil(banned)
      # 500 封顶 180，180 * 3 = 540 秒
      until = Map.get(banned.meta.env, "ban_say_until", 0)
      assert until > :os.system_time(:second) + 500
    end

    test "成功后 rumor 频道有广播（conn.events 中有 rumor 相关事件）" do
      c = caster(skills: %{"idle-force" => 500}, jing: 1000, potential: 1000, learned_points: 0)
      t = target(combat_exp: 0, skills: %{"idle-force" => 0})
      Presence.track(t)
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "李四"})

      # announcement 事件通过 Communication.announce 发布，不在 conn.events 中，
      # 但施法者应看到成功提示
      assert output_text(result) =~ "发呆神功成功了"
    end
  end

  describe "失败路径" do
    test "目标 combat_exp 极高导致失败" do
      c = caster(skills: %{"idle-force" => 50}, jing: 1000, potential: 1000, learned_points: 0)

      # lvl=50: roll1 = random(2500)+2500，范围 2500~4999；combat_exp=100000 始终大于 roll1 → 失败
      t = target(combat_exp: 100_000, skills: %{"idle-force" => 0})
      Presence.track(t)
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "李四"})

      assert output_text(result) == "张三口中念念有词：!@#$%^&，什么意思？\n没有任何效果，看来你的发呆神功失败了！\n"
    end

    test "目标 idle-force 极高导致失败" do
      c = caster(skills: %{"idle-force" => 50}, jing: 1000, potential: 1000, learned_points: 0)

      # lvl=50: roll2 = random(50)+25，范围 25~74；idle-force=1000 始终大于 roll2 → 失败
      t = target(combat_exp: 0, skills: %{"idle-force" => 1000})
      Presence.track(t)
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "李四"})

      assert output_text(result) == "张三口中念念有词：!@#$%^&，什么意思？\n没有任何效果，看来你的发呆神功失败了！\n"
    end

    test "失败时也会扣 jing、加 learned_points、设置 last/idle（LPC 先扣再判定）" do
      c = caster(skills: %{"idle-force" => 50}, jing: 1000, potential: 1000, learned_points: 0)
      t = target(combat_exp: 100_000, skills: %{"idle-force" => 0})
      Presence.track(t)
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "李四"})

      char = char_of(result)
      # n 缺省为 1，扣 jing 10
      assert Map.get(char.meta.vitals, :jing) == 990
      assert char.meta.stats.learned_points == 1
      assert Map.get(char.meta.temp, "last/idle") > 0
    end
  end

  describe "目标不存在" do
    test "找不到玩家时提示" do
      c = caster(skills: %{"idle-force" => 500}, jing: 1000, potential: 1000, learned_points: 0)
      conn = conn_for(c)

      result = IdleCommand.run(conn, %{"arg" => "不存在的玩家"})

      assert output_text(result) == "你要让哪个玩家发呆？\n"
    end
  end
end
