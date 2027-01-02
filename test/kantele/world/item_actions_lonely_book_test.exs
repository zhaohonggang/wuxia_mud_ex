defmodule Kantele.World.ItemActions.LonelyBookTest do
  @moduledoc """
  #1415 `/clone/lonely/book/*` 物品动作定向测试。
  
  覆盖 nie / pick|turn / skeleton move / jinshe mai|bury / smallbox open / bigbox open，
  以及 UCL actions 与 handler 注册表。单件分支用 `SingletonItems` 的 owner 快照验证
  LPC `environment(ob)` 语义。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.World.Item
  alias Kalevala.World.Item.Instance
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.ItemActionHandlers
  alias Kantele.World.ItemActions.LonelyBook
  alias Kantele.World.Items
  alias Kantele.World.Loader
  alias Kantele.World.SingletonItems

  @room_id "test:lonely"
  @book_ids [
    "clone_lib:18muou",
    "clone_lib:zhujian1",
    "clone_lib:zhujian2",
    "clone_lib:zhujian3",
    "clone_lib:jinshe",
    "clone_lib:jinshe2",
    "clone_lib:jinshe3",
    "jinshe:smallbox",
    "jinshe:bigbox"
  ]

  setup_all do
    case Items.start_link(id: Items, name: Items) do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> :ok
    end

    Enum.each(@book_ids, fn id ->
      Items.put(id, %Item{id: id, name: id, description: "测试物品", meta: %{}})
    end)

    :ok
  end

  setup do
    SingletonItems.init()
    on_exit(fn -> :ets.delete_all_objects(:kantele_singleton_items) end)
    :ok
  end

  defp item(id, opts) do
    %Item{
      id: id,
      name: Keyword.get(opts, :name, id),
      description: "测试物品",
      meta: %{aliases: Keyword.get(opts, :aliases, [])}
    }
  end

  defp instance(item, opts \\ []) do
    %Instance{
      id: Keyword.get(opts, :id, "inst-#{System.unique_integer([:positive])}"),
      item_id: item.id,
      item: item,
      meta: Keyword.get(opts, :meta, %{})
    }
  end

  defp conn(opts) do
    character = %Kalevala.Character{
      id: "player:test",
      name: "测试玩家",
      room_id: @room_id,
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        temp: Keyword.get(opts, :temp, %{}),
        combat: Combat.new(),
        vitals: %Vitals{
          qi: 100,
          max_qi: 100,
          jing: 100,
          max_jing: 100,
          neili: Keyword.get(opts, :neili, 500),
          max_neili: 1000
        },
        stats: %Stats{skills: %{}}
      }
    }

    room = %{id: @room_id, item_instances: Keyword.get(opts, :room_items, [])}

    %Conn{
      character: character,
      private: %Conn.Private{room: room, channel_changes: []},
      output: []
    }
  end

  defp params(handler, item, instance, opts \\ []) do
    %{
      verb: Keyword.get(opts, :verb, "run"),
      trailing: Keyword.get(opts, :trailing, ""),
      room_id: @room_id,
      item: item,
      instance: instance,
      handler: handler
    }
  end

  defp updated(conn) do
    conn.private.update_character || conn.character
  end

  defp inventory_ids(conn), do: Enum.map(updated(conn).inventory, & &1.item_id)

  defp room_instances(conn), do: conn.private.room.item_instances

  defp room_instance_ids(conn), do: Enum.map(room_instances(conn), & &1.item_id)

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %Conn.Text{data: text} -> text
      %Conn.EventText{text: %Conn.Text{data: text}} -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  defp published_text(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn change ->
      match?({:publish, _, %Kalevala.Event{topic: Kalevala.Event.Message}, _, _}, change)
    end)
    |> Enum.map(fn {:publish, _channel, event, _opts, _error} -> event.data.text end)
    |> Enum.join("")
  end

  test "UCL actions 与 handler 注册表完整落地" do
    world = Kantele.World.TestWorld.load()

    expected = [
      {"clone_lib:18niou", "nie", "do_nie_18niou"},
      {"clone_lib:huangjinfu", "pick", "do_pick_huangjinfu"},
      {"clone_lib:huangjinfu", "turn", "do_pick_huangjinfu"},
      {"shenfeng:skeleton1", "move", "do_move_shenfeng_skeleton"},
      {"shenfeng:skeleton2", "move", "do_move_shenfeng_skeleton"},
      {"jinshe:skeleton", "mai", "do_mai_jinshe_skeleton"},
      {"jinshe:skeleton", "bury", "do_mai_jinshe_skeleton"},
      {"jinshe:smallbox", "open", "do_open_jinshe_smallbox"},
      {"jinshe:bigbox", "open", "do_open_jinshe_bigbox"}
    ]

    Enum.each(expected, fn {id, verb, handler} ->
      item = Enum.find(world.items, &(&1.id == id)) || raise("#{id} not found")

      assert Enum.any?(item.meta.actions, fn action ->
               action.verb == verb and action.handler == handler
             end),
             "#{id} missing #{verb} -> #{handler}"

      assert {:ok, {LonelyBook, :run}} == ItemActionHandlers.lookup(handler)
    end)
  end

  describe "18niou / nie" do
    test "单件未发放：木偶入包、泥偶销毁、owner 登记" do
      niou = item("clone_lib:18niou", aliases: ["18 niou", "18", "niou"])
      inst = instance(niou)
      c = conn(inventory: [inst])

      result =
        LonelyBook.run(
          c,
          params("do_nie_18niou", niou, inst, trailing: "18 niou")
        )

      assert published_text(result) =~ "露出一个裸体的木偶"
      assert "clone_lib:18muou" in inventory_ids(result)
      refute inst.id in Enum.map(updated(result).inventory, & &1.id)
      assert %{kind: :character, name: "测试玩家"} = SingletonItems.owner("clone_lib:18muou")
    end

    test "单件已发放：烂泥文案，泥偶仍销毁" do
      SingletonItems.register("clone_lib:18muou", %{kind: :npc, name: "别人"})
      niou = item("clone_lib:18niou", aliases: ["18 niou", "18", "niou"])
      inst = instance(niou)
      c = conn(inventory: [inst])

      result = LonelyBook.run(c, params("do_nie_18niou", niou, inst, trailing: "niou"))

      assert published_text(result) =~ "化作了一块块烂泥"
      refute "clone_lib:18muou" in inventory_ids(result)
      assert updated(result).inventory == []
    end

    test "arg 不匹配 → :not_handled" do
      niou = item("clone_lib:18niou", aliases: ["18 niou", "18", "niou"])
      inst = instance(niou)

      assert :not_handled ==
               LonelyBook.run(
                 conn(inventory: [inst]),
                 params("do_nie_18niou", niou, inst, trailing: "foo")
               )
    end
  end

  describe "huangjinfu / pick|turn" do
    test "单件未发放：竹简入包并登记 owner" do
      axe = item("clone_lib:huangjinfu", aliases: ["huangjin fu", "huangjin", "fu"])
      inst = instance(axe)

      result =
        LonelyBook.run(
          conn(inventory: [inst]),
          params("do_pick_huangjinfu", axe, inst, trailing: "fu")
        )

      assert published_text(result) =~ "扭开斧柄"
      assert "clone_lib:zhujian1" in inventory_ids(result)
      assert %{kind: :character, name: "测试玩家"} = SingletonItems.owner("clone_lib:zhujian1")
    end

    test "单件已发放：柄中空空如也" do
      SingletonItems.register("clone_lib:zhujian1", %{kind: :npc})
      axe = item("clone_lib:huangjinfu", aliases: ["huangjin fu", "huangjin", "fu"])
      inst = instance(axe)

      result =
        LonelyBook.run(
          conn(inventory: [inst]),
          params("do_pick_huangjinfu", axe, inst, trailing: "huangjin fu")
        )

      assert output_text(result) =~ "柄中空空如也"
      refute "clone_lib:zhujian1" in inventory_ids(result)
    end
  end

  describe "shenfeng skeleton / move" do
    test "skeleton1：竹简落到当前房间地面并登记 owner" do
      skeleton = item("shenfeng:skeleton1", aliases: ["Skeleton", "skeleton", "骸骨"])
      inst = instance(skeleton)

      result =
        LonelyBook.run(
          conn(room_items: [inst]),
          params("do_move_shenfeng_skeleton", skeleton, inst, trailing: "skeleton")
        )

      assert published_text(result) =~ "下面豁然藏有一卷竹简"
      assert "clone_lib:zhujian2" in room_instance_ids(result)
      assert %{kind: :character, name: "测试玩家"} = SingletonItems.owner("clone_lib:zhujian2")
    end

    test "skeleton2：落到 zhujian3" do
      skeleton = item("shenfeng:skeleton2", aliases: ["Skeleton", "skeleton", "骸骨"])
      inst = instance(skeleton)

      result =
        LonelyBook.run(
          conn(room_items: [inst]),
          params("do_move_shenfeng_skeleton", skeleton, inst, trailing: "骸骨")
        )

      assert "clone_lib:zhujian3" in room_instance_ids(result)
      assert %{kind: :character, name: "测试玩家"} = SingletonItems.owner("clone_lib:zhujian3")
    end

    test "单件已发放：什么也没发现" do
      SingletonItems.register("clone_lib:zhujian2", %{kind: :npc})
      skeleton = item("shenfeng:skeleton1", aliases: ["Skeleton", "skeleton", "骸骨"])
      inst = instance(skeleton)

      result =
        LonelyBook.run(
          conn(room_items: [inst]),
          params("do_move_shenfeng_skeleton", skeleton, inst, trailing: "skeleton")
        )

      assert published_text(result) =~ "可是什么也没发现"
      refute "clone_lib:zhujian2" in room_instance_ids(result)
    end
  end

  describe "jinshe skeleton / mai|bury" do
    test "首次挖：大铁盒落房间、marks/jinshe=1、big_count 递减" do
      skeleton = item("jinshe:skeleton", aliases: ["skeleton"])
      inst = instance(skeleton, meta: %{big_count: 1, small_count: 1})

      result =
        LonelyBook.run(
          conn(room_items: [inst], neili: 500),
          params("do_mai_jinshe_skeleton", skeleton, inst, trailing: "skeleton")
        )

      assert published_text(result) =~ "大铁盒"
      assert "jinshe:bigbox" in room_instance_ids(result)
      assert PlayerMeta.get_temp(updated(result).meta, "marks/jinshe") == "1"

      dug = Enum.find(room_instances(result), &(&1.id == inst.id))
      assert dug.meta.big_count == 0
    end

    test "二次挖：小铁盒落房间、marks/jinshe=2、small_count 递减" do
      skeleton = item("jinshe:skeleton", aliases: ["skeleton"])
      inst = instance(skeleton, meta: %{big_count: 0, small_count: 1})

      result =
        LonelyBook.run(
          conn(room_items: [inst], neili: 500, temp: %{"marks/jinshe" => "1"}),
          params("do_mai_jinshe_skeleton", skeleton, inst, trailing: "skeleton")
        )

      assert published_text(result) =~ "又是一只铁盒"
      assert "jinshe:smallbox" in room_instance_ids(result)
      assert PlayerMeta.get_temp(updated(result).meta, "marks/jinshe") == "2"

      dug = Enum.find(room_instances(result), &(&1.id == inst.id))
      assert dug.meta.small_count == 0
    end

    test "内力不足：不落盒、内力清零" do
      skeleton = item("jinshe:skeleton", aliases: ["skeleton"])
      inst = instance(skeleton, meta: %{big_count: 1})

      result =
        LonelyBook.run(
          conn(room_items: [inst], neili: 50),
          params("do_mai_jinshe_skeleton", skeleton, inst, trailing: "skeleton")
        )

      assert published_text(result) =~ "挖不到什么"
      refute "jinshe:bigbox" in room_instance_ids(result)
      assert updated(result).meta.vitals.neili == 0
    end

    test "arg 不匹配：你要埋什么" do
      skeleton = item("jinshe:skeleton", aliases: ["skeleton"])
      inst = instance(skeleton)

      result =
        LonelyBook.run(
          conn(room_items: [inst]),
          params("do_mai_jinshe_skeleton", skeleton, inst, trailing: "box")
        )

      assert output_text(result) =~ "你要埋什么?"
    end
  end

  describe "jinshe boxes / open" do
    test "小铁盒：三本书入包，jinshe 登记单件" do
      box = item("jinshe:smallbox", aliases: ["small box", "box"])
      inst = instance(box, meta: %{open_count: 1})

      result =
        LonelyBook.run(
          conn(room_items: [inst]),
          params("do_open_jinshe_smallbox", box, inst)
        )

      assert published_text(result) =~ "盒子里有三本书"
      assert "clone_lib:jinshe" in inventory_ids(result)
      assert "clone_lib:jinshe2" in inventory_ids(result)
      assert "clone_lib:jinshe3" in inventory_ids(result)
      assert %{kind: :character, name: "测试玩家"} = SingletonItems.owner("clone_lib:jinshe")

      opened = Enum.find(room_instances(result), &(&1.id == inst.id))
      assert opened.meta.open_count == 0
    end

    test "小铁盒重复开启：铁盒已经被别人打开过了" do
      box = item("jinshe:smallbox", aliases: ["small box", "box"])
      inst = instance(box, meta: %{open_count: 0})

      result =
        LonelyBook.run(
          conn(room_items: [inst]),
          params("do_open_jinshe_smallbox", box, inst)
        )

      assert output_text(result) =~ "铁盒已经被别人打开过了"
      assert inventory_ids(result) == []
    end

    test "大铁盒：毒箭文案与死亡原因" do
      box = item("jinshe:bigbox", aliases: ["big box", "box"])
      inst = instance(box, meta: %{open_count: 1})

      result =
        LonelyBook.run(
          conn(room_items: [inst]),
          params("do_open_jinshe_bigbox", box, inst)
        )

      assert published_text(result) =~ "原来盒里是毒箭"

      # LPC 先 set_temp("die_reason") 再 die()；ex 的 Damage.die 收尾会清掉该临时键，
      # 因此从玩家死亡后的可观察状态（qi=1 / ghost）验证 die() 确实执行。
      assert updated(result).meta.vitals.qi == 1
      assert updated(result).meta.damage.ghost == true

      opened = Enum.find(room_instances(result), &(&1.id == inst.id))
      assert opened.meta.open_count == 0
    end

    test "大铁盒重复开启：铁盒早被别人打开了" do
      box = item("jinshe:bigbox", aliases: ["big box", "box"])
      inst = instance(box, meta: %{open_count: 0})

      result =
        LonelyBook.run(
          conn(room_items: [inst]),
          params("do_open_jinshe_bigbox", box, inst)
        )

      assert output_text(result) =~ "铁盒早被别人打开了"
    end
  end
end
