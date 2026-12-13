defmodule Kantele.Character.ApplyCommandTest do
  @moduledoc """
  `apply` 全局命令门控测试（LPC cmds/std/apply.c）。
  """

  use ExUnit.Case, async: false

  alias Kantele.Character.ApplyCommand
  alias Kantele.Character.Commands
  alias Kantele.Character.InteractionFixtures, as: F

  defmodule TestApply do
    def run(conn, _params), do: %{conn | private: Map.put(conn.private, :applied, true)}
  end

  defp item(name \\ "长剑", opts \\ []) do
    base = F.item(Keyword.merge([name: name], Keyword.get(opts, :fixture, [])))

    %{base | meta: Map.merge(base.meta, Keyword.get(opts, :meta, %{}))}
  end

  defp instance(item, meta \\ %{}), do: %{F.instance(item: item) | meta: meta}

  defp run(arg, player_opts \\ [], conn_opts \\ []) do
    p = F.player(player_opts)
    conn = F.build(p, conn_opts)
    ApplyCommand.run(conn, %{"rest" => arg})
  end

  describe "参数与取物门控" do
    test "无参数" do
      assert F.output_text(run("")) == "你要使用什么东西？\n"
    end

    test "背包和房间都没有" do
      assert F.output_text(run("膏药")) == "你身上没有这样东西，附近也没有。\n"
    end

    test "人物对象落到 LPC 的兜底问句" do
      guard = %{F.npc(id: "guard-1", name: "守卫") | pid: :guard_pid}

      conn = run("守卫", [], characters: [guard])
      assert F.output_text(conn) == "怎么用守卫？\n"
    end

    test "数量为 0" do
      yao1 = item("膏药", meta: %{can_be_applied: true})
      inst = instance(yao1, %{amount: 0})

      conn =
        run("膏药", [inventory: [inst]],
          items: %{yao1.id => yao1},
          handlers: %{"do_apply" => {TestApply, :run}}
        )

      assert F.output_text(conn) == "膏药已经用完了。\n"
      refute Map.get(conn.private, :applied)
    end
  end

  describe "忙乱与守卫" do
    test "忙乱时使用 write 文案且保留 prompt" do
      yao1 = item("膏药", meta: %{can_be_applied: true})

      conn =
        run("膏药", [inventory: [instance(yao1)], busy: true],
          items: %{yao1.id => yao1},
          handlers: %{"do_apply" => {TestApply, :run}}
        )

      assert F.output_text(conn) == "你上一个动作还没有完成。\n"
      refute Map.get(conn.private, :applied)
    end

    test "物品被在场守护者守卫时拒绝" do
      yao1 = item("膏药", meta: %{can_be_applied: true})
      guard = %{F.npc(id: "guard-1", name: "守卫") | pid: :guard_pid}
      inst = instance(yao1, %{"guarded" => ["guard-1"]})

      conn =
        run("膏药", [inventory: [inst]],
          items: %{yao1.id => yao1},
          characters: [guard],
          handlers: %{"do_apply" => {TestApply, :run}}
        )

      assert F.output_text(conn) == "守卫正守在膏药一旁，防止任何人拿走。\n"
      refute Map.get(conn.private, :applied)
    end

    test "守护者不在场时不拦截" do
      yao1 = item("膏药", meta: %{can_be_applied: true})
      inst = instance(yao1, %{"guarded" => ["absent-guard"]})

      conn =
        run("膏药", [inventory: [inst]],
          items: %{yao1.id => yao1},
          handlers: %{"do_apply" => {TestApply, :run}}
        )

      assert Map.get(conn.private, :applied) == true
    end
  end

  describe "can_be_applied 分发" do
    test "未标记 can_be_applied 走兜底问句" do
      ordinary = item()

      conn =
        run("长剑", [inventory: [instance(ordinary)]],
          items: %{ordinary.id => ordinary},
          handlers: %{"do_apply" => {TestApply, :run}}
        )

      assert F.output_text(conn) == "怎么用长剑？\n"
      refute Map.get(conn.private, :applied)
    end

    test "标记后调用 do_apply handler" do
      yao1 = item("膏药", meta: %{can_be_applied: true})

      conn =
        run("膏药", [inventory: [instance(yao1)]],
          items: %{yao1.id => yao1},
          handlers: %{"do_apply" => {TestApply, :run}}
        )

      assert Map.get(conn.private, :applied) == true
    end
  end

  describe "命令路由" do
    test "apply <物品> 透传整段文字" do
      {:ok, parsed} = Commands.parse("apply shexiang fen")
      assert parsed.module == ApplyCommand
      assert Map.get(parsed.params, "rest") == "shexiang fen"
    end

    test "bare apply 命中且 rest 为空" do
      {:ok, parsed} = Commands.parse("apply")
      assert parsed.module == ApplyCommand
      assert Map.get(parsed.params, "rest", "") == ""
    end
  end
end
