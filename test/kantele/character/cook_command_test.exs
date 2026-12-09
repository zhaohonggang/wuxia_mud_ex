defmodule Kantele.Character.CookCommandTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.CookCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Skills.ChuancaiJiyi

  defp player(opts \\ []) do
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
      skills: Keyword.get(opts, :skills, %{}),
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
      inventory: Keyword.get(opts, :inventory, []),
      attributes: Keyword.get(opts, :attributes, %{}),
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

  defp cailiao_instance(amount \\ 2) do
    %{id: "cailiao-1", item_id: "cai_liao", amount: amount}
  end

  defp visual_width(line) do
    line
    |> String.graphemes()
    |> Enum.reduce(0, fn g, acc ->
      cp = g |> String.to_charlist() |> List.first()
      acc + if(cp > 127, do: 2, else: 1)
    end)
  end

  describe "cook 命令" do
    test "未激发菜艺提示" do
      p = player()
      conn = CookCommand.run(build_conn(p), %{})
      text = output_text(conn)

      assert text =~ "请先激发你要使用的菜艺"
    end

    test "指定菜肴未激发菜艺提示" do
      p = player()
      conn = CookCommand.run(build_conn(p), %{"dish_name" => "回锅肉"})
      text = output_text(conn)

      assert text =~ "请先激发你要使用的菜艺"
    end

    test "cook 路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("cook 回锅肉")
      assert parsed.module == CookCommand
      assert parsed.params["dish_name"] == "回锅肉"
    end

    test "激活动 chuancai-jiyi 时按 LPC query_menu 展示菜谱" do
      p = player(attributes: %{"cooking" => "chuancai-jiyi"})
      text = CookCommand.run(build_conn(p), %{}) |> output_text()

      compact = String.replace(text, "\n", "")

      assert compact =~ "川菜技艺"
      assert compact =~ "香酥花生"
      assert compact =~ "麻婆豆腐"
      assert compact =~ "粉蒸肉"
      assert String.trim_trailing(text) =~ "\n"
      assert Enum.all?(String.split(String.trim_trailing(text), "\n"), &(visual_width(&1) <= 64))
    end

    test "未定义 query_menu 的技艺给出不会做菜提示" do
      p = player(attributes: %{"cooking" => "cooking"})
      text = CookCommand.run(build_conn(p), %{}) |> output_text()

      assert text =~ "你不会利用cooking做任何菜肴"
    end

    test "无食材时先拒绝食材，再做菜单判定（LPC cook.c 门序）" do
      p =
        player(
          attributes: %{"cooking" => "chuancai-jiyi"},
          skills: %{"chuancai-jiyi" => 100},
          inventory: []
        )

      text =
        CookCommand.run(build_conn(p), %{"dish_name" => "不存在"})
        |> output_text()

      assert text =~ "手头没有菜料"
      refute text =~ "还不知道怎么做"
    end

    test "LPC 别名可点菜，生成正式菜名并按 add_amount(-1) 扣食材" do
      p =
        player(
          attributes: %{"cooking" => "chuancai-jiyi"},
          skills: %{"chuancai-jiyi" => 100},
          inventory: [cailiao_instance(2)]
        )

      conn = CookCommand.run(build_conn(p), %{"dish_name" => "mapo doufu"})
      text = output_text(conn)

      assert text =~ "精心调制出一份麻婆豆腐来"
      character = updated_character(conn)

      dish = Enum.find(character.inventory, &(&1.name == "麻婆豆腐"))
      assert dish
      assert dish.attrs["aliases"] == ["mapo doufu", "dish"]

      cailiao = Enum.find(character.inventory, &(&1.id == "cailiao-1"))
      assert cailiao.amount == 1
    end

    test "菜艺不足 50 级时按 LPC 文案拒绝" do
      p =
        player(
          attributes: %{"cooking" => "chuancai-jiyi"},
          skills: %{"chuancai-jiyi" => 49},
          inventory: [cailiao_instance()]
        )

      text =
        CookCommand.run(build_conn(p), %{"dish_name" => "麻婆豆腐"})
        |> output_text()

      assert text =~ "还是不要浪费菜料了"
    end

    test "未知菜肴按 LPC 文案拒绝" do
      p =
        player(
          attributes: %{"cooking" => "chuancai-jiyi"},
          skills: %{"chuancai-jiyi" => 100},
          inventory: [cailiao_instance()]
        )

      text =
        CookCommand.run(build_conn(p), %{"dish_name" => "不存在"})
        |> output_text()

      assert text =~ "还不知道怎么做『\e[1;32m不存在\e[0m』这味菜"
    end
  end

  test "ChuancaiJiyi.query_menu/1 returns the full LPC menu" do
    menu = ChuancaiJiyi.query_menu(%{})
    assert map_size(menu) == 12
    assert menu["宫宝鸡丁"] == ["gongbao jiding"]
    assert menu["干煸尤鱼"] == ["ganbian youyu"]
  end
end
