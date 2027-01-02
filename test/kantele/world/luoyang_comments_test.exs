defmodule Kantele.World.LuoyangCommentsTest.FakeRoom do
  use GenServer

  def start_link({room_id, opts}) do
    GenServer.start_link(__MODULE__, {room_id, opts},
      name: {:global, {Kalevala.World.Room, room_id}}
    )
  end

  @impl true
  def init({room_id, opts}) do
    {:ok,
     %{
       data: %Kantele.World.Room{
         id: room_id,
         name: Keyword.get(opts, :name, room_id),
         exits: Keyword.get(opts, :exits, [])
       },
       private: %{
         characters: Keyword.get(opts, :characters, []),
         item_instances: Keyword.get(opts, :item_instances, [])
       }
     }}
  end
end

defmodule Kantele.World.LuoyangCommentsTest do
  @moduledoc """
  #55 `data/world/luoyang.comments.txt`（947 行 / 46 块）清理回归测试。
  
  覆盖：
  - `qi` `unconcious = "die"` / `death_msg`；`redeem` 前向声明无实现；
  - 27 件 NPC 装备/丹药的 `destruct_on_owner_death` 与尸体背包装填过滤；
  - `bingyindamen` / `yuchi` `valid_leave`；`lang` / `tianlong` 单件 carrying；
  - `laobao` 问候；
  - `huazhong` `do_zhonghua` 物品私有动词（播种、销毁花种、扣精）；
  - `miaoyuan` `do_peiyu` / `do_jiaoshui` 完整种花流程（含五种花池、翡翠兰/无名花分支、
    失败分支、忙乱与经验/精力门槛）。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kalevala.World.Item.Instance
  alias Kantele.Character.{Combat, PlayerMeta, Stats, Vitals}
  alias Kantele.Character.CombatEvent
  alias Kantele.Feature.Damage
  alias Kantele.World
  alias Kantele.World.{Corpse, ItemActionHandlers, ItemActionDispatcher, Items, Loader, Room}
  alias Kantele.World.{RoomActionHandlers, RoomActionDispatcher}
  alias Kantele.World.ItemActions.LuoyangHuazhong
  alias Kantele.World.RoomActions.Luoyang.Miaoyuan

  @zone "luoyang"
  @miaoyuan "luoyang:miaoyuan"
  @flower_ids [
    "changan:lan_tiane",
    "changan:hmeigui",
    "changan:zi_luolan",
    "changan:bai_chahua",
    "changan:huang_meigui"
  ]
  @destruct_keys %{
    "luoyang" => [
      "armor1",
      "blade1",
      "club1",
      "dagger1",
      "finger",
      "hammer1",
      "hand",
      "head1",
      "staff1",
      "sword1",
      "wanlun1",
      "whip1"
    ],
    "beijing" => [
      "danA_5",
      "danB_6",
      "danC_5",
      "danD_6",
      "danM_5",
      "danM_9",
      "danS_1",
      "danS_2",
      "danS_3",
      "danS_4",
      "danS_5"
    ],
    "city" => ["jinsijia"],
    "death" => ["armor1", "armor2", "blade1"]
  }

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  setup do
    for id <- @flower_ids ++ ["shenlong:hua4", "shenlong:hua2"] do
      Items.put(id, item(id, item_name(id)))
    end

    Items.put(
      "luoyang:huazhong",
      item("luoyang:huazhong", "花种", %{
        actions: [%{verb: "zhonghua", handler: "do_zhonghua"}]
      })
    )

    Items.put("luoyang:armor1", item("luoyang:armor1", "皮甲", %{destruct_on_owner_death: true}))
    Items.put("luoyang:guo1", item("luoyang:guo1", "苹果", %{destruct_on_owner_death: false}))

    start_supervised!(
      Supervisor.child_spec(
        {Kantele.World.LuoyangCommentsTest.FakeRoom, {@miaoyuan, name: "苗园"}},
        id: :luoyang_fake_miaoyuan
      )
    )

    start_supervised!(
      Supervisor.child_spec(
        {Kantele.World.LuoyangCommentsTest.FakeRoom, {"luoyang:pingyuan", name: "平原"}},
        id: :luoyang_fake_pingyuan
      )
    )

    start_supervised!(
      Supervisor.child_spec(
        {Kantele.World.LuoyangCommentsTest.FakeRoom, {"luoyang:bingyin", name: "兵营"}},
        id: :luoyang_fake_bingyin
      )
    )

    :ok
  end

  # ---- 工具 ------------------------------------------------------------

  defp item_name(id) do
    case id do
      "changan:hmeigui" -> "玫瑰"
      "changan:zi_luolan" -> "紫罗兰"
      "changan:bai_chahua" -> "白茶花"
      "changan:huang_meigui" -> "黄玫瑰"
      "changan:lan_tiane" -> "蓝天鹅"
      "shenlong:hua4" -> "翡翠兰"
      "shenlong:hua2" -> "无名花"
      "luoyang:huazhong" -> "花种"
      other -> other |> String.split(":") |> List.last()
    end
  end

  defp item(id, name, meta \\ %{}) do
    key = id |> String.split(":") |> List.last()
    meta = Map.put_new(meta, :aliases, [key])
    %Kalevala.World.Item{id: id, name: name, meta: meta, callback_module: Kantele.World.Item}
  end

  defp inst(id, item_id, meta \\ %{}) do
    item_def =
      case Items.get(item_id) do
        {:ok, found} -> found
        _ -> item(item_id, item_name(item_id))
      end

    %Instance{id: id, item_id: item_id, item: item_def, meta: meta}
  end

  defp conn(opts \\ []) do
    room_id = Keyword.get(opts, :room_id, @miaoyuan)

    character = %Kalevala.Character{
      id: Keyword.get(opts, :id, "player:test-luoyang"),
      name: Keyword.get(opts, :name, "测试玩家"),
      pid: Keyword.get(opts, :pid),
      room_id: room_id,
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        vitals:
          Keyword.get(opts, :vitals, %Vitals{
            qi: 500,
            max_qi: 500,
            jing: 500,
            max_jing: 500,
            neili: 100
          }),
        stats: Keyword.get(opts, :stats, %Stats{combat_exp: 10_000, potential: 0, con: 20}),
        combat: Keyword.get(opts, :combat, %Combat{}),
        temp: Keyword.get(opts, :temp, %{}),
        marks: Keyword.get(opts, :marks, %{})
      }
    }

    %Conn{
      character: character,
      private: %Conn.Private{
        room: %Room{
          id: room_id,
          actions: %{"peiyu" => "do_peiyu", "jiaoshui" => "do_jiaoshui"}
        },
        channel_changes: []
      },
      session: Keyword.get(opts, :session, %{}),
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

  defp char(conn), do: conn.private.update_character || conn.character
  defp meta(conn), do: char(conn).meta

  defp water_final_conn do
    conn(
      temp: %{"zhonghua" => 1, "peiyu" => 2, "jiaoshui" => 1},
      vitals: %Vitals{jing: 100, max_jing: 100},
      stats: %Stats{combat_exp: 10_000, potential: 0, con: 20}
    )
  end

  defp cleared_temps?(meta) do
    is_nil(PlayerMeta.get_temp(meta, "jiaoshui")) and
      is_nil(PlayerMeta.get_temp(meta, "peiyu")) and
      is_nil(PlayerMeta.get_temp(meta, "zhonghua"))
  end

  defp loaded_char(world, key) do
    characters = Enum.find(world.zones, &(&1.id == @zone)) |> Map.get(:characters)
    Map.get(characters, key) || Map.get(characters, String.to_atom(to_string(key)))
  end

  defp loaded_item(world, zone, key) do
    Enum.find(world.items, &(&1.id == "#{zone}:#{key}"))
  end

  defp loaded_room(world, key) do
    Enum.find(world.rooms, &(&1.id == "#{@zone}:#{key}"))
  end

  # ---- UCL 数据契约 ----------------------------------------------------

  describe "UCL 装载与注册" do
    test "qi 自定义 die/unconcious 已落地", %{world: world} do
      qi = loaded_char(world, "qi")
      assert qi.name == "祁老二"
      assert qi.meta.unconcious == "die"
      assert qi.meta.death_msg == "\\n{npc}死了。\\n"
    end

    test "huazhong 已声明 zhonghua 私有动词", %{world: world} do
      huazhong = loaded_item(world, @zone, "huazhong")
      assert huazhong.meta.actions == [%{verb: "zhonghua", handler: "do_zhonghua"}]
      assert {:ok, {LuoyangHuazhong, :run}} = ItemActionHandlers.lookup("do_zhonghua")
    end

    test "27 件 LPC owner_is_killed() 物品已标记 destruct_on_owner_death", %{world: world} do
      for {zone, keys} <- @destruct_keys do
        for key <- keys do
          item = loaded_item(world, zone, key)
          assert item != nil, "#{zone}:#{key} 缺失"

          assert item.meta.destruct_on_owner_death == true,
                 "#{zone}:#{key} 未标记 destruct_on_owner_death"
        end
      end

      # 普通物品不应被误标
      assert loaded_item(world, @zone, "guo1").meta.destruct_on_owner_death == false
    end

    test "bingyindamen / yuchi valid_leave 条件可执行", %{world: world} do
      bingyindamen = loaded_room(world, "bingyindamen")
      yuchi = loaded_room(world, "yuchi")

      assert [%{direction: "north", message: "官兵拦住了你的去路。"}] = bingyindamen.exit_vetoes
      assert length(yuchi.exit_vetoes) == 2

      for room <- [bingyindamen, yuchi],
          veto <- room.exit_vetoes do
        assert World.LpcCondition.enforceable?(veto.condition) == true
      end
    end

    test "lang / tianlong 单件 carrying 配置保留" do
      lang = Kantele.World.TestWorld.load()
      assert lang != nil

      lang_char = loaded_char(lang, :lang)
      tianlong_char = loaded_char(lang, :tianlong)

      lang_carry = lang_char.meta.carry
      tianlong_carry = tianlong_char.meta.carry

      assert Enum.any?(lang_carry, fn entry ->
               is_map(entry) and entry[:id] == "clone_lib.items.zhaobook.id" and
                 entry[:singleton] == "true" and entry[:chance] == 4
             end)

      assert Enum.any?(tianlong_carry, fn entry ->
               is_map(entry) and entry[:id] == "clone_lib.items.tianlongzhi.id" and
                 entry[:singleton] == "true" and entry[:chance] == 10
             end)
    end

    test "luoyang:miaoyuan 双 handler 已注册" do
      assert RoomActionHandlers.registered?(@miaoyuan, "do_peiyu")
      assert RoomActionHandlers.registered?(@miaoyuan, "do_jiaoshui")
      assert "luoyang:miaoyuan" in RoomActionHandlers.registered_rooms()
    end
  end

  # ---- qi 死亡与 owner_is_killed() -------------------------------------

  describe "qi die/unconcious 与尸体掉落过滤" do
    test "CombatEvent.death_broadcast 使用专属死亡播报", %{world: world} do
      qi = loaded_char(world, "qi")
      char = %Kalevala.Character{id: "luoyang:qi", name: qi.name, meta: qi.meta}

      assert CombatEvent.death_broadcast(char) == "\n祁老二死了。\n"
    end

    test "unconcious 覆写为 die（NPC 死亡标记而非昏迷）", %{world: world} do
      qi = loaded_char(world, "qi")

      char = %Kalevala.Character{
        id: "luoyang:qi",
        name: qi.name,
        meta: %{qi.meta | combat: %{qi.meta.combat | dead: false}}
      }

      # NPC 用 NonPlayerMeta 时 Damage.unconcious 经 unconcious_override 转 die
      assert {:ok, dead} = Damage.unconcious(char)
      assert dead.meta.combat.dead == true
    end

    test "destruct_on_owner_death 物品不进入尸体容器", %{world: world} do
      armor = loaded_item(world, @zone, "armor1")
      guo = loaded_item(world, @zone, "guo1")
      assert armor.meta.destruct_on_owner_death == true

      victim = %Kalevala.Character{
        id: "npc:luoyang_guard",
        name: "洛阳官兵",
        room_id: "luoyang:bingyin",
        inventory: [
          inst("inst-armor", "luoyang:armor1"),
          inst("inst-guo", "luoyang:guo1")
        ],
        meta: %PlayerMeta{}
      }

      assert :ok = Corpse.spawn(victim)

      corpse =
        Enum.find(Room.snapshot("luoyang:bingyin").items, &(&1.item.meta[:is_corpse] == true))

      assert corpse != nil
      contents = corpse.item.meta.contents
      assert Enum.map(contents, & &1.item_id) == ["luoyang:guo1"]
      assert guo.meta.destruct_on_owner_death == false
    end
  end

  # ---- do_zhonghua ----------------------------------------------------

  describe "huazhong do_zhonghua" do
    test "非苗园拒绝", %{world: _world} do
      seed = inst("seed-1", "luoyang:huazhong")
      c = conn(room_id: "luoyang:pingyuan", inventory: [seed])

      ok =
        LuoyangHuazhong.run(c, %{
          handler: "do_zhonghua",
          room_id: "luoyang:pingyuan",
          instance: seed
        })

      assert out_text(ok) =~ "这里似乎不适合种花吧？"
      assert char(ok).meta.temp["zhonghua"] == nil
    end

    test "经验不足拒绝", %{world: _world} do
      seed = inst("seed-1", "luoyang:huazhong")
      c = conn(inventory: [seed], stats: %Stats{combat_exp: 4999})
      ok = LuoyangHuazhong.run(c, %{handler: "do_zhonghua", room_id: @miaoyuan, instance: seed})
      assert out_text(ok) =~ "你的经验尚浅"
    end

    test "高经验且种花次数 > 1000 拒绝", %{world: _world} do
      seed = inst("seed-1", "luoyang:huazhong")

      c =
        conn(
          inventory: [seed],
          stats: %Stats{combat_exp: 30_001},
          marks: %{"job_zhonghua" => 1001}
        )

      ok = LuoyangHuazhong.run(c, %{handler: "do_zhonghua", room_id: @miaoyuan, instance: seed})
      assert out_text(ok) =~ "以你的身份大概不适合种花了吧"
    end

    test "已播种时提示培育", %{world: _world} do
      seed = inst("seed-1", "luoyang:huazhong")
      c = conn(inventory: [seed], temp: %{"zhonghua" => 1})
      ok = LuoyangHuazhong.run(c, %{handler: "do_zhonghua", room_id: @miaoyuan, instance: seed})
      assert out_text(ok) =~ "种子已经播种了"
      assert length(char(ok).inventory) == 1
    end

    test "播种成功：广播 + 提示 + 置 temp + 销毁花种 + jing - 50", %{world: _world} do
      seed = inst("seed-1", "luoyang:huazhong")
      c = conn(inventory: [seed], vitals: %Vitals{jing: 120, max_jing: 120})
      ok = LuoyangHuazhong.run(c, %{handler: "do_zhonghua", room_id: @miaoyuan, instance: seed})

      assert channel_text(ok) =~ "{npc}用手在地上挖了一个小坑，把花种放了进去。"
      assert out_text(ok) =~ "种子已经播种了，现在该培育(peiyu)花种了。"
      assert meta(ok).temp["zhonghua"] == 1
      assert char(ok).inventory == []
      assert meta(ok).vitals.jing == 70
    end

    test "分发器经 UCL actions 命中 ItemActionHandlers", %{world: _world} do
      seed = inst("seed-1", "luoyang:huazhong")
      c = conn(inventory: [seed])
      assert {:handled, ok} = ItemActionDispatcher.dispatch(c, "zhonghua")
      assert meta(ok).temp["zhonghua"] == 1
    end
  end

  # ---- do_peiyu -------------------------------------------------------

  describe "miaoyuan do_peiyu" do
    test "无种子拒绝", %{world: _world} do
      c = conn()
      ok = Miaoyuan.run(c, %{verb: "peiyu", room_id: @miaoyuan})
      assert out_text(ok) =~ "你种子都没有，还想种花？"
    end

    test "已完成培育提示浇水", %{world: _world} do
      c = conn(temp: %{"zhonghua" => 1, "jiaoshui" => 1})
      ok = Miaoyuan.run(c, %{verb: "peiyu", room_id: @miaoyuan})
      assert out_text(ok) =~ "现在可以浇水(jiaoshui)"
    end

    test "经验/精力/次数门槛", %{world: _world} do
      low = conn(temp: %{"zhonghua" => 1}, stats: %Stats{combat_exp: 4999})
      assert out_text(Miaoyuan.run(low, %{verb: "peiyu"})) =~ "你的经验尚浅"

      high =
        conn(
          temp: %{"zhonghua" => 1},
          stats: %Stats{combat_exp: 30_001},
          marks: %{"job_zhonghua" => 1001}
        )

      assert out_text(Miaoyuan.run(high, %{verb: "peiyu"})) =~ "以你的身份大概不适合种花了吧"

      tired = conn(temp: %{"zhonghua" => 1}, vitals: %Vitals{jing: 49})
      assert out_text(Miaoyuan.run(tired, %{verb: "peiyu"})) =~ "你已经很疲惫了"
    end

    test "培育成功：置双 temp + 忙乱 1..3 + 广播", %{world: _world} do
      c = conn(temp: %{"zhonghua" => 1})
      ok = Miaoyuan.run(c, %{verb: "peiyu", room_id: @miaoyuan})

      assert channel_text(ok) =~ "{npc}把土坑周围好好地修整了一下"
      assert meta(ok).temp["peiyu"] == 1
      assert meta(ok).temp["jiaoshui"] == 1
      assert meta(ok).combat.busy in 1..3
    end
  end

  # ---- do_jiaoshui ----------------------------------------------------

  describe "miaoyuan do_jiaoshui" do
    test "精力不足 / 忙乱 / 未培育守门", %{world: _world} do
      tired = conn(vitals: %Vitals{jing: 49})
      assert out_text(Miaoyuan.run(tired, %{verb: "jiaoshui"})) =~ "你已经很疲惫了"

      busy = conn(combat: %Combat{busy: 2})
      assert out_text(Miaoyuan.run(busy, %{verb: "jiaoshui"})) =~ "你正忙着呢，别着急。"

      no_peiyu = conn(temp: %{"peiyu" => 0})
      assert out_text(Miaoyuan.run(no_peiyu, %{verb: "jiaoshui"})) =~ "你没事干浇什么水啊！"
    end

    test "第一次浇水：广播 + jing - 30 + peiyu=2 + 忙乱 1..2", %{world: _world} do
      c =
        conn(
          temp: %{"zhonghua" => 1, "peiyu" => 1, "jiaoshui" => 1},
          vitals: %Vitals{jing: 100, max_jing: 100}
        )

      ok = Miaoyuan.run(c, %{verb: "jiaoshui", room_id: @miaoyuan})
      assert channel_text(ok) =~ "{npc}拿起水壶给小坑浇了一些水。"
      assert meta(ok).temp["peiyu"] == 2
      assert meta(ok).vitals.jing == 70
      assert meta(ok).combat.busy in 1..2
    end

    test "分发器经 UCL actions 命中 RoomActionHandlers", %{world: _world} do
      c = conn(temp: %{"zhonghua" => 1})
      assert {:handled, ok} = RoomActionDispatcher.dispatch(c, "peiyu")
      assert meta(ok).temp["peiyu"] == 1
    end

    test "第二次浇水：失败分支（seed 1）", %{world: _world} do
      :rand.seed(:exsss, {1, 7, 13})
      c = water_final_conn()
      ok = Miaoyuan.run(c, %{verb: "jiaoshui", room_id: @miaoyuan})

      assert channel_text(ok) =~ "{npc}笨手笨脚的拿起水壶给小坑里浇水，结果水洒的太多把花给毁了。"
      assert char(ok).inventory == []
      assert meta(ok).vitals.jing == 80
      assert meta(ok).stats.combat_exp == 10_007
      assert meta(ok).stats.potential == 3
      assert cleared_temps?(meta(ok))
    end

    test "第二次浇水：普通成功分支（seed 2）发放五种花之一", %{world: _world} do
      :rand.seed(:exsss, {2, 14, 26})
      c = water_final_conn()
      ok = Miaoyuan.run(c, %{verb: "jiaoshui", room_id: @miaoyuan})
      text = channel_text(ok) <> out_text(ok)

      assert text =~ "从坑里冒了出来。"
      assert text =~ "{npc}把它摘了下来，拿在手里。"
      assert text =~ "通过这次训练，你获得了"
      assert length(char(ok).inventory) == 1
      assert Enum.any?(@flower_ids, &(&1 == hd(char(ok).inventory).item_id))
      assert meta(ok).stats.combat_exp in 10_050..10_059
      assert meta(ok).stats.potential in 20..29
      assert PlayerMeta.mark(meta(ok), "job_zhonghua") == 1
      assert cleared_temps?(meta(ok))
    end

    test "第二次浇水：无名花分支（seed 18）忠实保留未清 temp / 未发物品", %{world: _world} do
      :rand.seed(:exsss, {18, 126, 234})
      c = water_final_conn()
      ok = Miaoyuan.run(c, %{verb: "jiaoshui", room_id: @miaoyuan})

      assert channel_text(ok) =~ "{npc}种出了一朵无名花。"
      assert char(ok).inventory == []
      assert meta(ok).stats.combat_exp in 10_090..10_099
      assert meta(ok).stats.potential in 90..99
      assert meta(ok).temp["peiyu"] == 2
      assert meta(ok).temp["jiaoshui"] == 1
      assert PlayerMeta.mark(meta(ok), "job_zhonghua") == 1
    end

    test "第二次浇水：翡翠兰分支（seed 128）", %{world: _world} do
      :rand.seed(:exsss, {128, 896, 1664})
      c = water_final_conn()
      ok = Miaoyuan.run(c, %{verb: "jiaoshui", room_id: @miaoyuan})

      assert channel_text(ok) =~ "{npc}种出了一朵翡翠兰。"
      assert Enum.any?(char(ok).inventory, &(&1.item_id == "shenlong:hua4"))
      assert meta(ok).stats.combat_exp == 10_500
      assert meta(ok).stats.potential in 100..199
      assert PlayerMeta.mark(meta(ok), "job_zhonghua") == 1
      assert cleared_temps?(meta(ok))
    end
  end
end
