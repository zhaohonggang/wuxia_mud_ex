defmodule Kantele.Character.PrepareCommandTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.PrepareCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  defp player() do
    %Kalevala.Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      meta: %PlayerMeta{
        vitals: Vitals.new(),
        stats: Stats.new(),
        combat: Kantele.Character.Combat.new()
      }
    }
  end

  defp prepared_player() do
    learned = Stats.learn_perform(Stats.new(), "liuxin-jian/liu")
    {:ok, stats} = Stats.prepare_perform(learned, "sword", "liuxin-jian/liu")
    %{player() | meta: %{player().meta | stats: stats}}
  end

  defp learned_player() do
    %{
      player()
      | meta: %{
          player().meta
          | stats: Stats.learn_perform(player().meta.stats, "liuxin-jian/liu")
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

  defp player_with(stats) do
    %{player() | meta: %{player().meta | stats: stats}}
  end

  defp put_skill(stats, id, level), do: %{stats | skills: Map.put(stats.skills || %{}, id, level)}

  defp put_mapped(stats, usage, skill_id),
    do: %{stats | mapped: Map.put(stats.mapped || %{}, usage, skill_id)}

  describe "prepare 命令" do
    test "prepare 路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("prepare finger strike")
      assert parsed.module == PrepareCommand
    end

    test "中文别名 备招 finger strike 路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("备招 finger strike")
      assert parsed.module == PrepareCommand
    end

    test "英文别名 bei 路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("bei finger strike")
      assert parsed.module == PrepareCommand
    end

    test "无映射时裸列表走 smap 硬门" do
      conn = PrepareCommand.run(build_conn(player()), %{"action" => ""})
      text = output_text(conn)
      assert text =~ "你现在没有使用任何有效特殊技能。"
    end

    test "有映射无组合时裸列表空态" do
      stats =
        Stats.new()
        |> put_skill("finger", 100)
        |> put_mapped("finger", "taiji-quan")

      conn = PrepareCommand.run(build_conn(player_with(stats)), %{"action" => ""})
      text = output_text(conn)
      assert text =~ "你现在没有组合任何特殊拳术技能。"
    end

    test "裸列表列出已组合并过滤未练种类" do
      stats =
        Stats.new()
        |> put_skill("finger", 100)
        |> put_skill("taiji-quan", 100)
        |> put_mapped("finger", "taiji-quan")
        |> Map.put(:prepared, %{"finger" => "taiji-quan", "strike" => "wudang-zhang"})

      conn = PrepareCommand.run(build_conn(player_with(stats)), %{"action" => ""})
      text = output_text(conn)
      assert text =~ "以下是你目前组合中的特殊拳术技能。"
      assert text =~ "taiji-quan"
      refute text =~ "wudang-zhang"
    end

    test "none 空组合拒" do
      stats =
        Stats.new()
        |> put_skill("finger", 100)
        |> put_mapped("finger", "taiji-quan")

      conn = PrepareCommand.run(build_conn(player_with(stats)), %{"action" => "none"})
      text = output_text(conn)
      assert text =~ "你现在没有组合任何特殊拳术技能。"
    end

    test "none 取消全部准备" do
      stats =
        Stats.new()
        |> put_skill("finger", 100)
        |> put_mapped("finger", "taiji-quan")
        |> Map.put(:prepared, %{"finger" => "taiji-quan"})

      conn = PrepareCommand.run(build_conn(player_with(stats)), %{"action" => "none"})
      text = output_text(conn)
      assert text =~ "取消全部技能准备。"
      assert conn.private.update_character.meta.stats.prepared == %{}
    end

    test "? 显示可用种类（按 usage id 排序）" do
      conn = PrepareCommand.run(build_conn(player()), %{"action" => "?"})
      text = output_text(conn)
      assert text =~ "以下是可以使用特殊拳术技能的种类："
      assert text =~ "指法"
      assert text =~ "手法"
      assert text =~ "拳法"
      assert text =~ "爪法"
      assert text =~ "掌法"
      assert text =~ "拳脚"
      # usage id 字典序：claw < cuff < finger < hand < strike < unarmed
      # :binary.match 返回 {start_pos, length}，取 start_pos
      {claw_pos, _} = :binary.match(text, "claw")
      {cuff_pos, _} = :binary.match(text, "cuff")
      {finger_pos, _} = :binary.match(text, "finger")
      {hand_pos, _} = :binary.match(text, "hand")
      {strike_pos, _} = :binary.match(text, "strike")
      {unarmed_pos, _} = :binary.match(text, "unarmed")
      assert claw_pos < cuff_pos
      assert cuff_pos < finger_pos
      assert finger_pos < hand_pos
      assert hand_pos < strike_pos
      assert strike_pos < unarmed_pos
    end

    test "三词走格式错误原文" do
      stats =
        Stats.new()
        |> put_skill("finger", 100)
        |> put_mapped("finger", "taiji-quan")

      conn =
        PrepareCommand.run(build_conn(player_with(stats)), %{"action" => "finger strike foo"})

      text = output_text(conn)
      assert text =~ "指令格式：prepare|bei [<技能名称一>|<技能名称二>]"
    end

    test "组合满两种时双段走前置硬门" do
      stats =
        Stats.new()
        |> put_skill("taiji-quan", 100)
        |> put_skill("wudang-zhang", 100)
        |> put_mapped("unarmed", "taiji-quan")
        |> put_mapped("strike", "wudang-zhang")
        |> Map.put(:prepared, %{"unarmed" => "taiji-quan", "strike" => "wudang-zhang"})

      conn =
        PrepareCommand.run(build_conn(player_with(stats)), %{
          "action" => "taiji-quan wudang-zhang"
        })

      text = output_text(conn)
      assert text =~ "你现在已经组合了两种特殊技能。"
    end

    test "已组合一种时双段拒绝" do
      stats =
        Stats.new()
        |> put_skill("taiji-quan", 100)
        |> put_skill("wudang-zhang", 100)
        |> put_mapped("unarmed", "taiji-quan")
        |> put_mapped("strike", "wudang-zhang")
        |> Map.put(:prepared, %{"unarmed" => "taiji-quan"})

      conn =
        PrepareCommand.run(build_conn(player_with(stats)), %{
          "action" => "taiji-quan wudang-zhang"
        })

      text = output_text(conn)
      assert text =~ "你已准备有一种技能了。"
    end

    test "无效类型报错" do
      # 注意：单段词若非六类种类名且未被激发，走「你不会这种技能。」（LPC 单段 arity）；
      # mapped 为空时先触发 smap 硬门。改用空 stats 的裸 foo：先过硬门文再断言。
      conn = PrepareCommand.run(build_conn(player()), %{"action" => "foo"})
      text = output_text(conn)
      assert text =~ "你现在没有使用任何有效特殊技能。"
    end

    test "同类型（种类名自解包）走 valid_combine 同技能判定" do
      # LPC 无「同一种类」专门拒：finger finger 在 mapped 解包后同名技能需过
      # valid_combine(x,x)——通常无自洽声明，故走「不能组合」原文；空 stats 先走硬门，
      # 用已映射 finger=taiji-quan 的字符验证原文判定
      stats =
        Stats.new()
        |> put_skill("taiji-quan", 100)
        |> put_skill("finger", 100)
        |> put_mapped("finger", "taiji-quan")

      conn = PrepareCommand.run(build_conn(player_with(stats)), %{"action" => "finger finger"})
      text = output_text(conn)
      assert text =~ "这两种拳术技能不能组合。"
    end

    test "单一类型走单段组合路径（已激发 finger）" do
      stats =
        Stats.new()
        |> put_skill("taiji-quan", 100)
        |> put_skill("finger", 100)
        |> put_mapped("finger", "taiji-quan")

      conn = PrepareCommand.run(build_conn(player_with(stats)), %{"action" => "finger"})
      text = output_text(conn)
      assert text =~ "完成技能准备。"
      assert conn.private.update_character.meta.stats.prepared["finger"] == "taiji-quan"
    end

    test "两有效类型未练报错" do
      stats =
        Stats.new()
        |> put_mapped("finger", "taiji-quan")
        |> put_mapped("strike", "huashan-jian")

      conn = PrepareCommand.run(build_conn(player_with(stats)), %{"action" => "finger strike"})
      text = output_text(conn)
      assert text =~ "你至少不会这两种技能其中之一。"
    end

    test "两有效类型已练但不可组合报错" do
      stats =
        Stats.new()
        |> put_skill("taiji-quan", 100)
        |> put_skill("huashan-jian", 100)
        |> put_mapped("finger", "taiji-quan")
        |> put_mapped("strike", "huashan-jian")

      conn = PrepareCommand.run(build_conn(player_with(stats)), %{"action" => "finger strike"})
      text = output_text(conn)
      assert text =~ "这两种拳术技能不能组合。"
    end

    test "两技能名直写（已激发）组合成功" do
      stats =
        Stats.new()
        |> put_skill("taiji-quan", 100)
        |> put_skill("wudang-zhang", 100)
        |> put_mapped("unarmed", "taiji-quan")
        |> put_mapped("strike", "wudang-zhang")

      conn =
        PrepareCommand.run(
          build_conn(player_with(stats)),
          %{"action" => "taiji-quan wudang-zhang"}
        )

      text = output_text(conn)
      assert text =~ "完成技能准备。"
      assert conn.private.update_character.meta.stats.prepared["unarmed"] == "taiji-quan"
      assert conn.private.update_character.meta.stats.prepared["strike"] == "wudang-zhang"
    end

    test "两种类名（已激发）组合成功" do
      stats =
        Stats.new()
        |> put_skill("taiji-quan", 100)
        |> put_skill("wudang-zhang", 100)
        |> put_mapped("unarmed", "taiji-quan")
        |> put_mapped("strike", "wudang-zhang")

      conn =
        PrepareCommand.run(
          build_conn(player_with(stats)),
          %{"action" => "unarmed strike"}
        )

      text = output_text(conn)
      assert text =~ "完成技能准备。"
      assert conn.private.update_character.meta.stats.prepared["unarmed"] == "taiji-quan"
      assert conn.private.update_character.meta.stats.prepared["strike"] == "wudang-zhang"
    end

    test "D4: 预备已学的绝招成功" do
      conn = PrepareCommand.run(build_conn(learned_player()), %{"action" => "liuxin-jian liu"})
      text = output_text(conn)
      assert text =~ "预备成功"
      assert conn.private.update_character.meta.stats.prepared["sword"] == "liuxin-jian/liu"
    end

    test "D4: 预备未学的绝招报错" do
      conn = PrepareCommand.run(build_conn(player()), %{"action" => "liuxin-jian liu"})
      text = output_text(conn)
      assert text =~ "你尚未学会 liuxin-jian/liu"
    end

    test "双段未知技能走组合轨（LPC 两段恒组合轨）" do
      stats =
        Stats.new()
        |> put_skill("finger", 100)
        |> put_mapped("finger", "taiji-quan")

      conn = PrepareCommand.run(build_conn(player_with(stats)), %{"action" => "bogus-x lian"})
      text = output_text(conn)
      assert text =~ "你至少不会这两种技能其中之一。"
    end

    test "D4: 查看技能预备状态" do
      conn = PrepareCommand.run(build_conn(prepared_player()), %{"action" => "liuxin-jian"})
      text = output_text(conn)
      assert text =~ "sword: liuxin-jian/liu"
    end

    test "D4: 未预备时查看技能状态" do
      conn = PrepareCommand.run(build_conn(learned_player()), %{"action" => "liuxin-jian"})
      text = output_text(conn)
      assert text =~ "没有预备任何绝招"
    end

    test "D4: 取消指定技能预备" do
      conn = PrepareCommand.run(build_conn(prepared_player()), %{"action" => "liuxin-jian none"})
      text = output_text(conn)
      assert text =~ "已取消 liuxin-jian 的预备"
      assert conn.private.update_character.meta.stats.prepared == %{}
    end
  end
end
