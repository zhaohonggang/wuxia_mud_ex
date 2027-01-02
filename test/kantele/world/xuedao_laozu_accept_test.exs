defmodule Kantele.World.XuedaoLaozuAcceptTest do
  @moduledoc """
  血刀老祖（`xuedao_laozu`）accept_object（对应 LPC
  `kungfu/class/xuedao/laozu.c:817-837`）。
  
  - `XuedaoLaozuAccept.handle/5`（NPC 进程侧）：非血刀 -> 拒收（`give/result` ok:false）；
    血刀 -> 按是否嫡传选台词，发 `give_character_object/result`（ok:true，destruct 等价）
    由玩家进程移除实例。
  - `GiveEvent.receive` 兜底：`kind="xuedao_laozu"` 规则命中才转交 handler；
    其它物品 id 不命中（不再走旧 `kind="any"` 全收）。
  - Loader：`xuedao_laozu` 落 `meta.unconcious == "die"`（LPC `unconcious(){ die(); }`）
    与 `accept = [{kind: "xuedao_laozu"}]`。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kalevala.World.Item.Instance
  alias Kantele.Character.Combat
  alias Kantele.Character.GiveEvent
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.World.XuedaoLaozuAccept

  @sabre_id "xuedao"
  @laozu_id "xuedao_laozu"

  defp npc_conn do
    %Conn{
      character: %Kalevala.Character{
        id: @laozu_id,
        name: "血刀老祖",
        room_id: "xuedao:shandong3",
        inventory: [],
        meta: %NonPlayerMeta{
          zone_id: "xuedao",
          vitals: Kantele.Character.Vitals.new(),
          stats: Kantele.Character.Stats.new(),
          combat: Combat.new()
        }
      },
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp instance(item_id \\ @sabre_id) do
    %Instance{
      id: "xuedao-inst-#{:erlang.unique_integer([:monotonic])}",
      item_id: item_id,
      created_at: DateTime.utc_now()
    }
  end

  # broadcast_vision 走 Conn.publish_message -> conn.private.channel_changes，
  # 不进 conn.output；从频道发布里取广播文案。
  defp publishes(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, "rooms:" <> _, _, _, _} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _channel, msg, _options, _fun} -> msg.data.text end)
    |> Enum.join("")
  end

  describe "XuedaoLaozuAccept.handle（血刀老祖收血刀）" do
    test "非血刀物品 -> 拒收（give/result ok:false），广播「你给我这种东西干什么？」" do
      conn0 = npc_conn()
      data = %{reply_to: self(), from_id: "player:test", from_master_id: "other"}
      inst = instance("test:baozi")

      conn1 = XuedaoLaozuAccept.handle(conn0, conn0.character, inst, data, "玩家")

      assert_receive %Event{topic: "give/result", data: %{ok: false, item_id: "test:baozi"}}, 1000
      # 拒收：不发 destruct（give_character_object/result）
      refute_receive %Event{topic: "give_character_object/result"}, 500
      assert publishes(conn1) =~ "你给我这种东西干什么？"
    end

    test "血刀 + 非嫡传 -> 台词「不错，不错！」并销毁（give_character_object/result ok:true）" do
      conn0 = npc_conn()
      data = %{reply_to: self(), from_id: "player:test", from_master_id: "someone-else"}
      inst = instance()

      conn1 = XuedaoLaozuAccept.handle(conn0, conn0.character, inst, data, "玩家")

      assert_receive %Event{
                       topic: "give_character_object/result",
                       data: %{ok: true, instance_id: id}
                     },
                     1000

      assert id == inst.id
      # 不再落 give/result（拒收路径才落）
      refute_receive %Event{topic: "give/result"}, 300
      assert publishes(conn1) =~ "不错，不错！"
      refute publishes(conn1) =~ "很好，很好！"
    end

    test "血刀 + 嫡传（from_master_id == laozu.id）-> 台词「很好，很好！」并销毁" do
      conn0 = npc_conn()
      data = %{reply_to: self(), from_id: "player:test", from_master_id: @laozu_id}
      inst = instance()

      conn1 = XuedaoLaozuAccept.handle(conn0, conn0.character, inst, data, "玩家")

      assert_receive %Event{
                       topic: "give_character_object/result",
                       data: %{ok: true, instance_id: id}
                     },
                     1000

      assert id == inst.id
      assert publishes(conn1) =~ "很好，很好！"
      refute publishes(conn1) =~ "不错，不错！"
    end
  end

  # ---- GiveEvent.receive（xuedao_laozu 规则命中/不命中） ----

  defp laozu_conn do
    %Conn{
      character: %Kalevala.Character{
        id: @laozu_id,
        name: "血刀老祖",
        room_id: "xuedao:shandong3",
        inventory: [],
        meta: %NonPlayerMeta{
          zone_id: "xuedao",
          accept: [%{kind: "xuedao_laozu"}],
          vitals: Kantele.Character.Vitals.new(),
          stats: Kantele.Character.Stats.new(),
          combat: Combat.new()
        }
      },
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  describe "GiveEvent.receive（xuedao_laozu 规则）" do
    setup do
      if is_nil(Process.whereis(Kantele.World.Items)) do
        {:ok, _pid} = Kantele.World.Items.start_link(name: Kantele.World.Items)
      end

      sabre = struct(Kalevala.World.Item, id: "xuedao", name: "血刀")
      Kantele.World.Items.put(sabre.id, sabre)

      on_exit(fn ->
        if Process.whereis(Kantele.World.Items) do
          Kantele.World.Items.delete(sabre.id)
        end
      end)

      :ok
    end

    test "物品未注册（Items.get 失败）-> give/result(ok:false)，不发 destruct" do
      # test:baozi 未注册 -> match_accept_rule 返回 {:error, ...} -> ok:false
      _conn =
        GiveEvent.receive(laozu_conn(), %Event{
          topic: "characters/give",
          data: %{
            item_instance: instance("test:baozi"),
            item_name: "包子",
            from_name: "玩家",
            from_id: "player:test",
            from_master_id: "someone-else",
            reply_to: self()
          }
        })

      assert_receive %Event{topic: "give/result", data: %{ok: false}}, 1000
      refute_receive %Event{topic: "give_character_object/result"}, 500
    end

    test "注册的血刀命中 xuedao_laozu 规则 -> 转交 handler（ok:true destruct）" do
      # 直接以 UCL 形态给 laozu_conn（血刀注册逻辑走 Items.get，此处用注册过的 xuedao id）
      inst = instance()

      _conn =
        GiveEvent.receive(laozu_conn(), %Event{
          topic: "characters/give",
          data: %{
            item_instance: inst,
            item_name: "血刀",
            from_name: "玩家",
            from_id: "player:test",
            from_master_id: "someone-else",
            reply_to: self()
          }
        })

      # 命中 xuedao_laozu 规则 -> handler 发 give_character_object/result(ok:true)
      assert_receive %Event{
                       topic: "give_character_object/result",
                       data: %{ok: true, instance_id: id}
                     },
                     1000

      assert id == inst.id
    end
  end

  # ---- Loader：unconcious + accept 规则 ----

  describe "Loader（xuedao_laozu UCL 数据）" do
    test "meta.unconcious == \"die\"（LPC unconcious(){ die(); }）" do
      laozu = clone_lib_laozu()
      assert laozu, "缺少 clone_lib:xuedao_laozu 定义"
      assert laozu.meta.unconcious == "die"
    end

    test "accept 为 [{kind: \"xuedao_laozu\"}]（不再是 kind=any 全收）" do
      laozu = clone_lib_laozu()
      kinds = Enum.map(laozu.meta.accept, & &1.kind)
      assert kinds == ["xuedao_laozu"]
      refute "any" in kinds
    end
  end

  defp clone_lib_laozu do
    world = Kantele.World.TestWorld.load()
    zone = Enum.find(world.zones, &(&1.id == "clone_lib"))

    zone.characters
    |> Map.values()
    |> Enum.find(&(&1.id == "clone_lib:xuedao_laozu"))
  end
end
