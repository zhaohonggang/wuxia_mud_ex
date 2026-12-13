defmodule Kantele.Character.FindwpCommandTest do
  @moduledoc """
  `findwp` 命令逐条对齐 LPC cmds/usr/findwp.c。
  """

  use ExUnit.Case, async: false

  alias Kantele.Character.Commands
  alias Kantele.Character.FindwpCommand
  alias Kantele.Character.InteractionFixtures, as: F

  defp item(id, name), do: F.item(id: id, name: name)

  defp conn(opts) do
    attributes =
      Keyword.get(opts, :attributes, %{
        "can_summon" => %{"shenjian" => "clone_lib:shenjian"},
        "wiz_level" => 0
      })

    player =
      F.player(
        attributes: attributes,
        inventory: Keyword.get(opts, :inventory, [])
      )

    built = F.build(player)

    private = built.private

    private =
      if Keyword.has_key?(opts, :items) do
        Map.put(private, :findwp_items, Keyword.get(opts, :items))
      else
        private
      end

    private =
      if Keyword.has_key?(opts, :owners) do
        Map.put(private, :findwp_owners, Keyword.get(opts, :owners))
      else
        private
      end

    %{built | private: private}
  end

  defp run(arg, opts \\ []) do
    FindwpCommand.run(conn(opts), %{"item" => arg})
  end

  describe "无参列表" do
    test "没有 can_summon 登记" do
      conn = run("", attributes: %{"wiz_level" => 0})
      assert F.output_text(conn) == "你要寻找什么物品？\n"
    end

    test "列出已加载物品并跳过加载不到的登记" do
      shenjian = item("clone_lib:shenjian", "神剑")

      conn =
        run("",
          attributes: %{
            "can_summon" => %{
              "shenjian" => "clone_lib:shenjian",
              "missing" => "clone_lib:missing"
            },
            "wiz_level" => 0
          },
          items: %{"clone_lib:shenjian" => shenjian}
        )

      text = F.output_text(conn)
      assert String.starts_with?(text, "你现在可以寻找的物品有：\n")
      assert String.contains?(text, "物品ID：")
      assert String.contains?(text, "shenjian")
      assert String.contains?(text, "神剑")
      refute String.contains?(text, "missing")
    end
  end

  describe "带参定位" do
    test "未登记的 ID" do
      assert F.output_text(run("unknown")) == "你不知道如何寻找这个物品。\n"
    end

    test "鬼魂状态" do
      attrs = %{
        "can_summon" => %{"shenjian" => "clone_lib:shenjian"},
        "ghost" => true
      }

      assert F.output_text(run("shenjian", attributes: attrs)) == "等你还了阳再召唤吧。\n"
    end

    test "物品在自己身上" do
      attrs = %{"can_summon" => %{"shenjian" => "clone_lib:shenjian"}}
      shenjian = item("clone_lib:shenjian", "神剑")
      inst = F.instance(id: "inst-1", item: shenjian)

      conn =
        run("shenjian",
          attributes: attrs,
          inventory: [inst],
          items: %{"clone_lib:shenjian" => shenjian}
        )

      assert F.output_text(conn) == "眼瞎啊，不就在你自己身上吗！\n"
    end

    test "owner 快照指向自己" do
      attrs = %{"can_summon" => %{"shenjian" => "clone_lib:shenjian"}}
      shenjian = item("clone_lib:shenjian", "神剑")

      conn =
        run("shenjian",
          attributes: attrs,
          items: %{"clone_lib:shenjian" => shenjian},
          owners: %{"clone_lib:shenjian" => %{id: "player-1", name: "张三"}}
        )

      assert F.output_text(conn) == "眼瞎啊，不就在你自己身上吗！\n"
    end

    test "environment 为空" do
      attrs = %{"can_summon" => %{"shenjian" => "clone_lib:shenjian"}}
      shenjian = item("clone_lib:shenjian", "神剑")

      conn =
        run("shenjian",
          attributes: attrs,
          items: %{"clone_lib:shenjian" => shenjian},
          owners: %{"clone_lib:shenjian" => nil}
        )

      assert F.output_text(conn) == "这个人好像消失了！\n"
    end

    test "在别人那里" do
      attrs = %{"can_summon" => %{"shenjian" => "clone_lib:shenjian"}}
      shenjian = item("clone_lib:shenjian", "神剑")

      conn =
        run("shenjian",
          attributes: attrs,
          items: %{"clone_lib:shenjian" => shenjian},
          owners: %{"clone_lib:shenjian" => %{id: "npc-1", name: "张三丰"}}
        )

      assert F.output_text(conn) == "你的神剑在张三丰那里，你去找他吧。\n"
    end
  end

  describe "命令路由" do
    test "findwp <id>" do
      {:ok, parsed} = Commands.parse("findwp shenjian")
      assert parsed.module == FindwpCommand
      assert Map.get(parsed.params, "item") == "shenjian"
    end

    test "bare findwp" do
      {:ok, parsed} = Commands.parse("findwp")
      assert parsed.module == FindwpCommand
      assert Map.get(parsed.params, "item", "") == ""
    end
  end
end
