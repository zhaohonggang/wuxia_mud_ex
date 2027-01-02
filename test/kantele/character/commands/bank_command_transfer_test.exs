defmodule Kantele.Character.BankCommandTransferTest do
  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Character.BankCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Character.Combat
  alias Kantele.Character.Presence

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

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp player(opts \\ []) do
    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: Keyword.get(opts, :pid, self()),
      room_id: "test:room",
      meta: %PlayerMeta{
        vitals: Vitals.new(),
        stats: Stats.new(),
        combat: Keyword.get(opts, :combat, Combat.new()),
        coins: Keyword.get(opts, :coins, 0),
        bank_coins: Keyword.get(opts, :bank_coins, 0)
      }
    }
  end

  # 命令经 put_character 把更新后的角色写入 conn.private.update_character
  defp updated_meta(conn), do: (conn.private.update_character || conn.character).meta

  describe "transfer 命令——在线目标（Presence.characters() 查到）" do
    test "转账双方余额均更新，文案正确" do
      sender = player(name: "张三", bank_coins: 20_000, coins: 0)
      target = player(name: "李四", bank_coins: 0, coins: 0)

      Presence.track(sender)
      Presence.track(target)

      conn = BankCommand.run(build_conn(sender), %{"rest" => "transfer 1 gold to 李四"})

      assert output_text(conn) =~ "你从银号里划转一两黄金到李四的帐户上"
      # 发起方扣款
      assert updated_meta(conn).bank_coins == 10_000
      # 目标方贷记（Presence 里的角色 struct 已被更新）
      online_target = Enum.find(Presence.characters(), fn c -> c.name == "李四" end)
      assert online_target.meta.bank_coins == 10_000
    end

    test "目标有已有余额，转账后累加" do
      sender = player(name: "张三", bank_coins: 20_000)
      target = player(name: "李四", bank_coins: 5_000)

      Presence.track(sender)
      Presence.track(target)

      conn = BankCommand.run(build_conn(sender), %{"rest" => "transfer 1 gold to 李四"})

      assert updated_meta(conn).bank_coins == 10_000
      online_target = Enum.find(Presence.characters(), fn c -> c.name == "李四" end)
      assert online_target.meta.bank_coins == 15_000
    end

    test "用 zhuan 别名转账" do
      sender = player(name: "张三", bank_coins: 20_000)
      target = player(name: "李四", bank_coins: 0)

      Presence.track(sender)
      Presence.track(target)

      conn = BankCommand.zhuan(build_conn(sender), %{"rest" => "1 gold to 李四"})

      assert output_text(conn) =~ "你从银号里划转一两黄金到李四的帐户上"
      assert updated_meta(conn).bank_coins == 10_000
    end
  end

  describe "transfer 命令——离线目标（注入 find_target 绕过 DB）" do
    test "转账双方余额均更新，文案正确" do
      sender = player(name: "张三", bank_coins: 20_000)
      target = player(name: "王五", bank_coins: 0)

      conn =
        BankCommand.transfer(
          build_conn(sender),
          "1",
          "gold",
          "王五",
          fn _who -> target end
        )

      assert output_text(conn) =~ "你从银号里划转一两黄金到王五的帐户上"
      assert updated_meta(conn).bank_coins == 10_000
    end

    test "目标有已有余额，转账后累加" do
      sender = player(name: "张三", bank_coins: 20_000)
      target = player(name: "王五", bank_coins: 5_000)

      conn =
        BankCommand.transfer(
          build_conn(sender),
          "1",
          "gold",
          "王五",
          fn _who -> target end
        )

      assert output_text(conn) =~ "你从银号里划转一两黄金到王五的帐户上"
      assert updated_meta(conn).bank_coins == 10_000
    end

    test "目标不存在时提示没有这个人" do
      sender = player(name: "张三", bank_coins: 20_000)

      conn =
        BankCommand.transfer(
          build_conn(sender),
          "1",
          "gold",
          "不存在的人",
          fn _who -> nil end
        )

      assert output_text(conn) =~ "没有这个人"
      # 状态不变
      assert updated_meta(conn).bank_coins == 20_000
    end
  end

  describe "transfer 命令——金额与余额校验（在目标查找前拒绝）" do
    test "金额 < 1 被拒绝" do
      sender = player(name: "张三", bank_coins: 20_000)
      conn = BankCommand.run(build_conn(sender), %{"rest" => "transfer 0 gold to 李四"})
      assert output_text(conn) =~ "你想转帐多少钱"
      assert updated_meta(conn).bank_coins == 20_000
    end

    test "金额 > 10000 被拒绝" do
      sender = player(name: "张三", bank_coins: 20_000)
      conn = BankCommand.run(build_conn(sender), %{"rest" => "transfer 10001 gold to 李四"})
      assert output_text(conn) =~ "这么大数目有洗钱嫌疑"
      assert updated_meta(conn).bank_coins == 20_000
    end

    test "余额不足被拒绝" do
      sender = player(name: "张三", bank_coins: 100)
      conn = BankCommand.run(build_conn(sender), %{"rest" => "transfer 1 gold to 李四"})
      assert output_text(conn) =~ "你存的钱不够转帐"
      assert updated_meta(conn).bank_coins == 100
    end

    test "非法货币被拒绝" do
      sender = player(name: "张三", bank_coins: 20_000)
      conn = BankCommand.run(build_conn(sender), %{"rest" => "transfer 1 diamond to 李四"})
      assert output_text(conn) =~ "没有这种货币"
      assert updated_meta(conn).bank_coins == 20_000
    end

    test "银面额转账：100 银 = 一两黄金" do
      sender = player(name: "张三", bank_coins: 20_000)
      target = player(name: "李四", bank_coins: 0)

      Presence.track(sender)
      Presence.track(target)

      conn = BankCommand.run(build_conn(sender), %{"rest" => "transfer 100 silver to 李四"})

      assert output_text(conn) =~ "你从银号里划转一两黄金到李四的帐户上"
      assert updated_meta(conn).bank_coins == 10_000
    end
  end

  describe "transfer 命令——前置守卫" do
    test "发送者忙碌时拒绝" do
      sender = player(name: "张三", bank_coins: 20_000, combat: %Combat{busy: 1})
      conn = BankCommand.run(build_conn(sender), %{"rest" => "transfer 1 gold to 李四"})
      assert output_text(conn) =~ "你还是等有空了再说吧"
      assert updated_meta(conn).bank_coins == 20_000
    end

    test "发送者战斗中时拒绝" do
      sender =
        player(
          name: "张三",
          bank_coins: 20_000,
          combat: %Combat{enemies: [%{name: "敌人", pid: self()}]}
        )

      conn = BankCommand.run(build_conn(sender), %{"rest" => "transfer 1 gold to 李四"})
      assert output_text(conn) =~ "我这儿正忙着呢"
      assert updated_meta(conn).bank_coins == 20_000
    end
  end
end
