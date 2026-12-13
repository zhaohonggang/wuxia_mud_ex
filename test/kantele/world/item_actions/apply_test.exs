defmodule Kantele.World.ItemActions.ApplyTest do
  @moduledoc """
  `apply` 物品侧两条路径：膏药全局 `can_be_applied`，烟雾弹/麝香粉私有 add_action。
  """

  use ExUnit.Case, async: false

  alias Kantele.Character.InteractionFixtures, as: F
  alias Kantele.World.ItemActionDispatcher
  alias Kantele.World.ItemActionHandlers
  alias Kantele.World.ItemActions.Apply

  defp item(id, name, meta \\ []) do
    base = F.item(id: id, name: name)
    %{base | meta: Map.merge(base.meta, Map.new(meta))}
  end

  defp instance(item), do: F.instance(id: "inst-#{item.id}", item: item)

  defp conn(opts \\ []) do
    player = F.player(inventory: Keyword.get(opts, :inventory, []))
    built = F.build(player, items: %{}, handlers: %{})

    %{
      built
      | private:
          Map.merge(built.private, %{
            apply_enemies: Keyword.get(opts, :enemies, []),
            apply_rand: Keyword.get(opts, :rand, fn n -> if n > 0, do: n - 1, else: 0 end)
          })
    }
  end

  defp published_text(conn) do
    conn.private.channel_changes
    |> Enum.flat_map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: text}}, _opts, _error} -> [text]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp flee_event(conn) do
    Enum.find(conn.events, &(&1.topic == "room/flee"))
  end

  defp current(%{private: %{update_character: character}} = _conn) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character

  defp temp_of(character), do: Map.get(Map.get(character, :meta) || %{}, :temp) || %{}

  describe "全局 can_be_applied（膏药）" do
    test "渲染 do_apply 文案并销毁实例" do
      yao1 =
        item("beijing:yao1", "膏药",
          can_be_applied: true,
          apply_text: "你撕开药封来，只见一张纸上有个明目，曰：“去清复明膏药”。\n"
        )

      inst = instance(yao1)

      result =
        Apply.run(conn(inventory: [inst]), %{handler: "do_apply", item: yao1, instance: inst})

      assert F.output_text(result) ==
               "你撕开药封来，只见一张纸上有个明目，曰：“去清复明膏药”。\n"

      assert current(result).inventory == []
    end

    test "没有 apply_text 时按 LPC return 0 放行" do
      yao1 = item("beijing:yao1", "膏药")

      assert Apply.run(conn(), %{handler: "do_apply", item: yao1, instance: instance(yao1)}) ==
               :not_handled
    end
  end

  describe "烟雾弹私有 apply" do
    test "arg 不匹配 id 时提示并保留道具" do
      yanwu = item("clone_lib:yanwu", "烟雾弹", aliases: ["yanwu dan", "yanwu", "dan"])
      inst = instance(yanwu)

      result =
        Apply.run(conn(inventory: [inst]), %{
          handler: "do_apply_yanwu",
          trailing: "wrong",
          item: yanwu,
          instance: inst
        })

      assert F.output_text(result) == "你要用什么？\n"
      assert current(result).inventory == [inst]
    end

    test "强者识破：广播拒绝文案并销毁道具，不逃跑" do
      yanwu = item("clone_lib:yanwu", "烟雾弹", aliases: ["yanwu dan", "yanwu", "dan"])
      inst = instance(yanwu)
      enemy = %{id: "boss", name: "强敌", score: 400_000}

      result =
        Apply.run(
          conn(inventory: [inst], enemies: [enemy], rand: fn _n -> 299_999 end),
          %{handler: "do_apply_yanwu", trailing: "yanwu", item: yanwu, instance: inst}
        )

      text = published_text(result)
      assert String.contains?(text, "掏出烟雾弹就往地上扔")
      assert String.contains?(text, "强敌大喝一声道")
      assert String.contains?(text, "一脚将")
      assert is_nil(flee_event(result))
      assert current(result).inventory == []
    end

    test "未被识破：桃红烟雾广播 + no_follow/success_flee + 逃跑事件" do
      yanwu = item("clone_lib:yanwu", "烟雾弹", aliases: ["yanwu dan", "yanwu", "dan"])
      inst = instance(yanwu)

      result =
        Apply.run(
          conn(inventory: [inst], enemies: [], rand: fn _n -> 0 end),
          %{handler: "do_apply_yanwu", trailing: "烟雾弹", item: yanwu, instance: inst}
        )

      assert String.contains?(published_text(result), "地面突然腾出一股桃红色的烟雾")
      assert Map.get(temp_of(current(result)), "no_follow") == true
      assert Map.get(temp_of(current(result)), "success_flee") == "你借着混乱成功的逃走了。\n"

      event = flee_event(result)
      assert event != nil
      assert event.data.success_flee == "你借着混乱成功的逃走了。\n"
      assert event.data.no_follow == true
      assert current(result).inventory == []
    end

    test "忙乱时按 LPC 文案拒绝" do
      yanwu = item("clone_lib:yanwu", "烟雾弹", aliases: ["yanwu dan", "yanwu", "dan"])
      inst = instance(yanwu)
      busy_player = F.player(inventory: [inst], busy: true)
      busy_conn = F.build(busy_player, items: %{}, handlers: %{})

      result =
        Apply.run(busy_conn, %{
          handler: "do_apply_yanwu",
          trailing: "yanwu",
          item: yanwu,
          instance: inst
        })

      assert F.output_text(result) == "你现在正在忙着呢。\n"
      assert current(result).inventory == [inst]
    end
  end

  describe "命令优先级" do
    test "ItemActionDispatcher 在全局命令前拦截物品私有 apply" do
      yanwu =
        item("clone_lib:yanwu", "烟雾弹",
          aliases: ["yanwu dan", "yanwu", "dan"],
          actions: [%{verb: "apply", handler: "do_apply_yanwu"}]
        )

      inst = instance(yanwu)
      built = conn(inventory: [inst], enemies: [], rand: fn _n -> 0 end)

      assert {:handled, result} =
               ItemActionDispatcher.dispatch(
                 built,
                 "apply yanwu",
                 &ItemActionHandlers.lookup/1,
                 fn _conn -> [inst] end
               )

      assert String.contains?(published_text(result), "桃红色的烟雾")
    end
  end

  describe "麝香粉私有 apply" do
    test "成功路径使用麝香粉专属文案与 200000 阈值" do
      shexiang = item("clone_lib:shexiang_fen", "麝香粉", aliases: ["shexiang fen"])
      inst = instance(shexiang)

      result =
        Apply.run(
          conn(inventory: [inst], enemies: [], rand: fn _n -> 0 end),
          %{
            handler: "do_apply_shexiang",
            trailing: "shexiang fen",
            item: shexiang,
            instance: inst
          }
        )

      assert String.contains?(published_text(result), "忽然一阵异香传来")
      event = flee_event(result)
      assert event.data.success_flee == "你借着众人迷乱成功的逃走了。\n"
    end
  end
end
