defmodule Kantele.Character.PerformCommandTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.PerformCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  defp player() do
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
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: combat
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

  describe "perform 命令" do
    test "格式错误提示" do
      p = player()
      conn = PerformCommand.run(build_conn(p), %{"action" => "liuxinjian"})
      text = output_text(conn)

      assert text =~ "用法：perform"
    end

    test "未使用的武功提示" do
      p = player()
      conn = PerformCommand.run(build_conn(p), %{"action" => "feilong-jian.fei"})
      text = output_text(conn)

      assert text =~ "你并没有使用这项武功"
    end

    test "perform 路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("perform liuxin-jian.liu")
      assert parsed.module == PerformCommand
    end

    test "左右互搏双招：无 zuoyou-hubo 时拒绝（and）" do
      p = player()
      conn = PerformCommand.run(build_conn(p), %{"action" => "sword.hua and sword.xi"})
      text = output_text(conn)

      assert text =~ "三头六臂"
    end

    test "左右互搏双招：twice 同样识别为双招" do
      p = player()
      conn = PerformCommand.run(build_conn(p), %{"action" => "strike.zhen twice"})
      text = output_text(conn)

      assert text =~ "三头六臂"
    end

    test "左右互搏双招：等级足够但不在战斗中时拒绝" do
      p = player()

      stats = %{p.meta.stats | skills: %{"zuoyou-hubo" => 101}}
      p = %{p | meta: %{p.meta | stats: stats}}

      conn = PerformCommand.run(build_conn(p), %{"action" => "sword.hua twice"})
      text = output_text(conn)

      assert text =~ "只有战斗中才能施展左右互搏"
    end
  end

  describe "疗伤目标选择（sun-finger/heal）" do
    defp heal_player() do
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
        skills: %{"sun-finger" => 100},
        mapped: %{"finger" => "sun-finger"},
        performs: MapSet.new(["sun-finger/heal"]),
        combat_exp: 1000,
        score: 0,
        potential: 100,
        weiwang: 0
      }

      combat = Kantele.Character.Combat.new()

      %Kalevala.Character{
        id: "player-1",
        name: "张三",
        pid: self(),
        room_id: "test:room",
        inventory: [],
        meta: %PlayerMeta{
          vitals: vitals,
          stats: stats,
          combat: combat
        }
      }
    end

    test "未指定疗伤目标时报错（对照 LPC heal.c 无 target 分支）" do
      p = heal_player()
      conn = PerformCommand.run(build_conn(p), %{"action" => "sun-finger.heal"})
      text = output_text(conn)

      assert text =~ "你要用真气为谁疗伤？"
    end

    test "指定目标名会写入 conn.params 供 run/1 读取" do
      p = heal_player()
      conn = PerformCommand.run(build_conn(p), %{"action" => "sun-finger.heal 李四"})

      assert conn.params["target"] == "李四"
    end

    test "指定但房间中不存在的目标时报错" do
      p = heal_player()
      conn = PerformCommand.run(build_conn(p), %{"action" => "sun-finger.heal 李四"})
      text = output_text(conn)

      assert text =~ "这里没有这个人。"
    end
  end
end
