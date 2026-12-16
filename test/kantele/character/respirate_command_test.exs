defmodule Kantele.Character.RespirateCommandTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.Combat
  alias Kantele.Character.HaltCommand
  alias Kantele.Character.JingliLimit
  alias Kantele.Character.LookView
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.RespirateCommand
  alias Kantele.Character.RespirateEvent
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  @short_desc "正坐在地下吐纳炼精。"

  # 默认玩家：年龄 14 基值 + 一年 mud_age = 15 岁——注意 LPC 守卫是 <18 拒，
  # 所以默认 fixture 必须给足 mud_age 才能走到开始分支（见 player/1 的 age_years）。
  defp player(opts \\ []) do
    vitals = %Vitals{
      jing: Keyword.get(opts, :jing, 2000),
      jingli: Keyword.get(opts, :jingli, 0),
      max_jingli: Keyword.get(opts, :max_jingli, 2000),
      qi: Keyword.get(opts, :qi, 5000),
      max_qi: Keyword.get(opts, :max_qi, 5000),
      neili: Keyword.get(opts, :neili, 9000),
      max_neili: Keyword.get(opts, :max_neili, 10000)
    }

    stats = %Stats{
      str: 20,
      dex: 20,
      con: 20,
      int: Keyword.get(opts, :int, 20),
      skills: Keyword.get(opts, :skills, %{"force" => 50}),
      mapped: Keyword.get(opts, :mapped, %{"force" => "liuxi-neigong"}),
      performs: MapSet.new(),
      combat_exp: 1000,
      score: 0,
      potential: 100,
      weiwang: 0
    }

    # Age.age/1 = age_modify + mud_age/2_628_000 + 14；默认给 10 年 → 24 岁（成年）。
    # env 键必须是 atom（Age.int_env 读 atom 键；字符串键会读到 0 → 年龄恒 14）。
    mud_age = Keyword.get(opts, :age_years, 10) * 2_628_000

    %Kalevala.Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "test:room"),
      # attributes 走字符串键（与 JingliLimit 的 magic_points 读取约定一致）
      attributes: Keyword.get(opts, :attributes, %{}),
      inventory: [],
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Keyword.get(opts, :combat, Combat.new()),
        short_desc: Keyword.get(opts, :short_desc),
        temp: Keyword.get(opts, :temp, %{}),
        env: Keyword.get(opts, :env, %{mud_age: mud_age})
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

  defp updated_character(conn), do: conn.private.update_character || conn.character

  # §60 同款：从 channel_changes 取 rooms:test:room 的 vision publish 文本
  defp vision_texts(conn) do
    Enum.flat_map(conn.private.channel_changes || [], fn
      {:publish, "rooms:test:room", %Kalevala.Event{data: %{text: text}}, _opts, _fun} ->
        [text]

      {:publish, "rooms:test:room", text, _opts, _fun} when is_binary(text) ->
        [text]

      _ ->
        []
    end)
  end

  describe "respirate 命令（守卫顺序照抄 LPC respirate.c:15-40）" do
    test "路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("respirate 50")
      assert parsed.module == RespirateCommand
    end

    test "未成年（age<18）拒绝，文案与 LPC 一致" do
      # age_years 0 → 14 岁；守卫在 busy/fighting/解析之前
      p = player(age_years: 0)
      conn = RespirateCommand.run(build_conn(p), %{"arg" => "50"})
      assert output_text(conn) =~ "你现在还小，以后再练吧！"
    end

    test "忙乱时拒绝（busy 守卫），文案 LPC 原文带感叹号" do
      p = player(combat: Combat.start_busy(Combat.new(), 3))
      conn = RespirateCommand.run(build_conn(p), %{"arg" => "50"})
      assert output_text(conn) =~ "你现在正忙着呢！"
    end

    test "战斗中拒绝，文案照 LPC 用「好象」而非「好像」" do
      combat = %{Combat.new() | enemies: [%{id: "enemy-1", pid: self()}]}
      p = player(combat: combat)
      conn = RespirateCommand.run(build_conn(p), %{"arg" => "50"})
      assert output_text(conn) =~ "战斗中吐纳，好象只有神仙才能做到。"
    end

    test "无内功映射不再拒绝（LPC respirate.c 无 enable 守卫）" do
      # EX 旧实现的 enable 前置门槛已按 LPC 原文删除；无映射时增益仅基本折半。
      p = player(skills: %{}, mapped: %{})
      conn = RespirateCommand.run(build_conn(p), %{"arg" => "50"})
      assert output_text(conn) =~ "开始打坐"
    end

    test "无参时同 LPC 提示花多少精" do
      p = player()
      conn = RespirateCommand.run(build_conn(p), %{"arg" => nil})
      assert output_text(conn) =~ "你要花多少精修行？"
    end

    test "非数字参数同无参" do
      p = player()
      conn = RespirateCommand.run(build_conn(p), %{"arg" => "abc"})
      assert output_text(conn) =~ "你要花多少精修行？"
    end

    test "cost<=0 时「你不是神仙！」" do
      p = player()
      conn = RespirateCommand.run(build_conn(p), %{"arg" => "0"})
      assert output_text(conn) =~ "你不是神仙！"
    end

    test "cost=5 不再被最小值拒绝（EX 私加 @min_cost 10 已删）" do
      p = player()
      conn = RespirateCommand.run(build_conn(p), %{"arg" => "5"})
      assert output_text(conn) =~ "开始打坐"
      character = updated_character(conn)
      assert character.meta.temp["respirate_cost"] == 5
    end

    test "尾随字符按 sscanf %d 宽松解析（50abc → 50）" do
      p = player()
      conn = RespirateCommand.run(build_conn(p), %{"arg" => "50abc"})
      assert output_text(conn) =~ "开始打坐"
      character = updated_character(conn)
      assert character.meta.temp["respirate_cost"] == 50
    end

    test "精不足时拒绝" do
      p = player(jing: 5)
      conn = RespirateCommand.run(build_conn(p), %{"arg" => "50"})
      assert output_text(conn) =~ "精不足"
    end

    test "气血不足70%时报错" do
      p = player(qi: 3000, max_qi: 5000)
      conn = RespirateCommand.run(build_conn(p), %{"arg" => "50"})
      assert output_text(conn) =~ "身体状况太差"
    end

    test "条件满足时开始吐纳：私发打坐文案 + 房间 vision + short_desc/pending 落地" do
      p = player()
      conn = RespirateCommand.run(build_conn(p), %{"arg" => "50"})
      text = output_text(conn)

      # LPC write("你闭上眼睛开始打坐。\n")（旧实现误作「开始吐纳」）
      assert text =~ "你闭上眼睛开始打坐。"

      # LPC message_vision("$N盘膝坐下，开始吐纳炼精。\n", me)
      assert Enum.any?(vision_texts(conn), &(&1 =~ "盘膝坐下，开始吐纳炼精"))

      character = updated_character(conn)
      assert character.meta.short_desc == @short_desc
      assert character.meta.temp["pending/respirate"] == 1
      assert character.meta.temp["respirate_cost"] == 50
      assert conn.session["respirate"] == %{remaining: 50}
    end
  end

  describe "RespirateEvent.tick" do
    test "无会话态时 tick 不做事" do
      conn = build_conn(player())
      result = RespirateEvent.tick(conn, %Kalevala.Event{})
      assert result == conn
    end

    test "一跳转化：jing→jingli 按有效内功增益，remaining 递减并续跳" do
      # force 基本 50 折半 25 + 映射 liuxi-neigong(测试中未定义等级=0) → unit=2
      # gain = 1 + 2/2 + random(2) ∈ [2,3]；断言区间不断言点值
      p = player(jing: 2000, jingli: 0)

      conn =
        p
        |> build_conn()
        |> put_session_for_test("respirate", %{remaining: 100})

      result = RespirateEvent.tick(conn, %Kalevala.Event{})
      character = updated_character(result)

      gain = character.meta.vitals.jingli
      assert gain in 2..3
      assert character.meta.vitals.jing == 2000 - gain

      remaining = result.session["respirate"].remaining
      assert remaining == 100 - gain
      assert character.meta.temp["respirate_cost"] == remaining
      # 姿态保持（tick 中途不清 short_desc）
      assert character.meta.short_desc == nil or character.meta.short_desc == @short_desc
    end

    test "精耗尽提前收尾：清状态、房间广播吐纳完毕、普通结束文案" do
      # jing 只剩 1：gain(≥2) > jing → gain=1, cost 清零 → finish
      p = player(jing: 1, jingli: 0, max_jingli: 2000, short_desc: @short_desc)

      conn =
        p
        |> build_conn()
        |> put_session_for_test("respirate", %{remaining: 100})

      result = RespirateEvent.tick(conn, %Kalevala.Event{})
      character = updated_character(result)

      assert character.meta.vitals.jingli == 1
      assert character.meta.vitals.jing == 0
      assert result.session["respirate"] == nil
      assert character.meta.short_desc == nil
      assert character.meta.temp["pending/respirate"] == nil
      assert character.meta.temp["respirate_cost"] == nil
      assert output_text(result) =~ "你吐纳完毕，睁开双眼，站了起来。"
      assert Enum.any?(vision_texts(result), &(&1 =~ "吐纳完毕"))
    end

    test "战斗中 tick 走 halt：钳 jingli、私发、房间广播（排除行动者）" do
      combat = %{Combat.new() | enemies: [%{id: "enemy-1", pid: self()}]}
      p = player(jingli: 9999, max_jingli: 2000, combat: combat, short_desc: @short_desc)

      conn =
        p
        |> build_conn()
        |> put_session_for_test("respirate", %{remaining: 100})

      result = RespirateEvent.tick(conn, %Kalevala.Event{})
      character = updated_character(result)

      # LPC halt_respirate：jingli > 2*max → 钳回 2*max
      assert character.meta.vitals.jingli == 4000
      assert result.session["respirate"] == nil
      assert character.meta.short_desc == nil
      assert output_text(result) =~ "你将真气分压回丹田，站了起来。"

      # 房间广播：名字 + 深吸一口气（LPC tell_room 排除行动者 → exclude_actor:true）
      broadcasts = conn_publish_broadcasts(result)

      assert Enum.any?(broadcasts, fn {text, opts} ->
               (text =~ "张三深吸一口气，站了起来。" and opts == [exclude_actor: true]) or
                 (text =~ "张三深吸一口气，站了起来。" and
                    Keyword.get(opts, :exclude_actor, false) == true)
             end)
    end
  end

  describe "halt 命令拦截（LPC halt_respirate 的 HaltCommand 入口）" do
    test "吐纳中 halt：钳 jingli + 私发 + 房间广播 + 清状态" do
      p = player(jingli: 9999, max_jingli: 2000, short_desc: @short_desc)

      conn =
        p
        |> build_conn()
        |> put_session_for_test("respirate", %{remaining: 80})

      result = HaltCommand.run(conn, %{})
      character = updated_character(result)

      assert character.meta.vitals.jingli == 4000
      assert result.session["respirate"] == nil
      assert character.meta.short_desc == nil
      assert character.meta.temp["pending/respirate"] == nil
      assert output_text(result) =~ "你将真气分压回丹田，站了起来。"
      assert Enum.any?(vision_texts(result), &(&1 =~ "张三深吸一口气"))
      # 不走战斗停手文案
      refute output_text(result) =~ "收住招式"
    end

    test "非吐纳时 halt 仍走原战斗停手逻辑" do
      p = player()
      conn = build_conn(p)
      result = HaltCommand.run(conn, %{})
      assert output_text(result) =~ "你收住招式，退开几步。"
    end
  end

  describe "JingliLimit（瓶颈天花板，LPC query_current_jingli_limit 可表达部分）" do
    test "magic_points/30 + int*30，无 animaout" do
      # int=20 → 600；magic_points=0 → 600
      stats = %Stats{int: 20}
      assert JingliLimit.current(stats, player()) == 600
    end

    test "animaout 时 +40%（先乘后除）" do
      # 600 + 600*4/10 = 600 + 240 = 840
      stats = %Stats{int: 20}
      p = player(env: %{mud_age: 10 * 2_628_000, animaout: true})
      assert JingliLimit.current(stats, p) == 840
    end

    test "magic_points 计入（attributes 字符串键）" do
      # 90/30=3 → 603；animaout 再 +div(603*4,10)=241 → 844
      stats = %Stats{int: 20}

      p =
        player(
          attributes: %{"magic_points" => 90},
          env: %{mud_age: 10 * 2_628_000, animaout: true}
        )

      assert JingliLimit.current(stats, p) == 844
    end

    test "character 为 nil 时按无额外状态处理" do
      stats = %Stats{int: 20}
      assert JingliLimit.current(stats) == 600
      assert JingliLimit.current(stats, nil) == 600
    end
  end

  describe "look 姿态行（LPC char.c::short() 的 short_desc 压过默认行）" do
    test "short_desc 非空时渲染「名字+姿态」" do
      p = player(short_desc: @short_desc)
      line = LookView.render("_character", %{character: p, viewer: nil})
      assert line =~ "张三" <> @short_desc
    end

    test "short_desc 为空回默认姓名行" do
      p = player(short_desc: nil)
      line = LookView.render("_character", %{character: p, viewer: nil})
      assert line =~ "张三"
      refute line =~ @short_desc
    end
  end

  # ---- 测试辅助 ----

  # build_conn 的 session 为空 map；tick/halt 读 session["respirate"]，
  # 这里直接注入（与生产里 command 的 put_session 等价）。
  defp put_session_for_test(conn, key, value) do
    %{conn | session: Map.put(conn.session || %{}, key, value)}
  end

  # 取 {文本, opts} 形式的房间广播（断言 exclude_actor 语义用）。
  # Conn.publish_message 的 publish 项为 {:publish, channel, payload, opts, fun}；
  # vision 的 exclude_actor 放在 payload（Event.Message）的 meta 里——具体形态以
  # 第一个命中的分支返回什么为准，不锁定 opts 的内部结构（§60 同款教训）。
  defp conn_publish_broadcasts(conn) do
    Enum.flat_map(conn.private.channel_changes || [], fn
      {:publish, "rooms:test:room", %Kalevala.Event{data: %{text: text, meta: meta}}, opts, _fun} ->
        [{text, broadcast_opts(opts, meta)}]

      {:publish, "rooms:test:room", %Kalevala.Event{data: %{text: text}}, opts, _fun} ->
        [{text, broadcast_opts(opts, nil)}]

      {:publish, "rooms:test:room", text, opts, _fun} when is_binary(text) ->
        [{text, broadcast_opts(opts, nil)}]

      _ ->
        []
    end)
  end

  defp broadcast_opts(opts, event_meta) do
    cond do
      is_map(event_meta) and map_size(event_meta) > 0 -> Map.to_list(event_meta)
      is_list(opts) -> opts
      true -> []
    end
  end
end
