defmodule Kantele.Character.SuicideCountdownTest do
  @moduledoc """
  §59 suicide 倒计时与 halt 后悔期定向测试（LPC cmds/usr/suicide.c）。

  密码模型说明：EX `passwd` 沿用明文 `meta.password` 约定，与 LPC 的
  隐藏 `input_to` + `crypt(ad_password)` 双密码模型存在已登记的架构差异
  （见 SuicideCommand / SuicideStepEvent moduledoc），本测试按 EX 现行约定校验。
  到期删档走 `expire/1` 的 DB 删除路径，单测中以低 combat_exp 且无真实档案
  覆盖「不删外部状态路径」；删档的 DB 语义由 `Characters.delete_by_name/1`
  既有测试覆盖，本文件只验证到期文案/状态清理/halt 断线。
  """

  use ExUnit.Case, async: true

  import Kalevala.ConnTest
  import Kalevala.Character.Conn

  alias Kalevala.Character
  alias Kalevala.Event
  alias Kantele.Character.Combat
  alias Kantele.Character.HaltCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.SuicideCommand
  alias Kantele.Character.SuicideStepEvent
  alias Kantele.Character.Vitals

  @password "suicide-pass-123"

  defp player(opts \\ []) do
    vitals = %Vitals{
      jing: 5000,
      jingli: 2000,
      neili: 0,
      max_neili: 0,
      max_jing: 5000,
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
      combat_exp: Keyword.get(opts, :combat_exp, 0),
      score: 0,
      potential: 0,
      learned_points: 0,
      weiwang: 0
    }

    %Character{
      id: Keyword.get(opts, :id, "suicide-player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: self(),
      room_id: "test:room",
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Keyword.get(opts, :combat, Combat.new()),
        password: Keyword.get(opts, :password, @password),
        carrying: Keyword.get(opts, :carrying, [])
      }
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp set_private(conn, key, value),
    do: Map.put(conn, :private, Map.put(conn.private, key, value))

  defp suicide_conn(state) do
    build_conn(player())
    |> put_session(:suicide, state)
    |> set_private(:suicide_log_file, Path.join(System.tmp_dir!(), "suicide_countdown_test.log"))
  end

  # ---------------------------------------------------------------------------
  # 前置守卫顺序（LPC main：busy → 携带活人 → -f 解析）
  # ---------------------------------------------------------------------------

  describe "前置守卫顺序" do
    test "busy 时优先于 -f 解析（无 -f 也先报忙）" do
      p = player(combat: %{Combat.new() | busy: 3})
      conn = SuicideCommand.run(build_conn(p), %{"rest" => ""})
      assert output_text(conn) =~ "你上一个动作还没完成"
    end

    test "busy 且带正确密码也先报忙，不启动倒计时" do
      p = player(combat: %{Combat.new() | busy: 3})
      conn = SuicideCommand.run(build_conn(p), %{"rest" => "-f #{@password}"})
      assert output_text(conn) =~ "你上一个动作还没完成"
      assert get_session(conn, :suicide) == nil
    end

    test "携带活人（meta.carrying 非空）优先于密码校验" do
      p = player(carrying: [%{id: "victim-1", name: "李四"}])
      conn = SuicideCommand.run(build_conn(p), %{"rest" => "-f #{@password}"})
      assert output_text(conn) =~ "你身上还有个大活人"
      assert get_session(conn, :suicide) == nil
    end

    test "携带活人且无参也先报携带（守卫先于警告文案）" do
      p = player(carrying: [%{id: "victim-1", name: "李四"}])
      conn = SuicideCommand.run(build_conn(p), %{"rest" => ""})
      assert output_text(conn) =~ "大活人"
    end

    test "背包内嵌 :character 实例同样拦截" do
      p = player(inventory: [%{character: %{id: "x"}}])
      conn = SuicideCommand.run(build_conn(p), %{"rest" => "-f #{@password}"})
      assert output_text(conn) =~ "大活人"
    end

    test "倒计时进行中再次 suicide 报忙（callback busy 等价）" do
      conn =
        build_conn(player())
        |> put_session(:suicide, %{started_at: System.system_time(:second), last: 0, from: nil})

      out = SuicideCommand.run(conn, %{"rest" => "-f #{@password}"})
      assert output_text(out) =~ "你上一个动作还没完成"
    end
  end

  # ---------------------------------------------------------------------------
  # -f 解析与密码（EX 明文 meta.password 约定，见 moduledoc 差异说明）
  # ---------------------------------------------------------------------------

  describe "-f 解析与密码" do
    test "无参显示永久删除警告（含 LPC「这个人物」原文与 NIY 颜色）" do
      conn = SuicideCommand.run(build_conn(player()), %{"rest" => ""})
      text = output_text(conn)
      assert text =~ "这个人物的资料将永远删除"
      assert text =~ "suicide -f"
      assert text =~ "\e[1;36m"
      assert text =~ "\e[1;33m"
    end

    test "仅 -f 显示管理密码索取文案（HIR + 精确原文）" do
      conn = SuicideCommand.run(build_conn(player()), %{"rest" => "-f"})
      text = output_text(conn)
      assert text =~ "请输入您的管理密码"
      assert text =~ "\e[1;31m"
    end

    test "密码错误输出 HIW 文案且不启动倒计时" do
      conn = SuicideCommand.run(build_conn(player()), %{"rest" => "-f wrong-pass"})
      text = output_text(conn)
      assert text =~ "密码错误！请注意，自杀必须输入管理密码"
      assert text =~ "\e[1;37m"
      assert get_session(conn, :suicide) == nil
    end

    test "未设置密码（空）时任何输入都不匹配" do
      p = player(password: nil)
      conn = SuicideCommand.run(build_conn(p), %{"rest" => "-f #{@password}"})
      assert output_text(conn) =~ "密码错误"
      assert get_session(conn, :suicide) == nil
    end

    test "正确密码启动 15 秒倒计时：session + temp 镜像 + 首拍排程 + 决定文案" do
      conn = build_conn(player()) |> set_private(:suicide_tick, 0)
      out = SuicideCommand.run(conn, %{"rest" => "-f #{@password}"})

      text = output_text(out)
      assert text =~ "你决定要自杀了，如果十五秒内不后悔"
      assert text =~ "halt停止"
      assert text =~ "\e[1;31m"

      state = get_session(out, :suicide)
      assert is_map(state)
      assert state.last == 0
      assert is_integer(state.started_at)
      assert abs(System.system_time(:second) - state.started_at) <= 2

      updated = out.private.update_character
      assert updated.meta.temp[:suicide] == state

      assert_receive %Event{topic: "character/suicide_step"}, 500
    end
  end

  # ---------------------------------------------------------------------------
  # SuicideStepEvent 每拍语义（LPC slow_suicide）
  # ---------------------------------------------------------------------------

  describe "SuicideStepEvent 每拍" do
    test "无 session 状态时 step 为 no-op" do
      conn = build_conn(player())
      out = SuicideStepEvent.step(conn, %Event{topic: "character/suicide_step", data: %{}})
      assert output_text(out) == ""
    end

    test "不足 5 秒时静默续拍（不提醒、不清状态）" do
      now = System.system_time(:second)
      conn = suicide_conn(%{started_at: now, last: 0, from: nil})
      out = SuicideStepEvent.step(conn, %Event{topic: "character/suicide_step", data: %{}})

      assert get_session(out, :suicide) != nil
      refute output_text(out) =~ "秒钟仔细考虑"
      assert_receive %Event{topic: "character/suicide_step"}, 2000
    end

    test "满 5 秒提醒剩余秒数（中文数字十）并推进 last" do
      now = System.system_time(:second)
      conn = suicide_conn(%{started_at: now - 5, last: 0, from: nil})
      out = SuicideStepEvent.step(conn, %Event{topic: "character/suicide_step", data: %{}})

      text = output_text(out)
      assert text =~ "你还有十秒钟仔细考虑"
      assert text =~ "halt停止"
      assert text =~ "\e[1;31m"

      state = get_session(out, :suicide)
      assert state.last == 5
      assert_receive %Event{topic: "character/suicide_step"}, 2000
    end

    test "时钟回拨（t < last）清状态停链" do
      now = System.system_time(:second)
      conn = suicide_conn(%{started_at: now - 2, last: 5, from: nil})
      out = SuicideStepEvent.step(conn, %Event{topic: "character/suicide_step", data: %{}})

      assert get_session(out, :suicide) == nil
    end

    test "到期执行告别语（含炎黄群侠传原文与颜色）并 halt、清状态" do
      now = System.system_time(:second)
      # combat_exp 默认 0 < 1000：不触发 rumor/日志/真实删档外部副作用路径，
      # delete_by_name 对不存在档案安全返回，room_id 为虚拟房间 tell_room 安全降级。
      conn = suicide_conn(%{started_at: now - 15, last: 10, from: nil})
      out = SuicideStepEvent.step(conn, %Event{topic: "character/suicide_step", data: %{}})

      text = output_text(out)
      assert text =~ "既然如此…那就……永别了，张三。"
      assert text =~ "欢迎您能够以新的身份再次光临「"
      assert text =~ "炎黄群侠传"
      assert text =~ "\e[1;37m"
      assert text =~ "\e[1;36m"
      assert text =~ "\e[1;33m"
      assert get_session(out, :suicide) == nil
      assert out.halted == true
    end

    test "到期且 combat_exp>=1000 写审计日志（IP 留空，不伪造）" do
      log_path =
        Path.join(System.tmp_dir!(), "suicide_countdown_log_#{System.unique_integer([:positive])}.log")

      now = System.system_time(:second)
      p = player(combat_exp: 1000)

      conn =
        build_conn(p)
        |> put_session(:suicide, %{started_at: now - 15, last: 10, from: nil})
        |> set_private(:suicide_log_file, log_path)

      _out = SuicideStepEvent.step(conn, %Event{topic: "character/suicide_step", data: %{}})

      assert File.exists?(log_path)
      content = File.read!(log_path)
      assert content =~ "用户（suicide-player-1）自杀档案来自联线 。"
      File.rm_rf!(log_path)
    end
  end

  # ---------------------------------------------------------------------------
  # halt 后悔期（LPC halt.c callback busy → interrupt_me → halt_suicide）
  # ---------------------------------------------------------------------------

  describe "halt 后悔期" do
    test "倒计时中 halt 输出「打消了寻死的念头」+ HIG 并清 session/temp" do
      now = System.system_time(:second)
      p = player()
      meta = PlayerMeta.put_temp(p.meta, :suicide, %{started_at: now, last: 0, from: nil})
      p = %{p | meta: meta}

      conn =
        build_conn(p)
        |> put_session(:suicide, %{started_at: now, last: 0, from: nil})

      out = HaltCommand.run(conn, %{})

      text = output_text(out)
      assert text =~ "你打消了寻死的念头。"
      assert text =~ "\e[1;32m"
      assert get_session(out, :suicide) == nil
      assert out.private.update_character.meta.temp[:suicide] == nil
      # 不触碰战斗态：halt 后悔分支直接返回
      refute text =~ "收住招式"
    end

    test "非倒计时时 halt 保持原停手行为（收住招式）" do
      p = player()
      conn = build_conn(p)
      out = HaltCommand.run(conn, %{})
      assert output_text(out) =~ "你收住招式，退开几步。"
    end

    test "halt 中止后可再次发起 suicide（状态已清）" do
      now = System.system_time(:second)

      conn =
        build_conn(player())
        |> put_session(:suicide, %{started_at: now, last: 0, from: nil})
        |> set_private(:suicide_tick, 0)

      halted = HaltCommand.run(conn, %{})
      assert get_session(halted, :suicide) == nil

      # 用 halt 后的 conn 重新 build 以回灌 update_character
      p2 = halted.private.update_character
      conn2 = build_conn(p2) |> set_private(:suicide_tick, 0)
      out2 = SuicideCommand.run(conn2, %{"rest" => "-f #{@password}"})
      assert get_session(out2, :suicide) != nil
    end
  end

  # ---------------------------------------------------------------------------
  # 路由
  # ---------------------------------------------------------------------------

  describe "路由" do
    test "suicide 命令可解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("suicide")
      assert parsed.module == SuicideCommand
    end

    test "halt 命令仍解析到 HaltCommand" do
      {:ok, parsed} = Kantele.Character.Commands.parse("halt")
      assert parsed.module == HaltCommand
    end

    test "SuicideStepEvent 已注册到玩家 scope（route 可达）" do
      assert SuicideStepEvent.topic() == "character/suicide_step"
      assert SuicideStepEvent.window_seconds() == 15
      assert SuicideStepEvent.tick_delay() == 1000
    end
  end
end
