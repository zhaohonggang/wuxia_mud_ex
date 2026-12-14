defmodule Kantele.Character.WizardDiagnosticsTest do
  @moduledoc """
  #8 W1：巫师日常排查命令（11 项）。

  对齐 LPC `cmds/arch/{examine,find,findusr,status1}.c` 与
  `cmds/wiz/{cost,ff,ilist,qload,ulist,weight,whohave}.c` 的权限门、文案、
  成功行为；LPC 驱动概念（VFS/eval_cost/load_average/deep_inherit_list）
  按仓库文件、BEAM 时钟/运行队列、Elixir 模块关系做等价实现。
  """

  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kalevala.Character
  alias Kalevala.Character.Conn
  alias Kantele.Character.{Commands, Stats, WizardDiagnostics, WizardDiagnosticsCommand}
  alias Kantele.Character.PlayerMeta

  defp player(opts \\ []) do
    level = Keyword.get(opts, :wiz_level, 0)
    exp = Keyword.get(opts, :exp, 0)
    coins = Keyword.get(opts, :coins, 0)
    name = Keyword.get(opts, :name, "张三")

    stats = %Stats{str: Keyword.get(opts, :str, 10), int: 10, con: 10, dex: 10, combat_exp: exp}

    meta = %PlayerMeta{
      stats: stats,
      env: Keyword.get(opts, :env, %{}),
      marks: Keyword.get(opts, :marks, %{}),
      coins: coins,
      bank_coins: Keyword.get(opts, :bank_coins, 0)
    }

    %Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: name,
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "test:wiz:room"),
      attributes: %{"wiz_level" => level},
      meta: meta,
      inventory: Keyword.get(opts, :inventory, [])
    }
  end

  defp wizard(opts \\ []), do: player(Keyword.merge([wiz_level: 1], opts))
  defp arch(opts \\ []), do: player(Keyword.merge([wiz_level: 2], opts))

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  describe "命令路由" do
    test "11 个 W1 动词全部命中 WizardDiagnosticsCommand" do
      verbs = [
        "examine",
        "find",
        "findusr",
        "status1",
        "ilist",
        "ulist",
        "whohave",
        "cost",
        "weight",
        "ff",
        "qload"
      ]

      for verb <- verbs do
        assert {:ok, parsed} = Commands.parse(verb)
        assert parsed.module == WizardDiagnosticsCommand, "#{verb} 路由错误"
      end
    end

    test "findusr 不被 find 吞掉；带参解析正确" do
      assert {:ok, parsed} = Commands.parse("findusr 李四")
      assert parsed.function == :findusr
      assert parsed.params["name"] == "李四"

      assert {:ok, parsed} = Commands.parse("find foo in docs")
      assert parsed.function == :find
      assert parsed.params["arg"] == "foo in docs"
    end
  end

  describe "权限门" do
    test "examine/find/findusr 拒绝 wizard（需要 arch）" do
      conn = build_conn(wizard())

      assert output_text(WizardDiagnosticsCommand.examine(conn, %{})) ==
               "你没有权限执行这个指令。\n"

      assert output_text(WizardDiagnosticsCommand.find(conn, %{"arg" => "x in docs"})) ==
               "你没有权限执行这个指令。\n"

      assert output_text(WizardDiagnosticsCommand.findusr(conn, %{"name" => "李四"})) ==
               "你没有权限执行这个指令。\n"
    end

    test "ulist/qload/cost/weight 拒绝 mortal" do
      conn = build_conn(player())

      assert output_text(WizardDiagnosticsCommand.ulist(conn, %{})) ==
               "你没有权限执行这个指令。\n"

      assert output_text(WizardDiagnosticsCommand.qload(conn, %{})) ==
               "你没有权限执行这个指令。\n"

      assert output_text(WizardDiagnosticsCommand.cost(conn, %{"cmd" => "ulist"})) ==
               "你没有权限执行这个指令。\n"

      assert output_text(WizardDiagnosticsCommand.weight(conn, %{"action" => "light"})) ==
               "你没有权限执行这个指令。\n"
    end
  end

  describe "examine —— LPC is_illegal/1" do
    test "姓名只有一个字" do
      character = player(name: "一", coins: 0)
      {reason, _} = WizardDiagnostics.examine_character(character)
      assert reason =~ "姓名只有一个汉字，需要修复。"
    end

    test "黄金超过 2000 两" do
      character = player(coins: 20_010_000)
      {reason, _} = WizardDiagnostics.examine_character(character)
      assert reason =~ "拥有 2001 两黄金"
    end

    test "经验 1M 以内拥有 1000 两黄金" do
      character = player(coins: 10_000_000)
      {reason, _} = WizardDiagnostics.examine_character(character)
      assert reason =~ "经验 1M 以内拥有 1000 两黄金"
    end

    test "经验增长过快（last_examine 采样）" do
      now = :os.system_time(:second)

      character =
        player(
          exp: 2_000_000,
          coins: 0,
          marks: %{
            "last_examine/combat_exp" => 0,
            "last_examine/time" => now - 600
          }
        )

      {reason, _} = WizardDiagnostics.examine_character(character)
      assert reason =~ "平均经验速度太快(200000/分钟:"
    end

    test "14 岁拥有 100 两黄金" do
      character = player(coins: 1_000_000, env: %{"mud_age" => 86_399})
      {reason, _} = WizardDiagnostics.examine_character(character)
      assert reason =~ "14岁拥有 100 两黄金"
    end

    test "正常数据返回 nil 并更新采样点" do
      character = player(coins: 100)
      {reason, updates} = WizardDiagnostics.examine_character(character)
      assert reason == nil
      assert Map.has_key?(updates, "last_examine/combat_exp")
      assert Map.has_key?(updates, "last_examine/time")
    end

    test "examine 无参提示格式" do
      conn = build_conn(arch()) |> WizardDiagnosticsCommand.examine(%{})
      assert output_text(conn) == "指令格式：examine [-u] <玩家ID> | -all\n"
    end
  end

  describe "find —— 仓库文件搜索" do
    test "按文件名搜索" do
      assert {:ok, text} =
               WizardDiagnostics.search_files("wizard_diagnostics in lib/kantele/character")

      assert text =~ "wizard_diagnostics.ex"
      assert text =~ "一共找到"
    end

    test "按内容搜索（-c）" do
      assert {:ok, text} = WizardDiagnostics.search_files("W1 巫师日常排查 in lib/kantele/character -c")

      assert text =~ "wizard_diagnostics.ex"
    end

    test "拒绝仓库外路径" do
      assert {:error, text} = WizardDiagnostics.search_files("x in ..")
      assert text =~ "只能搜索仓库内"
    end

    test "格式错误提示" do
      assert {:error, text} = WizardDiagnostics.search_files("bad args")
      assert text == "指令格式：find <文件名|内容> in <目录名|文件名> [-c]\n"
    end
  end

  describe "findusr / ulist / status1 / qload" do
    test "findusr 找不到玩家时按 LPC 文案回复" do
      conn = build_conn(arch()) |> WizardDiagnosticsCommand.findusr(%{"name" => "不存在的人"})
      assert output_text(conn) == "咦... 没有这个人呀?\n"
    end

    test "findusr 参数缺失时按 LPC 文案回复" do
      conn = build_conn(arch()) |> WizardDiagnosticsCommand.findusr(%{})
      assert output_text(conn) == "argument error!\n"
    end

    test "ulist 可列出在线玩家（空列表也可安全渲染）" do
      conn = build_conn(wizard()) |> WizardDiagnosticsCommand.ulist(%{})
      assert is_binary(output_text(conn))
    end

    test "status1 默认 / object / detail 三个分支都可渲染" do
      conn = build_conn(wizard())

      assert output_text(WizardDiagnosticsCommand.status1(conn, %{})) =~ "系统状态"

      assert output_text(WizardDiagnosticsCommand.status1(conn, %{"arg" => "object"})) =~
               "BEAM 进程"

      assert output_text(WizardDiagnosticsCommand.status1(conn, %{"arg" => "detail"})) =~ "模块进程分布"
    end

    test "qload 输出 BEAM 运行队列" do
      conn = build_conn(wizard()) |> WizardDiagnosticsCommand.qload(%{})
      assert output_text(conn) =~ "run_queue="
    end
  end

  describe "whohave" do
    test "按 item_id 匹配背包物品" do
      item = %Kalevala.World.Item{id: "potion", name: "金创药"}
      instance = %{item_id: "potion", item: item}
      character = player(name: "李四", inventory: [instance])

      text = WizardDiagnostics.whohave_text("potion", [character])
      assert text =~ "李四:"
      assert text =~ "金创药"
    end

    test "不匹配时无输出" do
      character = player(inventory: [])
      assert WizardDiagnostics.whohave_text("potion", [character]) == ""
    end

    test "whohave 无参提示格式" do
      conn = build_conn(wizard()) |> WizardDiagnosticsCommand.whohave(%{})
      assert output_text(conn) == "指令格式  whohave  <id>\n"
    end
  end

  describe "weight —— LPC light/heavy/origin" do
    test "light 减半并写回角色状态" do
      conn = build_conn(wizard(env: %{"weight" => 1_000_000}))

      result = WizardDiagnosticsCommand.weight(conn, %{"action" => "light"})
      assert output_text(result) =~ "哗！你觉得你变得轻了一些。"
      updated = result.private.update_character
      assert updated.meta.env["weight"] == 500_000
    end

    test "heavy 翻倍" do
      assert WizardDiagnostics.weight_change("heavy", player(env: %{"weight" => 100})) ==
               {:ok, 200, "重"}
    end

    test "origin 按 str 计算" do
      assert WizardDiagnostics.weight_change(
               "origin",
               player(str: 10, env: %{"weight" => 1_000_000})
             ) ==
               {:ok, 40_000, "轻"}
    end

    test "边界失败文案" do
      assert WizardDiagnostics.weight_change("light", player(env: %{"weight" => 1})) ==
               {:error, "你已经轻的不能再轻了。\n"}

      assert WizardDiagnostics.weight_change("heavy", player(env: %{"weight" => 131_072})) ==
               {:error, "你无法变得更重了。\n"}
    end
  end

  describe "ff / ilist / cost —— 驱动概念等价" do
    test "ff 找到模块函数定义源文件" do
      conn =
        build_conn(wizard())
        |> WizardDiagnosticsCommand.ff(%{
          "rest" => "lib/kantele/character/wizard_diagnostics.ex ulist_text"
        })

      assert output_text(conn) =~ "wizard_diagnostics.ex"
    end

    test "ff 找不到函数时按 LPC 文案回复" do
      conn =
        build_conn(wizard())
        |> WizardDiagnosticsCommand.ff(%{
          "rest" => "lib/kantele/character/wizard_diagnostics.ex no_such_function"
        })

      assert output_text(conn) =~ "并没有定义 no_such_function 这个函数"
    end

    test "ilist 列出 use/behaviour 关系" do
      assert WizardDiagnostics.inheritance_list(WizardDiagnosticsCommand) != []

      conn =
        build_conn(wizard())
        |> WizardDiagnosticsCommand.ilist(%{
          "arg" => "lib/kantele/character/commands/wizard_diagnostics_command.ex"
        })

      assert output_text(conn) =~ "直接或间接继承以下档案"
    end

    test "cost 计时已注册命令并拒绝递归" do
      conn = build_conn(wizard())

      assert output_text(WizardDiagnosticsCommand.cost(conn, %{"cmd" => "ulist"})) =~ "Eval cost："

      assert output_text(WizardDiagnosticsCommand.cost(conn, %{"cmd" => "cost ulist"})) ==
               "cost 不能测量自身。\n"
    end
  end
end
