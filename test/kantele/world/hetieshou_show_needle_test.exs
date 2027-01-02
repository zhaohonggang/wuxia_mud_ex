defmodule Kantele.World.HetieshouShowNeedleTest do
  @moduledoc """
  GAP #978：何铁手 `do_show` 毒针补满（`kungfu/class/wudu/hetieshou.c:716-751`）。
  
  六道 `notify_fail`：无参 / 身上没有 / 非五毒教 / 不是含沙射影 / 已装备 /
  `zhen > 5`；通过后 `message_vision` + `command("say ...")` + `set("zhen", 10)`。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.World.Item.Instance
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.Item.Needle
  alias Kantele.World.Items
  alias Kantele.World.Loader
  alias Kantele.World.NpcActions.ShowNeedle

  @sheying "clone_lib:sheying"

  setup_all do
    world = Kantele.World.TestWorld.load()

    case Items.start_link(name: Items) do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> :ok
    end

    for id <- [@sheying, "clone_lib:changbian"] do
      item = Enum.find(world.items, &(&1.id == id)) || raise("#{id} not found")
      Items.put(id, item)
    end

    hetieshou = Enum.find(world.characters, &(&1.name == "何铁手")) || raise("何铁手 not found")

    %{hetieshou: hetieshou}
  end

  # ---- 夹具 ----

  defp sheying_instance(zhen \\ nil) do
    instance = %Instance{
      id: "inst-sheying",
      item_id: @sheying,
      created_at: DateTime.utc_now(),
      meta: %{}
    }

    if is_integer(zhen), do: %{instance | meta: %{"zhen" => zhen}}, else: instance
  end

  defp conn(opts \\ []) do
    meta = %PlayerMeta{
      vitals: %Vitals{qi: 100},
      stats: %Stats{combat_exp: 1_000_000, shen: -100_000},
      family: %{name: Keyword.get(opts, :family, "五毒教")},
      combat: Keyword.get(opts, :combat, Combat.new())
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "wudu:huating1",
        meta: meta,
        inventory: Keyword.get(opts, :inventory, [])
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp params(trailing, npc \\ %{name: "何铁手"}) do
    %{verb: "show", trailing: trailing, room_id: "wudu:huating1", npc: npc}
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %Conn.Text{data: data} -> data
      %Conn.EventText{text: %Conn.Text{data: data}} -> data
      _ -> ""
    end)
    |> Enum.join()
  end

  defp channel_texts(conn) do
    conn.private.channel_changes
    |> Enum.map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  # ---- 六道 notify_fail ----

  describe "notify_fail 六道门" do
    test "无参数 → 你要亮出什么东西？" do
      conn = ShowNeedle.run(conn(inventory: [sheying_instance()]), params(""))
      assert output_text(conn) =~ "你要亮出什么东西？"
    end

    test "身上没有 → 你身上没有这种东西。" do
      conn = ShowNeedle.run(conn(inventory: []), params("hansha sheying"))
      assert output_text(conn) =~ "你身上没有这种东西。"
    end

    test "非五毒教 → 冷冷望了你一眼，没理你" do
      conn =
        ShowNeedle.run(
          conn(family: "武当派", inventory: [sheying_instance()]),
          params("hansha sheying")
        )

      assert output_text(conn) =~ "何铁手冷冷望了你一眼，没理你。"
    end

    test "不是含沙射影 → 你给我看这个干嘛？" do
      other = %Instance{
        id: "inst-other",
        item_id: "clone_lib:changbian",
        created_at: DateTime.utc_now(),
        meta: %{}
      }

      conn = ShowNeedle.run(conn(inventory: [other]), params("changbian"))
      assert output_text(conn) =~ "何铁手皱了皱眉头，说道：你给我看这个干嘛？"
    end

    test "已装备 → 你不把含沙射影脱下来，叫我怎么帮你装针？" do
      combat = Combat.equip(Combat.new(), :waist, %{name: "含沙射影", armor: 3})

      conn =
        ShowNeedle.run(
          conn(inventory: [sheying_instance(0)], combat: combat),
          params("hansha sheying")
        )

      assert output_text(conn) =~ "你不把含沙射影脱下来，叫我怎么帮你装针？"
    end

    test "zhen > 5 → 毒针用了一半还不到，你瞎急什么！" do
      conn = ShowNeedle.run(conn(inventory: [sheying_instance(6)]), params("hansha sheying"))
      assert output_text(conn) =~ "含沙射影里的毒针用了一半还不到，你瞎急什么！"
    end

    test "zhen == 5 仍可补（LPC 是 > 5）" do
      conn = ShowNeedle.run(conn(inventory: [sheying_instance(5)]), params("hansha sheying"))
      refute output_text(conn) =~ "你瞎急什么"
    end
  end

  # ---- 成功路径 ----

  describe "补满成功" do
    test "message_vision + say + 实例 zhen 归 10", %{hetieshou: npc} do
      conn = ShowNeedle.run(conn(inventory: [sheying_instance(0)]), params("hansha sheying", npc))

      # LPC message_vision（$N = 玩家，发布侧已归一成 {npc}，交给 VisionView）。
      # 原文 `HIC "从$N" HIC "手中接过…又还给了$N" HIC "。"` 在每个 $N 之后
      # 重新上色，故断言按片段拆开（色码夹在中间）。
      vision = channel_texts(conn)
      assert vision =~ "何铁手微微一笑，从{npc}"
      assert vision =~ "手中接过含沙射影，轻轻拨弄几下，又还给了{npc}"
      assert vision =~ "。"
      # LPC command("say ...")
      assert channel_texts(conn) =~ "何铁手说道：行了，含沙射影里的毒针已经补满了。"

      updated = conn.private.update_character || conn.character
      instance = Enum.find(updated.inventory, &(&1.item_id == @sheying))
      assert instance.meta["zhen"] == 10
    end

    test "定义侧初值 10：实例无 zhen 时按定义计 → 毒针还满，拒绝补" do
      conn = ShowNeedle.run(conn(inventory: [sheying_instance()]), params("hansha sheying"))

      # LPC create() 给 `set("zhen", 10)`：新拿到的含沙射影本来就满，
      # `zhen > 5` 门直接拦住，不会写实例键。
      assert output_text(conn) =~ "含沙射影里的毒针用了一半还不到，你瞎急什么！"
      updated = conn.private.update_character || conn.character
      assert Enum.find(updated.inventory, &(&1.item_id == @sheying)).meta["zhen"] == nil
    end

    test "只改目标实例，不动背包里其它物品" do
      other = %Instance{
        id: "inst-other",
        item_id: "clone_lib:changbian",
        created_at: DateTime.utc_now(),
        meta: %{}
      }

      conn =
        ShowNeedle.run(
          conn(inventory: [other, sheying_instance(1)]),
          params("hansha sheying")
        )

      updated = conn.private.update_character || conn.character
      assert Enum.find(updated.inventory, &(&1.id == "inst-other")).meta == %{}
    end
  end

  # ---- Needle 模块 ----

  describe "Kantele.World.Item.Needle" do
    test "定义侧/实例侧两层读取与写回" do
      item = Items.get(@sheying) |> elem(1)
      instance = sheying_instance()

      assert Needle.definition(item) == 10
      assert Needle.count(item, instance) == 10

      instance = Needle.put_count(instance, 3)
      assert Needle.count(item, instance) == 3

      assert Needle.serialize(instance) == %{"zhen" => 3}
      assert Needle.restore(%{instance | meta: %{}}, %{"zhen" => 3}).meta["zhen"] == 3
    end

    test "无 zhen 的物品 count 恒 0" do
      item = Items.get("clone_lib:changbian") |> elem(1)
      assert Needle.definition(item) == nil
      assert Needle.count(item, sheying_instance()) == 0
      assert Needle.serialize(sheying_instance()) == %{}
    end
  end
end
