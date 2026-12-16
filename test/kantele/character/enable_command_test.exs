defmodule Kantele.Character.EnableCommandTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.EnableCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  defp player(opts \\ []) do
    vitals = %Vitals{
      jing: Keyword.get(opts, :jing, 2000),
      jingli: Keyword.get(opts, :jingli, 2000),
      neili: Keyword.get(opts, :neili, 9000),
      max_neili: Keyword.get(opts, :max_neili, 10000),
      max_jingli: Keyword.get(opts, :max_jingli, 2000),
      qi: Keyword.get(opts, :qi, 5000),
      max_qi: Keyword.get(opts, :max_qi, 5000)
    }

    stats = %Stats{
      str: Keyword.get(opts, :str, 20),
      dex: Keyword.get(opts, :dex, 20),
      con: Keyword.get(opts, :con, 20),
      int: Keyword.get(opts, :int, 20),
      skills: Keyword.get(opts, :skills, %{}),
      mapped: Keyword.get(opts, :mapped, %{}),
      combat_exp: Keyword.get(opts, :combat_exp, 0),
      score: Keyword.get(opts, :score, 0),
      weiwang: Keyword.get(opts, :weiwang, 0)
    }

    combat =
      case Keyword.get(opts, :combat_temp) do
        nil -> Kantele.Character.Combat.new()
        temp -> %{Kantele.Character.Combat.new() | temp: temp}
      end

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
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

  defp updated_character(conn), do: conn.private.update_character || conn.character

  describe "路由" do
    test "enable 两段式解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("enable sword liuxin-jian")
      assert parsed.module == EnableCommand
    end

    test "jifa 别名两段式解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("jifa force liuxi-neigong")
      assert parsed.module == EnableCommand
    end

    test "裸 enable 落 run_bare" do
      {:ok, parsed} = Kantele.Character.Commands.parse("enable")
      assert parsed.module == EnableCommand
    end

    test "enable ? 解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("enable ?")
      assert parsed.module == EnableCommand
    end
  end

  describe "LPC 守卫序（enable.c main/2）" do
    test "一段式参数 → 指令格式" do
      conn = EnableCommand.run(build_conn(player()), %{"rest" => "sword"})
      assert output_text(conn) =~ "指令格式：enable|jifa [<技能种类> <技能名称>|none]"
    end

    test "未知技能种类 → 没有这个技能种类" do
      p = player(skills: %{"liuxin-jian" => 50})
      conn = EnableCommand.run(build_conn(p), %{"rest" => "bogus liuxin-jian"})
      assert output_text(conn) =~ "没有这个技能种类，用 enable ? 可以查看有哪些种类。"
    end

    test "map_to==ski 基础技能拦截（先于已映射检查）" do
      p = player(skills: %{"sword" => 50}, mapped: %{"sword" => "sword"})
      conn = EnableCommand.run(build_conn(p), %{"rest" => "sword sword"})
      assert output_text(conn) =~ "是所有剑法的基础，不需要 enable。"
    end

    test "已映射同技能拦截" do
      p =
        player(
          skills: %{"sword" => 50, "liuxin-jian" => 50},
          mapped: %{"sword" => "liuxin-jian"}
        )

      conn = EnableCommand.run(build_conn(p), %{"rest" => "sword liuxin-jian"})
      assert output_text(conn) =~ "你现在正激发这种技能呢。"
    end

    test "未学特技 → 你不会这种技能（旧实现可误映射未学技能）" do
      p = player(skills: %{"sword" => 50})
      conn = EnableCommand.run(build_conn(p), %{"rest" => "sword liuxin-jian"})
      assert output_text(conn) =~ "你不会这种技能。"
    end

    test "未学基本功 → 你还不会半点剑法呢" do
      p = player(skills: %{"liuxin-jian" => 50})
      conn = EnableCommand.run(build_conn(p), %{"rest" => "sword liuxin-jian"})
      assert output_text(conn) =~ "你还不会半点剑法呢。"
    end

    test "valid_enable 不符 → 这个技能不能当成这种用途" do
      # liuxi-neigong 只能 enable force；放到 sword 应拒
      p = player(skills: %{"sword" => 50, "liuxi-neigong" => 50})
      conn = EnableCommand.run(build_conn(p), %{"rest" => "sword liuxi-neigong"})
      assert output_text(conn) =~ "这个技能不能当成这种用途。"
    end

    test "不存在的技能 id（已学但模块缺）→ 这个技能不能当成这种用途" do
      p = player(skills: %{"sword" => 50, "bogus-skill" => 50})
      conn = EnableCommand.run(build_conn(p), %{"rest" => "sword bogus-skill"})
      assert output_text(conn) =~ "这个技能不能当成这种用途。"
    end
  end

  describe "成功映射与清零（标题缺口修复）" do
    test "force 切换：内力清零 + 双行文案 + mapped 落盘面" do
      p =
        player(
          skills: %{"force" => 100, "liuxi-neigong" => 80},
          neili: 9000
        )

      conn = EnableCommand.run(build_conn(p), %{"rest" => "force liuxi-neigong"})
      text = output_text(conn)

      assert text =~ "你从现在起用"
      assert text =~ "作为"
      assert text =~ "的特殊技能。"
      assert text =~ "你改用另一种内功，内力必须重新锻练。"

      updated = updated_character(conn)
      assert updated.meta.stats.mapped["force"] == "liuxi-neigong"
      assert updated.meta.vitals.neili == 0
      # neili 之外不变（qi 夹 max_qi 不增）
      assert updated.meta.vitals.qi == 5000
    end

    test "magic 用法：当前技能面无可 enable 技能（基类默认全拒），jingli 不动" do
      # EX 全部技能 valid_enable("magic") 为基类默认 false（LPC 侧亦然：
      # 无技能覆写 valid_enable 含 magic），故 magic 清零分支当前不可达；
      # 分支逻辑与 force 同构保留，待技能面扩展时自然生效。
      p =
        player(
          skills: %{"magic" => 100, "liuxi-neigong" => 80},
          jingli: 2000
        )

      conn = EnableCommand.run(build_conn(p), %{"rest" => "magic liuxi-neigong"})
      assert output_text(conn) =~ "这个技能不能当成这种用途。"
      assert updated_character(conn).meta.vitals.jingli == 2000
    end

    test "非 force/magic 切换不清零" do
      p =
        player(
          skills: %{"sword" => 100, "liuxin-jian" => 80},
          neili: 9000,
          jingli: 2000
        )

      conn = EnableCommand.run(build_conn(p), %{"rest" => "sword liuxin-jian"})
      assert output_text(conn) =~ "你从现在起用"

      updated = updated_character(conn)
      assert updated.meta.vitals.neili == 9000
      assert updated.meta.vitals.jingli == 2000
      assert updated.meta.stats.mapped["sword"] == "liuxin-jian"
    end

    test "none 取消映射" do
      p =
        player(
          skills: %{"force" => 100, "liuxi-neigong" => 80},
          mapped: %{"force" => "liuxi-neigong"}
        )

      conn = EnableCommand.run(build_conn(p), %{"rest" => "force none"})
      text = output_text(conn)

      assert text =~ "你从现在起取消"
      assert text =~ "的特殊技能。"
      assert updated_character(conn).meta.stats.mapped["force"] == nil
    end
  end

  describe "裸 enable 列表（LPC enable.c:44-68）" do
    test "无任何映射 → 你现在没有使用任何特殊技能" do
      conn = EnableCommand.run_bare(build_conn(player()), %{})
      assert output_text(conn) =~ "你现在没有使用任何特殊技能。\n"
    end

    test "有映射则逐行（过滤 query_skill==0 的种类）" do
      p =
        player(
          skills: %{"force" => 100, "liuxi-neigong" => 80, "sword" => 0, "liuxin-jian" => 50},
          mapped: %{"force" => "liuxi-neigong", "sword" => "liuxin-jian"}
        )

      conn = EnableCommand.run_bare(build_conn(p), %{})
      text = output_text(conn)

      assert text =~ "以下是你目前使用中的特殊技能。\n"
      assert text =~ "内功 (force)"
      assert text =~ "柳溪内功"
      # sword 基本等级 0 → 过滤（LPC query_skill(ski)==0 continue）
      refute text =~ "剑法 (sword)"
      # 有效等级 = div(100,2)+80+0 = 130
      assert text =~ "130"
    end

    test "apply 修正着色：正修正青、负修正红" do
      p =
        player(
          skills: %{"force" => 100, "liuxi-neigong" => 80},
          mapped: %{"force" => "liuxi-neigong"},
          combat_temp: %{force: 5}
        )

      conn = EnableCommand.run_bare(build_conn(p), %{})
      text = output_text(conn)
      assert text =~ "\e[1;36m"
      # 有效等级 50+80+5=135 计入 apply
      assert text =~ "135"

      p2 =
        player(
          skills: %{"force" => 100, "liuxi-neigong" => 80},
          mapped: %{"force" => "liuxi-neigong"},
          combat_temp: %{force: -3}
        )

      conn2 = EnableCommand.run_bare(build_conn(p2), %{})
      assert output_text(conn2) =~ "\e[1;31m"
    end
  end

  describe "enable ? 种类表（LPC enable.c:71-79）" do
    test "24 类按 id 排序输出" do
      conn = EnableCommand.run(build_conn(player()), %{"rest" => "?"})
      text = output_text(conn)

      assert text =~ "以下是可以使用特殊技能的种类：\n"
      assert text =~ "内功 (force)"
      assert text =~ "剑法 (sword)"
      assert text =~ "拳脚 (unarmed)"
      assert text =~ "吹萧 (chuixiao-jifa)"

      lines = text |> String.split("\n") |> Enum.reject(&(&1 == ""))
      # 首行标题 + 24 类
      assert length(lines) == 25

      ids =
        Enum.map(Enum.drop(lines, 1), fn line ->
          line |> String.split("(") |> List.last() |> String.trim_trailing(")")
        end)

      assert ids == Enum.sort(ids)
    end
  end
end
