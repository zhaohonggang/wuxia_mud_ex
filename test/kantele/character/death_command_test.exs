defmodule Kantele.Character.DeathCommandTest do
  @moduledoc """
  T5 生死玄关命令 `death`（对应 LPC `cmds/skill/death.c`）。

  覆盖：
  - 路由：`death` 解析到 `Kantele.Character.DeathCommand`。
  - 十道门槛的**拒绝文案逐字对齐**（顺序与 LPC `main()` 一致）。
  - 通过门槛后的单轮判定 `try_death/2`：`:continue` / `:meditate` / `:success`。
  - 打通后 `env[:death]` 落位，`DeathPenalty.death_gate?/1` 为真。
  """

  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.Combat
  alias Kantele.Character.DeathCommand
  alias Kantele.Character.DeathPenalty
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  @safe_room_flags ["no_fight", "sleep_room"]

  describe "路由解析" do
    test "death 路由到 DeathCommand" do
      assert {:ok, parsed} = Kantele.Character.Commands.parse("death")
      assert parsed.module == DeathCommand
    end
  end

  describe "十道门槛（拒绝文案逐字对齐 LPC）" do
    test "1. 未练成元婴出世" do
      conn = run(env: %{})
      assert text(conn) == "你还没有练成元婴出世，谈什么生死玄关？\n"
    end

    test "2. 已打通生死玄关" do
      conn = run(env: %{animaout: true, death: true})
      assert text(conn) == "你已经打通生死玄关了，没有必要再来一遍！\n"
    end

    test "3. 房间非 no_fight" do
      conn = run(env: %{animaout: true}, room_flags: ["sleep_room"])
      assert text(conn) == "在这里打通生死玄关？不太安全吧？\n"
    end

    test "4. 房间非 sleep_room" do
      conn = run(env: %{animaout: true}, room_flags: ["no_fight"])
      assert text(conn) == "你得找一个能够休息的地方闭关修行。\n"
    end

    test "5. 忙碌" do
      conn = run(env: %{animaout: true}, combat: Combat.start_busy(Combat.new(), 3))
      assert text(conn) == "你现在正忙着呢。\n"
    end

    test "6. 可用潜能不足 1000" do
      conn = run(env: %{animaout: true}, potential: 1500, learned_points: 600)
      assert text(conn) == "你的潜能不够，没法闭关修行以打通生死玄关。\n"
    end

    test "6b. 可用潜能恰好 1000 → 放行（LPC < 1000 严格）" do
      conn = run(env: %{animaout: true}, potential: 1000, learned_points: 0)
      refute text(conn) == "你的潜能不够，没法闭关修行以打通生死玄关。\n"
    end

    test "7. 气不足 90%" do
      conn = run(env: %{animaout: true}, qi: 89, max_qi: 100)
      assert text(conn) == "你现在的气太少了，无法静心闭关。\n"
    end

    test "8. 精不足 90%" do
      conn = run(env: %{animaout: true}, jing: 89, max_jing: 100)
      assert text(conn) == "你现在的精太少了，无法静心闭关。\n"
    end

    test "9. max_jingli 不足 2000" do
      conn = run(env: %{animaout: true}, max_jingli: 1999, jingli: 1999)
      assert text(conn) == "你觉得精力颇有不足，看来目前还难以打通生死玄关。\n"
    end

    test "10. 精力不足 90%" do
      conn = run(env: %{animaout: true}, max_jingli: 3000, jingli: 2699)
      assert text(conn) == "你现在的精力太少了，无法静心闭关。\n"
    end

    test "门槛顺序：潜能检查先于气/精" do
      conn =
        run(
          env: %{animaout: true},
          potential: 0,
          learned_points: 0,
          qi: 1,
          max_qi: 100,
          jing: 1,
          max_jing: 100
        )

      assert text(conn) == "你的潜能不够，没法闭关修行以打通生死玄关。\n"
    end
  end

  describe "单轮判定 try_death/2" do
    test "random(10) != 0 → :continue（9/10）" do
      c = character(env: %{animaout: true})
      assert DeathCommand.try_death(c, fn _n -> 2 end) == :continue
    end

    test "掷中 1/10 且 random(40000) < int → :success" do
      c = character(env: %{animaout: true}, int: 20)

      rand = fn
        10 -> 1
        40_000 -> 20
      end

      assert DeathCommand.try_death(c, rand) == :success
    end

    test "掷中 1/10 但 random(40000) >= int → :meditate" do
      c = character(env: %{animaout: true}, int: 20)

      rand = fn
        10 -> 1
        40_000 -> 21
      end

      assert DeathCommand.try_death(c, rand) == :meditate
    end

    test "int 越大越容易成功（int=40000 → random(40000) 恒 < int）" do
      c = character(env: %{animaout: true}, int: 40_000)

      rand = fn
        10 -> 1
        40_000 -> 40_000
      end

      assert DeathCommand.try_death(c, rand) == :success
    end
  end

  describe "打通落地" do
    test "grant_death_gate/1 写 env[:death]，death_gate?/1 随之为真" do
      c = character(env: %{animaout: true})
      refute DeathPenalty.death_gate?(c)

      c = DeathCommand.grant_death_gate(c)
      assert DeathPenalty.death_gate?(c)
      assert c.meta.env[:death] == true
    end

    test "打通后掉技能概率从 100% 降为按实战经验分档" do
      c = character(env: %{animaout: true}, combat_exp: 20_000_000)
      assert DeathPenalty.skill_loss_chance(c) == 100

      c = DeathCommand.grant_death_gate(c)
      assert DeathPenalty.skill_loss_chance(c) == 20
    end
  end

  # ---------------------------------------------------------------------------
  # helpers
  # ---------------------------------------------------------------------------

  defp run(opts) do
    flags = Keyword.get(opts, :room_flags, @safe_room_flags)
    DeathCommand.run(build_conn(character(opts)), %{room_flags: flags})
  end

  defp character(opts) do
    vitals = %Vitals{
      jing: Keyword.get(opts, :jing, 1000),
      max_jing: Keyword.get(opts, :max_jing, 1000),
      jingli: Keyword.get(opts, :jingli, 3000),
      max_jingli: Keyword.get(opts, :max_jingli, 3000),
      qi: Keyword.get(opts, :qi, 1000),
      max_qi: Keyword.get(opts, :max_qi, 1000)
    }

    stats = %Stats{
      str: 20,
      dex: 20,
      con: 20,
      int: Keyword.get(opts, :int, 20),
      combat_exp: Keyword.get(opts, :combat_exp, 1000),
      potential: Keyword.get(opts, :potential, 5000),
      learned_points: Keyword.get(opts, :learned_points, 0)
    }

    %Kalevala.Character{
      id: "death-cmd-#{System.unique_integer([:positive])}",
      name: "闭关测试者#{System.unique_integer([:positive])}",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Keyword.get(opts, :combat, Combat.new()),
        damage: %{},
        temp: %{},
        env: Keyword.get(opts, :env, %{})
      }
    }
  end

  defp text(conn) do
    conn.output
    |> Enum.filter(&match?(%Kalevala.Character.Conn.Text{}, &1))
    |> Enum.map(& &1.data)
    |> Enum.join()
  end
end
