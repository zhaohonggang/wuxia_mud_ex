defmodule Kantele.Character.JingzuoCommandTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.JingzuoCommand
  alias Kantele.Character.JingzuoEvent
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  defp player(opts \\ []) do
    vitals = %Vitals{
      jing: Keyword.get(opts, :jing, 2000),
      max_jing: Keyword.get(opts, :max_jing, 2000),
      base_jing: 2000,
      jingli: 2000,
      neili: 9000,
      max_neili: 10000,
      max_jingli: 2000,
      qi: 5000,
      max_qi: 5000,
      base_qi: 5000
    }

    stats = %Stats{
      str: 20,
      dex: 20,
      con: 20,
      int: Keyword.get(opts, :int, 20),
      skills: Keyword.get(opts, :skills, %{"mahayana" => 50, "force" => 50}),
      mapped: %{},
      performs: MapSet.new(),
      combat_exp: Keyword.get(opts, :combat_exp, 1000),
      score: 0,
      potential: Keyword.get(opts, :potential, 100),
      learned_points: 0,
      weiwang: 0
    }

    combat = Kantele.Character.Combat.new()

    combat =
      cond do
        Keyword.get(opts, :busy, false) ->
          %{combat | busy: 3}

        Keyword.get(opts, :fighting, false) ->
          %{
            combat
            | enemies: [
                %{id: "npc-1", name: "山贼", room_id: Keyword.get(opts, :room_id, "test:room")}
              ]
          }

        true ->
          combat
      end

    family =
      Keyword.get(opts, :family, %{name: "峨嵋派", master_id: "wang_chongjiu", master_name: "王重九"})

    env = %{}
    env = if opts[:jingzuo_time], do: Map.put(env, "jingzuo_time", opts[:jingzuo_time]), else: env
    env = if opts[:doing], do: Map.put(env, "doing", opts[:doing]), else: env

    temp = if opts[:doing], do: %{"doing" => opts[:doing]}, else: %{}

    meta = %PlayerMeta{
      vitals: vitals,
      stats: stats,
      combat: combat,
      family: family,
      env: env,
      temp: temp
    }

    meta =
      if opts[:seated] do
        meta
        |> Map.put(
          :temp,
          meta.temp
          |> Map.put("block_msg/all", 1)
          |> Map.put("jingzuo", true)
        )
        |> Map.put(:env, meta.env |> Map.put("no_get", 1) |> Map.put("no_get_from", 1))
        |> Map.put(:short_desc, " <静坐中>")
      else
        meta
      end

    %Kalevala.Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "test:room"),
      inventory: [],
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

  # channel_changes 为 prepend 序，逆序得时间序
  defp published_text(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.flat_map(fn
      {:publish, _channel, %Kalevala.Event{topic: Kalevala.Event.Message, data: data}, _, _} ->
        [to_string(Map.get(data, :text) || Map.get(data, "text") || "")]

      _ ->
        []
    end)
    |> Enum.join("")
  end

  defp updated_character(conn) do
    conn.private.update_character || conn.character
  end

  describe "jingzuo 命令（守卫序照 LPC main/2）" do
    test "路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("jingzuo")
      assert parsed.module == JingzuoCommand
    end

    test "非峨嵋派弟子拒绝静坐（LPC 原文双写「才会才能」）" do
      p = player(family: %{name: "少林派", master_id: "master1", master_name: "大师"})
      conn = JingzuoCommand.run(build_conn(p), %{})
      assert output_text(conn) =~ "只有峨嵋派弟子才会才能静坐！"
    end

    test "无门派拒绝静坐" do
      conn = JingzuoCommand.run(build_conn(player(family: nil)), %{})
      assert output_text(conn) =~ "只有峨嵋派弟子才会才能静坐！"
    end

    test "守卫序：family 先于 busy（旧实现 busy 先行）" do
      p = player(busy: true, family: %{name: "少林派", master_id: "m1", master_name: "大师"})
      conn = JingzuoCommand.run(build_conn(p), %{})
      assert output_text(conn) =~ "只有峨嵋派弟子才会才能静坐！"
    end

    test "受伤太重拒绝（eff_jing<50，当前 jing 高也不行）" do
      # jing=2000 但 max_jing=30 → eff_jing 门拦截（旧实现误用当前 jing）
      p = player(jing: 2000, max_jing: 30)
      conn = JingzuoCommand.run(build_conn(p), %{})
      assert output_text(conn) =~ "你受伤太重，无法定心静坐。"
    end

    test "忙乱中拒绝静坐" do
      conn = JingzuoCommand.run(build_conn(player(busy: true)), %{})
      assert output_text(conn) =~ "你正忙着呢！"
    end

    test "战斗中拒绝静坐" do
      conn = JingzuoCommand.run(build_conn(player(fighting: true)), %{})
      assert output_text(conn) =~ "战斗中想静坐？你不要命啦！"
    end

    test "冷却中拒绝静坐（env jingzuo_time）" do
      p = player(jingzuo_time: System.system_time(:second) - 30)
      conn = JingzuoCommand.run(build_conn(p), %{})
      assert output_text(conn) =~ "你刚才静坐过，现在头脑一片空白。"
    end

    test "大乘般涅磐功不足拒绝静坐（raw 40 门）" do
      p = player(skills: %{"mahayana" => 30, "force" => 50})
      conn = JingzuoCommand.run(build_conn(p), %{})
      assert output_text(conn) =~ "你的大乘般涅磐功还太浅薄了，没法静心静坐。"
    end

    test "仅 force 高不足以静坐（mahayana 真门）" do
      p = player(skills: %{"force" => 100})
      conn = JingzuoCommand.run(build_conn(p), %{})
      assert output_text(conn) =~ "你的大乘般涅磐功还太浅薄了，没法静心静坐。"
    end

    test "成功：私有两行 + 房间 vision + 状态位 + 延迟事件" do
      conn = JingzuoCommand.run(build_conn(player()), %{})

      assert output_text(conn) =~ "你往床上盘膝一坐，开始静坐。\n不一会儿，你神游天外，物我两忘。\n"
      assert published_text(conn) =~ "一躬身，坐了下来，闭目端念，静心打坐。"

      updated = updated_character(conn)
      assert updated.meta.temp["block_msg/all"] == 1
      assert updated.meta.temp["jingzuo"] == true
      assert updated.meta.env["no_get"] == 1
      assert updated.meta.env["no_get_from"] == 1
      assert updated.meta.short_desc == " <静坐中>"

      assert [%Kalevala.Event.Delayed{topic: "jingzuo/wakeup", delay: delay}] = conn.events
      assert delay >= 1000 and delay <= 46_000

      # 静坐中再调用 jingzuo：LPC 无 doing 守卫，当前 jing/eff 不变时
      # 会再次走入；但 block_msg 不拦截（EX 与 LPC 一致，无重入守卫），
      # 此处仅验证不崩溃（状态位保持）。
      conn2 = JingzuoCommand.run(build_conn(updated), %{})
      text2 = output_text(conn2)
      assert text2 =~ "你往床上盘膝一坐"
    end
  end

  describe "jingzuo/wakeup 结算（LPC wakeup/2）" do
    test "结算：扣 jing 伤 + 得 exp/potential + 清状态位 + 写 jingzuo_time" do
      p = player(seated: true, jing: 1000, max_jing: 1000, combat_exp: 1000, potential: 100)
      conn = JingzuoEvent.wakeup(build_conn(p), %Kalevala.Event{data: %{}})

      updated = updated_character(conn)

      # damage jing 15 + wound jing 3（非 no_fight 房间）：jing=1000-15=985，
      # max_jing=997；wound 夹当前值不超 max
      assert updated.meta.vitals.jing == 985
      assert updated.meta.vitals.max_jing == 997

      # combat_exp 1000 → exppot=0；addc = random(50)/3 + 0 ∈ [0,16]
      assert updated.meta.stats.combat_exp >= 1000
      assert updated.meta.stats.combat_exp <= 1016

      # potential 100 → addp = random(50)/5 + int(20/10=2) ∈ [2,11]，受上限（22000+）
      assert updated.meta.stats.potential >= 102
      assert updated.meta.stats.potential <= 111

      # 状态位清尽 + jingzuo_time 写 env
      assert Map.get(updated.meta.temp, "block_msg/all") == nil
      assert Map.get(updated.meta.temp, "jingzuo") == nil
      assert Map.get(updated.meta.env, "no_get") == nil
      assert Map.get(updated.meta.env, "no_get_from") == nil
      assert is_integer(updated.meta.env["jingzuo_time"])
      assert updated.meta.short_desc == nil

      # 文案：vision 先、私有后
      vision_text = published_text(conn)
      priv_text = output_text(conn)
      assert vision_text =~ "静坐完毕，缓缓睁眼，长长吐了一口气。"
      assert priv_text =~ "你静坐完毕，感觉到好累。\n"
      refute priv_text =~ "缓缓睁眼"
    end

    test "潜在上限钳制：potential 已达上限时不超上限" do
      # int=20 → limit = learned(0) + 20*100 + 20000 = 22000
      p = player(seated: true, potential: 21_999)
      conn = JingzuoEvent.wakeup(build_conn(p), %Kalevala.Event{data: %{}})
      updated = updated_character(conn)
      assert updated.meta.stats.potential <= 22_000
      assert updated.meta.stats.potential >= 21_999
    end

    test "character_id 不符时不结算（迟到事件防串扰）" do
      p = player(seated: true, jing: 1000)
      conn = JingzuoEvent.wakeup(build_conn(p), %Kalevala.Event{data: %{character_id: "other"}})
      assert updated_character(conn).meta.vitals.jing == 1000
    end

    test "结算后立即再静坐被冷却拦截（env jingzuo_time）" do
      p = player(seated: true)
      conn = JingzuoEvent.wakeup(build_conn(p), %Kalevala.Event{data: %{}})
      updated = updated_character(conn)

      conn2 = JingzuoCommand.run(build_conn(updated), %{})
      assert output_text(conn2) =~ "你刚才静坐过，现在头脑一片空白。"
    end
  end
end
