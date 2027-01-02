defmodule Kantele.World.BaituoCommentsTest.FakeRoom do
  use GenServer

  def start_link({room_id, opts}) do
    GenServer.start_link(__MODULE__, {room_id, opts},
      name: {:global, {Kalevala.World.Room, room_id}}
    )
  end

  def update(room_id, fun) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) -> GenServer.call(pid, {:update, fun})
      _ -> :ok
    end
  end

  @impl true
  def init({room_id, opts}) do
    {:ok,
     %{
       data: %Kantele.World.Room{
         id: room_id,
         name: Keyword.get(opts, :name, room_id),
         flags: Keyword.get(opts, :flags, []),
         exits: Keyword.get(opts, :exits, [])
       },
       private: %{
         characters: Keyword.get(opts, :characters, []),
         item_instances: Keyword.get(opts, :item_instances, [])
       }
     }}
  end

  @impl true
  def handle_call({:update, fun}, _from, state) do
    {:reply, :ok, fun.(state)}
  end
end

defmodule Kantele.World.BaituoCommentsTest do
  @moduledoc """
  #52 `data/world/baituo.comments.txt`（821 行 / 42 块）清理回归测试。
  
  覆盖：UCL 数据补齐、竹篓 reject、蛇胆粉/金丹/青丹/蛇胆膏/引路神蛇、
  金花收绣花鞋、张妈问询、门卫条件问候、山贼/灵蛇/毒蛇 init、
  舞蛇人/教练 accept_fight、化杖为蛇与化蛇为杖 handler 注册。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kalevala.World.Item.Instance
  alias Kantele.Character.{Combat, ItemCommand, PlayerMeta, Stats, Vitals}
  alias Kantele.Npc.EngageRule

  alias Kantele.World.{
    ItemActionHandlers,
    Items,
    JinhuaAccept,
    Loader,
    NpcGreeting,
    NpcInit,
    Room
  }

  alias Kantele.World.InquiryHandlers.BaituoZhangma
  alias Kantele.World.ItemActions.{BaituoEat, BaituoHome, BaituoZhulou}
  alias Kantele.World.ItemEats.BaituoFen

  @zone "baituo"
  @room "baituo:ximen"

  setup_all do
    world = Kantele.World.TestWorld.load()
    %{world: world}
  end

  setup do
    start_supervised!({Kantele.World.BaituoCommentsTest.FakeRoom, {@room, name: "西门"}})

    start_supervised!(
      Supervisor.child_spec(
        {Kantele.World.BaituoCommentsTest.FakeRoom, {"baituo:desert", name: "大沙漠"}},
        id: :baituo_desert_room
      )
    )

    Items.put("baituo:shoe", item("baituo:shoe", "绣花鞋"))
    :ok
  end

  # ---- 工具 ------------------------------------------------------------

  defp item(id, name, meta \\ %{}) do
    %Kalevala.World.Item{id: id, name: name, meta: meta, callback_module: Kantele.World.Item}
  end

  defp inst(id, item_id, item, meta \\ %{}) do
    %Instance{id: id, item_id: item_id, item: item, meta: meta}
  end

  defp conn(opts \\ []) do
    character = %Kalevala.Character{
      id: Keyword.get(opts, :id, "player:test-baituo"),
      name: Keyword.get(opts, :name, "测试玩家"),
      room_id: Keyword.get(opts, :room_id, @room),
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        family: Keyword.get(opts, :family, %{}),
        vitals:
          Keyword.get(opts, :vitals, %Vitals{
            qi: 100,
            max_qi: 100,
            base_qi: 100,
            jing: 100,
            max_jing: 100,
            base_jing: 100
          }),
        stats: Keyword.get(opts, :stats, %Stats{}),
        combat: Keyword.get(opts, :combat, %Combat{})
      }
    }

    %Conn{
      character: character,
      private: %Conn.Private{room: %Room{id: @room}, channel_changes: []},
      output: []
    }
  end

  defp out_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %{data: text} when is_binary(text) -> [text]
      _ -> []
    end)
    |> Enum.join()
  end

  defp channel_text(conn) do
    (conn.private.channel_changes || [])
    |> Enum.flat_map(fn
      {:publish, _channel, %Event{data: %{text: t}}, _opts, _error} -> [t]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp loaded_item(world, key) do
    Enum.find(world.items, &(&1.id == "#{@zone}:#{key}"))
  end

  defp loaded_char(world, key) do
    characters = Enum.find(world.zones, &(&1.id == @zone)) |> Map.get(:characters)
    Map.get(characters, String.to_atom(key)) || Map.get(characters, key)
  end

  # ---- UCL / loader 数据 ----

  describe "UCL 数据补齐（Loader）" do
    test "竹篓 items.meta 含 reject 与 no_limit_amount", %{world: world} do
      zhulou = loaded_item(world, "zhulou")
      assert zhulou.meta.reject.snake_msg == "请用捕捉(catch | buzhuo)指令。"
      assert zhulou.meta.reject.other_msg == "这竹篓是用来捉蛇的。"
      assert zhulou.meta.no_limit_amount == true

      actions = zhulou.meta.actions
      assert Enum.any?(actions, &(&1.verb == "catch" and &1.handler == "do_catch_zhulou"))
      assert Enum.any?(actions, &(&1.verb == "buzhuo" and &1.handler == "do_catch_zhulou"))
      assert Enum.any?(actions, &(&1.verb == "free" and &1.handler == "do_free_zhulou"))
      assert Enum.any?(actions, &(&1.verb == "fang" and &1.handler == "do_free_zhulou"))
    end

    test "蛇胆粉 only_do_effect / 金丹青丹蛇胆膏私有 eat / 引路神蛇 home", %{world: world} do
      assert loaded_item(world, "fen").meta.only_do_effect == true
      assert loaded_item(world, "fen").name == "蛇胆粉"

      assert Enum.any?(
               loaded_item(world, "jindan").meta.actions,
               &(&1.verb == "eat" and &1.handler == "do_eat_jindan")
             )

      assert Enum.any?(
               loaded_item(world, "qingdan").meta.actions,
               &(&1.verb == "eat" and &1.handler == "do_eat_qingdan")
             )

      assert Enum.any?(
               loaded_item(world, "shedangao").meta.actions,
               &(&1.verb == "eat" and &1.handler == "do_eat_shedangao")
             )

      assert Enum.any?(
               loaded_item(world, "shenshe").meta.actions,
               &(&1.verb == "home" and &1.handler == "do_home_shenshe")
             )
    end

    test "灵蛇杖/蛇杖 bian handler 注册", %{world: world} do
      assert Enum.any?(
               loaded_item(world, "lingshezhang").meta.actions,
               &(&1.verb == "bian" and &1.handler == "convert_lingshe")
             )

      assert Enum.any?(
               loaded_item(world, "shezhang").meta.actions,
               &(&1.verb == "bian" and &1.handler == "convert_snake")
             )
    end

    test "NPC env / accept / apprentice / engage / inquiries 补齐", %{world: world} do
      assert loaded_char(world, "jinhua").meta.env["gold_times"] == 1
      assert [%{kind: "jinhua_shoe"}] = loaded_char(world, "jinhua").meta.accept

      assert loaded_char(world, "lingshe").meta.env["is_snake"] == 1
      assert loaded_char(world, "snake").meta.env["is_snake"] == 1
      assert loaded_char(world, "snaker").meta.env["snake_mount"] == 3

      assert loaded_char(world, "snaker").meta.engage.fight.handler == "Kantele.NPC.BaituoSnaker"

      assert loaded_char(world, "trainer").meta.engage.fight.handler ==
               "Kantele.NPC.BaituoTrainer"

      assert loaded_char(world, "li").meta.apprentice.deny_all == true
      assert loaded_char(world, "trainer").meta.apprentice.deny_all == true

      zhangma = loaded_char(world, "zhangma")
      assert zhangma.meta.inquiry_state["shoe"] == 1
      assert zhangma.meta.inquiries["金花"] == %{"kind" => "zhangma_hua", "count" => "shoe"}
    end

    test "所有 #52 handler 已注册" do
      for handler <- [
            "do_eat_jindan",
            "do_eat_qingdan",
            "do_eat_shedangao",
            "do_home_shenshe",
            "do_catch_zhulou",
            "do_free_zhulou",
            "convert_lingshe",
            "convert_snake"
          ] do
        assert {:ok, {_mod, :run}} = ItemActionHandlers.lookup(handler)
      end
    end
  end

  # ---- 容器 reject（put 路径）----

  describe "竹篓 reject()（put 路径）" do
    test "放蛇类进竹篓 → 请用捕捉指令", %{world: world} do
      zhulou = loaded_item(world, "zhulou")
      snake = item("baituo:lingshe", "灵蛇", %{race: "蛇类", is_container: false})

      c =
        conn(
          inventory: [
            inst("i-zhulou", "baituo:zhulou", %{
              zhulou
              | meta: Map.put(zhulou.meta, :is_container, 1)
            }),
            inst("i-snake", "baituo:lingshe", snake)
          ]
        )

      c2 = ItemCommand.put(c, %{"item" => "灵蛇", "target" => "竹篓"})
      assert String.contains?(out_text(c2), "请用捕捉(catch | buzhuo)指令。")
    end

    test "放非蛇类进竹篓 → 这竹篓是用来捉蛇的", %{world: world} do
      zhulou = loaded_item(world, "zhulou")
      shoe = item("baituo:shoe", "绣花鞋", %{is_container: false})

      c =
        conn(
          inventory: [
            inst("i-zhulou", "baituo:zhulou", %{
              zhulou
              | meta: Map.put(zhulou.meta, :is_container, 1)
            }),
            inst("i-shoe", "baituo:shoe", shoe)
          ]
        )

      c2 = ItemCommand.put(c, %{"item" => "绣花鞋", "target" => "竹篓"})
      assert String.contains?(out_text(c2), "这竹篓是用来捉蛇的。")
    end
  end

  # ---- 物品行为 ----

  describe "蛇胆粉 / 金丹 / 青丹 / 蛇胆膏 / 引路神蛇" do
    test "蛇胆粉满气血拒绝；伤后服用必走假粉或回血两分支并销毁" do
      for vitals <- [
            %Vitals{qi: 100, max_qi: 100, base_qi: 100},
            %Vitals{qi: 60, max_qi: 60, base_qi: 100}
          ] do
        fen = item("baituo:fen", "蛇胆粉", %{only_do_effect: 1})
        instance = inst("i-fen", "baituo:fen", fen)
        c = conn(inventory: [instance], vitals: vitals)

        {status, c2} = BaituoFen.eat(c, instance, fen, c.character)
        assert status == :done
        text = out_text(c2)
        channel = channel_text(c2)

        if vitals.max_qi >= vitals.base_qi - 20 do
          assert String.contains?(text, "你现在气血充盈，不需要用蛇胆粉。")
          assert length((c2.private.update_character || c2.character).inventory) == 1
        else
          assert String.contains?(channel, "吃下一包蛇胆粉")

          assert Enum.any?([
                   String.contains?(channel, "觉得象是土豆粉，连呼上当"),
                   String.contains?(channel, "顿觉真气上涌，精神好了些")
                 ])

          assert c2.private.update_character.inventory == []
        end
      end
    end

    test "金丹/青丹私有 eat 命中 → 你找死啊；参数不匹配 → :not_handled" do
      for {handler, id, name} <- [
            {"do_eat_jindan", "baituo:jindan", "金蛇胆"},
            {"do_eat_qingdan", "baituo:qingdan", "青蛇胆"}
          ] do
        it = item(id, name, %{aliases: [name]})
        c = conn()

        params = %{handler: handler, trailing: name, item: it, instance: inst("i", id, it)}
        assert String.contains?(out_text(BaituoEat.run(c, params)), "你找死啊。")

        params2 = %{params | trailing: "别的"}
        assert BaituoEat.run(c, params2) == :not_handled
      end
    end

    test "蛇胆膏 max_jing>=200 或 max_qi>=200 拒服；否则按 <180 加 10 / 否则加 2" do
      gao = item("baituo:shedangao", "蛇胆膏", %{aliases: ["蛇胆膏"]})
      inst_gao = inst("i-gao", "baituo:shedangao", gao)

      c_full =
        conn(
          inventory: [inst_gao],
          vitals: %Vitals{
            qi: 200,
            max_qi: 200,
            base_qi: 200,
            jing: 200,
            max_jing: 200,
            base_jing: 200
          }
        )

      params = %{handler: "do_eat_shedangao", trailing: "蛇胆膏", item: gao, instance: inst_gao}
      assert String.contains?(out_text(BaituoEat.run(c_full, params)), "你吃『蛇胆膏』已无效用！")

      c_low =
        conn(
          inventory: [inst_gao],
          vitals: %Vitals{
            qi: 50,
            max_qi: 50,
            base_qi: 100,
            jing: 50,
            max_jing: 50,
            base_jing: 100
          }
        )

      c2 = BaituoEat.run(c_low, params)
      v = c2.private.update_character.meta.vitals
      assert {v.max_jing, v.max_qi, v.jing, v.qi} == {60, 60, 60, 60}
      assert String.contains?(channel_text(c2), "精，气大增")
      assert c2.private.update_character.inventory == []

      c_mid =
        conn(
          inventory: [inst_gao],
          vitals: %Vitals{
            qi: 180,
            max_qi: 180,
            base_qi: 200,
            jing: 180,
            max_jing: 180,
            base_jing: 200
          }
        )

      c3 = BaituoEat.run(c_mid, params)
      v3 = c3.private.update_character.meta.vitals
      assert {v3.max_jing, v3.max_qi} == {182, 182}
    end

    test "引路神蛇 home：非大沙漠 / 非欧阳世家拒绝" do
      params = %{handler: "do_home_shenshe"}

      c1 = conn()
      assert String.contains?(out_text(BaituoHome.run(c1, params)), "必须在西域沙漠")

      c2 = conn(room_id: "baituo:desert")

      assert String.contains?(
               out_text(BaituoHome.run(c2, params)),
               "不知道怎么使用「引路神蛇」"
             )
    end

    test "竹篓 do_catch / do_free 可达门序" do
      zhulou = item("baituo:zhulou", "竹篓", %{reject: %{snake_msg: "请用捕捉指令。"}})
      inst_zhulou = inst("i-basket", "baituo:zhulou", zhulou)

      c = conn(inventory: [inst_zhulou])

      catch_params = fn arg ->
        %{handler: "do_catch_zhulou", trailing: arg, item: zhulou, instance: inst_zhulou}
      end

      assert BaituoEat.run(c, %{
               handler: "unused",
               trailing: "",
               item: zhulou,
               instance: inst_zhulou
             }) == :not_handled

      assert String.contains?(out_text(BaituoZhulou.run(c, catch_params.(""))), "你要捕捉什么？")
      assert String.contains?(out_text(BaituoZhulou.run(c, catch_params.("灵蛇"))), "你要捕捉什么？")

      free_params = %{
        handler: "do_free_zhulou",
        trailing: "",
        item: zhulou,
        instance: inst_zhulou
      }

      assert String.contains?(out_text(BaituoZhulou.run(c, free_params)), "你想把什麽放出竹篓？")

      free_params2 = %{free_params | trailing: "all"}

      assert String.contains?(
               out_text(BaituoZhulou.run(c, free_params2)),
               "这不是你的竹篓，还是别乱动的好。"
             )
    end
  end

  # ---- NPC 行为 ----

  describe "金花 accept_object / 张妈 inquiry_hua / 门卫 greeting" do
    test "金花：错物、gold_times=0 拒绝；绣花鞋首次给 20 两银并置 gold_times=0" do
      shoe = inst("i-shoe", "baituo:shoe", item("baituo:shoe", "绣花鞋"))
      other = inst("i-other", "baituo:shoe2", item("baituo:shoe2", "别的东西"))
      npc = %{id: "baituo:jinhua", name: "金花", room_id: @room, meta: %{env: %{"gold_times" => 1}}}
      parent = self()

      base_data = %{reply_to: parent, respect: "大侠", npc_room_id: @room, from_name: "测试玩家"}

      JinhuaAccept.handle(conn(), npc, other, base_data, "测试玩家")

      assert_received %Event{
        topic: "give_character_object/result",
        data: %{ok: false, reason: r1}
      }

      assert String.contains?(r1, "你给我这个东西干嘛？")

      c2 = JinhuaAccept.handle(conn(), npc, shoe, base_data, "测试玩家")

      assert_received %Event{
        topic: "give_character_object/result",
        data: %{ok: true, coins: 2000, instance_id: "i-shoe"}
      }

      assert c2.private.update_character.meta.env["gold_times"] == 0
      assert String.contains?(channel_text(c2), "泪如雨下")
      assert String.contains?(channel_text(c2), "一大堆白银")

      npc_used = %{npc | meta: %{env: %{"gold_times" => 0}}}
      JinhuaAccept.handle(conn(), npc_used, shoe, base_data, "测试玩家")

      assert_received %Event{
        topic: "give_character_object/result",
        data: %{ok: false, reason: r2}
      }

      assert String.contains?(r2, "我已经有绣花鞋了。")
    end

    test "张妈问询金花：shoe=1 发鞋并扣库存；shoe=0 只回话" do
      c = conn()
      parent = self()
      config = %{"kind" => "zhangma_hua", "count" => "shoe"}

      data = %{
        asker_id: c.character.id,
        npc_room_id: @room,
        npc_pid: parent,
        respect: "大侠",
        remaining: 1
      }

      c2 = BaituoZhangma.run(c, config, data)
      assert_received %Event{topic: "npc/inquiry_consume", data: %{count_key: "shoe"}}
      assert String.contains?(channel_text(c2), "把鞋交给她")

      assert Enum.any?(
               c2.private.update_character.inventory || [],
               &(&1.item_id == "baituo:shoe")
             )

      c3 = BaituoZhangma.run(c, config, %{data | remaining: 0})
      assert String.contains?(out_text(c3), "唉…也不知道现在她到底怎么样了。")
      assert String.contains?(channel_text(c3), "今日我已经托人去寻找了")
    end

    test "门卫条件问候：欧阳世家 / shen>200 / 其余静默" do
      npc = %{id: "baituo:menwei", name: "门卫"}
      assert {:say, [line1]} = NpcGreeting.greet(npc, conn(family: %{name: "欧阳世家"}).character)

      assert String.contains?(line1, "您辛苦了，快请进吧")

      assert {:say, [line2]} = NpcGreeting.greet(npc, conn(stats: %Stats{shen: 300}).character)

      assert String.contains?(line2, "你是来找麻烦的吧")

      assert :skip == NpcGreeting.greet(npc, conn().character)
    end
  end

  describe "init 自动开战与 accept_fight 动态判定" do
    test "NpcInit.Baituo 对 shanzei2 / lingshe / snake 均生效且不误报" do
      p = conn()

      for id <- ["baituo:shanzei2", "baituo:lingshe", "baituo:snake"] do
        assert :skip == NpcInit.init(%{id: id, name: "test", pid: self()}, p.character, p)
      end

      assert :skip == NpcInit.init(%{id: "baituo:menwei", name: "门卫"}, p.character, p)
    end

    test "教练 accept_fight：非欧阳世家 shake+拒绝，欧阳世家放行" do
      npc = %{id: "baituo:trainer", name: "教练", room_id: @room}
      other = conn()

      assert {:deny, "看起来教练并不想跟你较量。\n"} =
               EngageRule.decide(
                 %{engage: %{fight: %{accept: true, handler: "Kantele.NPC.BaituoTrainer"}}},
                 "fight",
                 "教练",
                 npc,
                 other.character
               )

      ouyang = %{
        other.character
        | meta: %{other.character.meta | family: %{name: "欧阳世家", born_family: "欧阳世家"}}
      }

      assert :allow ==
               EngageRule.decide(
                 %{engage: %{fight: %{accept: true, handler: "Kantele.NPC.BaituoTrainer"}}},
                 "fight",
                 "教练",
                 npc,
                 ouyang
               )
    end

    test "舞蛇人 accept_fight：无蟒蛇且 snake_mount=0 拒绝；有蟒蛇放行" do
      npc = %{
        id: "baituo:snaker",
        name: "舞蛇人",
        room_id: @room,
        meta: %{env: %{"snake_mount" => 0}}
      }

      engage = %{engage: %{fight: %{accept: true, handler: "Kantele.NPC.BaituoSnaker"}}}
      attacker = conn().character

      assert {:deny, "看起来舞蛇人并不想跟你较量。\n"} =
               EngageRule.decide(engage, "fight", "舞蛇人", npc, attacker)

      Kantele.World.BaituoCommentsTest.FakeRoom.update(@room, fn state ->
        mangshe = %{id: "m-1", name: "蟒蛇", meta: %{aliases: ["mang she"]}}
        %{state | private: %{state.private | characters: [mangshe]}}
      end)

      assert :allow == EngageRule.decide(engage, "fight", "舞蛇人", npc, attacker)
    end
  end
end
