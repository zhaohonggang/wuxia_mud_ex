defmodule Kantele.Character.PiqueCommandTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.PiqueCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Character.Combat

  defp player(opts \\ []) do
    vitals = %Vitals{
      jing: Keyword.get(opts, :jing, 2000),
      jingli: Keyword.get(opts, :jingli, 2000),
      neili: Keyword.get(opts, :neili, 9000),
      max_neili: Keyword.get(opts, :max_neili, 10000)
    }

    stats = %Stats{
      str: Keyword.get(opts, :str, 20),
      dex: Keyword.get(opts, :dex, 20),
      con: Keyword.get(opts, :con, 20),
      int: Keyword.get(opts, :int, 20)
    }

    %Kalevala.Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      attributes: Keyword.get(opts, :attributes, %{}),
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        character: Keyword.get(opts, :personality, "光明磊落"),
        damage: Keyword.get(opts, :damage, %{}),
        env: Keyword.get(opts, :env, %{}),
        combat: Keyword.get(opts, :combat, Combat.new())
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

  describe "路由解析" do
    test "pique 路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("pique")
      assert parsed.module == PiqueCommand
    end

    test "jianu 路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("jianu")
      assert parsed.module == PiqueCommand
    end
  end

  describe "pique 命令（pique.c 逐行对齐）" do
    test "设置 none 放弃愤怒" do
      p = player(env: %{jianu: 50})
      conn = PiqueCommand.run(build_conn(p), %{"arg" => "none"})
      assert output_text(conn) =~ "放弃"
      refute Map.has_key?(conn.private.update_character.meta.env, :jianu)
    end

    test "正常设置愤怒值（光明磊落上限 50）" do
      conn = PiqueCommand.run(build_conn(player()), %{"arg" => "50"})
      assert output_text(conn) =~ "你决定用五十点愤怒值伤敌。"
      assert conn.private.update_character.meta.env[:jianu] == 50
    end

    test "超过上限被拒（51 > 50）" do
      conn = PiqueCommand.run(build_conn(player()), %{"arg" => "51"})
      assert output_text(conn) =~ "你最多只能用五十点愤怒值伤敌。"
    end

    test "max 取上限（50）" do
      conn = PiqueCommand.run(build_conn(player()), %{"arg" => "max"})
      assert conn.private.update_character.meta.env[:jianu] == 50
    end

    test "half 取上限一半（25）" do
      conn = PiqueCommand.run(build_conn(player()), %{"arg" => "half"})
      assert conn.private.update_character.meta.env[:jianu] == 25
    end

    test "有 special_skill/wrath 时上限为 5000/70 = 71" do
      p = player(attributes: %{"special_skills" => %{"wrath" => true}})
      conn = PiqueCommand.run(build_conn(p), %{"arg" => "71"})
      assert conn.private.update_character.meta.env[:jianu] == 71
    end

    test "心狠手辣上限 40" do
      conn = PiqueCommand.run(build_conn(player(personality: "心狠手辣")), %{"arg" => "40"})
      assert conn.private.update_character.meta.env[:jianu] == 40
    end

    test "国士无双上限 60" do
      conn = PiqueCommand.run(build_conn(player(personality: "国士无双")), %{"arg" => "60"})
      assert conn.private.update_character.meta.env[:jianu] == 60
    end

    test "非三种人格：性格不合，拒绝（pique.c:13-14）" do
      conn = PiqueCommand.run(build_conn(player(personality: nil)), %{"arg" => "1"})
      assert output_text(conn) =~ "你的性格不合，无法使用愤怒攻击。"
    end

    test "负数：提示只能用 none 或数字（pique.c:35-38）" do
      conn = PiqueCommand.run(build_conn(player()), %{"arg" => "-3"})
      assert output_text(conn) =~ "你只能用 none 表示不用愤怒"
    end

    test "无参数：打印格式与当前上限" do
      conn = PiqueCommand.run(build_conn(player()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "指令格式：pique|jianu"
      assert text =~ "你现在最多能用五十点愤怒值伤敌。"
    end
  end
end
