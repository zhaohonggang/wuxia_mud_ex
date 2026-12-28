defmodule Kantele.World.TulongCommentsTest.FakeRoom do
  @moduledoc "房间 state/角色/物品最小替身（room_id → `:global` 进程名）。"
  use GenServer

  def start_link({room_id, state, characters, items}) do
    GenServer.start_link(__MODULE__, {room_id, state, characters, items},
      name: {:global, {Kalevala.World.Room, room_id}}
    )
  end

  @impl true
  def init({room_id, state, characters, items}) do
    {:ok,
     %{
       data: %Kantele.World.Room{id: room_id, state: state},
       private: %{characters: characters, item_instances: items}
     }}
  end

  @doc "替换在场 NPC 快照（供 valid_leave 用例）。"
  def set_characters(room_id, characters) do
    :sys.replace_state({:global, {Kalevala.World.Room, room_id}}, fn state ->
      put_in(state, [:private, :characters], characters)
    end)
  end
end

defmodule Kantele.World.TulongCommentsTest do
  @moduledoc """
  #63 屠龙 `tulong.comments.txt` 迁移回归测试。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kalevala.Event
  alias Kantele.Character.{Combat, PlayerMeta, Stats, TrapEvent, Vitals}
  alias Kantele.World.ItemActionHandlers
  alias Kantele.World.NpcActionHandlers
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Tulong.{Init, Schedule, Vetoes}
  alias Kantele.World.TulongCommentsTest.FakeRoom

  @rooms [
    "tulong:huichang",
    "tulong:huichang_back",
    "tulong:daobian",
    "tulong:haigang",
    "tulong:boat",
    "tulong:boat2",
    "tulong:boat3",
    "tulong:shatan",
    "tulong:road1",
    "tulong:was_damen",
    "tulong:was_dadian",
    "tulong:was_dayuan",
    "tulong:was_houdian",
    "tulong:was_lou2",
    "tulong:was_lou3",
    "tulong:was_lou4",
    "heimuya:road3"
  ]

  setup do
    for id <- @rooms do
      start_supervised!({FakeRoom, {id, %{}, [], []}}, id: String.to_atom("room_" <> id))
    end

    for {id, name, aliases} <- [
          {"tulong:miji", "降龙十八掌秘笈", ["xianglong miji", "book", "miji"]},
          {"tulong:yishu", "武穆遗书", ["wumu yishu", "book", "yishu"]},
          {"tulong:ling1", "圣火令", ["shenghuo ling", "shenghuo", "ling"]},
          {"tulong:zhenjing", "《九阴真经》", ["jiuyin zhenjing", "zhenjing"]},
          {"tulong:tulongdao", "屠龙刀", ["tulong blade", "blade", "dao", "tulong"]},
          {"tulong:yitianjian", "倚天剑", ["yitian sword", "jian", "sword"]},
          {"tulong:ding", "铜鼎", ["ding"]},
          {"tulong:stone", "大石头", ["stone"]},
          {"tulong:duan1", "断刀残片", ["duan1"]},
          {"tulong:duan2", "断剑残片", ["duan2"]}
        ] do
      Kantele.World.Items.put(id, %Kalevala.World.Item{
        id: id,
        name: name,
        meta: %{aliases: aliases},
        callback_module: Kantele.World.Item
      })
    end

    :ok
  end

  # ---- 注册表与 UCL --------------------------------------------------------

  describe "注册表与 UCL" do
    test "UCL 中全部 tulong 房间动作均有 handler" do
      for {room_id, action} <- [
            {"tulong:boat2", "do_break"},
            {"tulong:boat3", "do_jump"},
            {"tulong:haigang", "do_accept"},
            {"tulong:road1", "do_leave"}
          ] do
        assert RoomActionHandlers.registered?(room_id, action), "缺少 #{room_id} #{action}"
      end
    end

    test "四册秘笈与屠龙刀的 UCL actions 已回填" do
      text = File.read!("data/world/tulong.ucl")

      assert Regex.match?(~r/name = "《九阴真经》"/, text)
      assert Regex.match?(~r/items "miji" \{[\s\S]*?verb = "du" handler = "do_du"/, text)
      assert Regex.match?(~r/items "yishu" \{[\s\S]*?verb = "study" handler = "do_du"/, text)
      assert Regex.match?(~r/items "ling1" \{[\s\S]*?verb = "yanjiu" handler = "do_du"/, text)

      assert Regex.match?(
               ~r/items "zhenjing" \{[\s\S]*?verb = "research" handler = "do_du"/,
               text
             )

      assert Regex.match?(~r/verb = "duikan" handler = "do_open_tulongdao"/, text)

      assert {:ok, {Kantele.World.ItemActions.TulongBookDu, :run}} ==
               ItemActionHandlers.lookup("do_du")

      assert {:ok, {Kantele.World.ItemActions.TulongDuikan, :run}} ==
               ItemActionHandlers.lookup("do_open_tulongdao")
    end

    test "NPC 动作注册表覆盖 was_lou4 的 get 与 bi" do
      assert NpcActionHandlers.registered?("tulong:was_lou4", "get")
      assert NpcActionHandlers.registered?("tulong:was_lou4", "bi")
    end
  end

  # ---- 物品研读 ------------------------------------------------------------

  describe "TulongBookDu / do_du" do
    @miji %Kalevala.World.Item{
      id: "tulong:miji",
      name: "降龙十八掌秘笈",
      meta: %{aliases: ["xianglong miji", "book", "miji"]}
    }

    test "miji：忙/战斗/文盲/经验/技能区间门控" do
      assert output(
               Kantele.World.ItemActions.TulongBookDu.run(
                 conn(combat_busy: true),
                 %{trailing: "miji", item: @miji, room_id: "tulong:huichang"}
               )
             ) ==
               "你现在正忙着呢。\n"

      assert output(
               Kantele.World.ItemActions.TulongBookDu.run(
                 conn(combat_fighting: true),
                 %{trailing: "miji", item: @miji, room_id: "tulong:huichang"}
               )
             ) ==
               "你无法在战斗中专心下来研读新知！\n"

      assert output(
               Kantele.World.ItemActions.TulongBookDu.run(conn(skills: %{}), %{
                 trailing: "miji",
                 item: @miji,
                 room_id: "tulong:huichang"
               })
             ) == "你是个文盲，先学点文化(literate)吧。\n"

      assert output(
               Kantele.World.ItemActions.TulongBookDu.run(
                 conn(skills: %{"literate" => 10, "dragon-strike" => 80}, exp: 99_999),
                 %{trailing: "miji", item: @miji, room_id: "tulong:huichang"}
               )
             ) == "你的实战经验不足，无法看懂降龙十八掌秘笈中的内容。\n"

      assert output(
               Kantele.World.ItemActions.TulongBookDu.run(
                 conn(skills: %{"literate" => 10, "dragon-strike" => 250}, exp: 2_000_000),
                 %{trailing: "miji", item: @miji, room_id: "tulong:huichang"}
               )
             ) == "你研读了一会儿，但是发现秘笈中的内容对你而言都太浅了，没有学到任何东西。\n"

      assert output(
               Kantele.World.ItemActions.TulongBookDu.run(
                 conn(skills: %{"literate" => 10, "dragon-strike" => 79}, exp: 200_000),
                 %{trailing: "miji", item: @miji, room_id: "tulong:huichang"}
               )
             ) == "你研读了一会儿，但是发现秘笈中的内容深奥无比，没有学到任何东西。\n"
    end

    test "miji：成功扣气/精并升 dragon-strike" do
      c = conn(skills: %{"literate" => 10, "dragon-strike" => 100}, exp: 200_000)

      result =
        Kantele.World.ItemActions.TulongBookDu.run(c, %{
          trailing: "miji",
          item: @miji,
          room_id: "tulong:huichang"
        })

      assert output(result) == "你仔细研读降龙十八掌秘笈，颇有心得。\n"
      assert current_char(result).meta.vitals.qi == 250
      assert current_char(result).meta.vitals.jing == 50
      assert current_char(result).meta.stats.skills["dragon-strike"] == 103
      assert vision_texts(result) == ["张三正专心地研读降龙十八掌秘笈。\n"]
    end

    test "miji：参数不符返回 :not_handled 放行全局命令" do
      assert :not_handled ==
               Kantele.World.ItemActions.TulongBookDu.run(conn(), %{
                 trailing: "yishu",
                 item: @miji,
                 room_id: "tulong:huichang"
               })
    end

    test "yishu：>299 提示已掌握，成功升 craft-cognize" do
      yishu = %Kalevala.World.Item{
        id: "tulong:yishu",
        name: "武穆遗书",
        meta: %{aliases: ["wumu yishu", "book", "yishu"]}
      }

      assert output(
               Kantele.World.ItemActions.TulongBookDu.run(
                 conn(skills: %{"literate" => 10, "craft-cognize" => 300}, exp: 3_000_000),
                 %{trailing: "yishu", item: yishu, room_id: "tulong:huichang"}
               )
             ) == "你发现对于武穆遗书上的兵法要诣已经了然于胸，完全掌握了。\n"

      result =
        Kantele.World.ItemActions.TulongBookDu.run(
          conn(skills: %{"literate" => 10, "craft-cognize" => 150}, exp: 500_000),
          %{trailing: "book", item: yishu, room_id: "tulong:huichang"}
        )

      assert output(result) == "你仔细研读武穆遗书中兵法，颇有心得。\n"
      assert current_char(result).meta.stats.skills["craft-cognize"] == 153
    end

    test "ling1：梵文 <199 与 shenghuo-ling >49 门控" do
      ling1 = %Kalevala.World.Item{
        id: "tulong:ling1",
        name: "圣火令",
        meta: %{aliases: ["shenghuo ling", "shenghuo", "ling"]}
      }

      assert output(
               Kantele.World.ItemActions.TulongBookDu.run(
                 conn(skills: %{"literate" => 10, "sanscrit" => 198}, exp: 200_000),
                 %{trailing: "ling", item: ling1, room_id: "tulong:huichang"}
               )
             ) == "你的梵文水平太低，无法看懂圣火令里所记载的内容。\n"

      assert output(
               Kantele.World.ItemActions.TulongBookDu.run(
                 conn(
                   skills: %{"literate" => 10, "sanscrit" => 200, "shenghuo-ling" => 50},
                   exp: 200_000
                 ),
                 %{trailing: "shenghuo ling", item: ling1, room_id: "tulong:huichang"}
               )
             ) == "你研读了一会儿，但是发现圣火令上所记载的对你而言都太浅了，没有学到任何东西。\n"

      result =
        Kantele.World.ItemActions.TulongBookDu.run(
          conn(
            skills: %{"literate" => 10, "sanscrit" => 200, "shenghuo-ling" => 20},
            exp: 200_000
          ),
          %{trailing: "ling", item: ling1, room_id: "tulong:huichang"}
        )

      assert output(result) == "你研读圣火令，颇有心得。\n"
      assert current_char(result).meta.stats.skills["shenghuo-ling"] == 23
    end

    test "zhenjing：无参格式提示、技能清单、梵文/经验门与四技能成功" do
      zhenjing = %Kalevala.World.Item{
        id: "tulong:zhenjing",
        name: "《九阴真经》",
        meta: %{aliases: ["jiuyin zhenjing", "zhenjing"]}
      }

      params = %{trailing: "", item: zhenjing, room_id: "tulong:was_lou4"}

      assert output(Kantele.World.ItemActions.TulongBookDu.run(conn(), params)) ==
               "研究九阴真经的指令格式：\nresearch|yanjiu <技能> from <九阴真经>\n"

      vitals = %Vitals{qi: 300, max_qi: 300, jing: 200, max_jing: 200, water: 0}

      c = conn(skills: %{"literate" => 10, "sanscrit" => 198}, exp: 600_000, vitals: vitals)

      assert output(
               Kantele.World.ItemActions.TulongBookDu.run(c, %{
                 params
                 | trailing: "jiuyin-baiguzhao from zhenjing"
               })
             ) == "你的梵文水平太低，无法看懂真经里所记载的内容。\n"

      c = conn(skills: %{"literate" => 10, "sanscrit" => 200}, exp: 499_999, vitals: vitals)

      assert output(
               Kantele.World.ItemActions.TulongBookDu.run(c, %{
                 params
                 | trailing: "yijin-duangu from zhenjing"
               })
             ) == "你的实战经验不足，再怎么读也没用。\n"

      c =
        conn(
          skills: %{"literate" => 10, "sanscrit" => 200, "cuixin-zhang" => 100},
          exp: 600_000,
          int: 20,
          vitals: vitals
        )

      result =
        Kantele.World.ItemActions.TulongBookDu.run(c, %{
          params
          | trailing: "cuixin-zhang from jiuyin zhenjing"
        })

      assert output(result) == "你仔细研读九阴真经，对真经里所记载的催心掌颇有心得。\n"
      assert current_char(result).meta.stats.skills["cuixin-zhang"] == 106
      assert current_char(result).meta.vitals.qi == 200
      assert current_char(result).meta.vitals.jing == 100
    end
  end

  # ---- 屠龙刀对砍 ----------------------------------------------------------

  describe "TulongDuikan / duikan" do
    defp blades_inventory do
      [
        %Kalevala.World.Item.Instance{id: "inst_tulongdao", item_id: "tulong:tulongdao"},
        %Kalevala.World.Item.Instance{id: "inst_yitianjian", item_id: "tulong:yitianjian"}
      ]
    end

    test "参数不符 / 无倚天剑 → 你要砍什么？" do
      assert output(
               Kantele.World.ItemActions.TulongDuikan.run(
                 conn(inventory: blades_inventory(), room: "tulong:huichang"),
                 %{trailing: "blade", room_id: "tulong:huichang"}
               )
             ) == "你要砍什么？\n"
    end

    test "jiali <= 160 → 火星文案，不销毁刀剑" do
      c = conn(inventory: blades_inventory(), room: "tulong:huichang", jiali: 160)

      result =
        Kantele.World.ItemActions.TulongDuikan.run(c, %{
          trailing: "yitian sword",
          room_id: "tulong:huichang"
        })

      assert output(result) ==
               "\n你提起屠龙刀对准倚天剑用力的砍了下去！\n\n只听“镪”的一声脆响，飞溅出几点火星。\n"

      assert length(current_char(result).inventory) == 2
    end

    test "jiali > 160 → 刀剑齐断、发五件秘籍并销毁双兵" do
      c = conn(inventory: blades_inventory(), room: "tulong:huichang", jiali: 161)

      result =
        Kantele.World.ItemActions.TulongDuikan.run(c, %{
          trailing: "yitian sword",
          room_id: "tulong:huichang"
        })

      assert Enum.any?(vision_texts(result), &String.contains?(&1, "只听一声闷响"))
      inv = current_char(result).inventory
      assert length(inv) == 5

      assert Enum.map(inv, & &1.item_id) |> Enum.sort() ==
               ~w(tulong:duan1 tulong:duan2 tulong:miji tulong:yishu tulong:zhenjing)
    end
  end

  # ---- 房间动作 ------------------------------------------------------------

  describe "房间动作" do
    test "boat3 do_jump：无参 / 忙 / deck 跳沙滩" do
      mod = Kantele.World.RoomActions.Tulong.Boat3.Jump

      assert output(mod.run(conn(room: "tulong:boat3"), %{trailing: "", room_id: "tulong:boat3"})) ==
               "你要往哪里跳？\n"

      assert output(
               mod.run(conn(room: "tulong:boat3", combat_busy: true), %{
                 trailing: "deck",
                 room_id: "tulong:boat3"
               })
             ) == "你的动作还没有完成，不能移动。\n"

      result = mod.run(conn(room: "tulong:boat3"), %{trailing: "deck", room_id: "tulong:boat3"})
      assert current_char(result).room_id == "tulong:shatan"

      assert vision_texts(result) == [
               "张三轻轻一跃，从大船的甲板上跳了下来。\n",
               "张三跳下了船，从远处的海边走了过来。\n"
             ]
    end

    test "haigang do_accept：未受邀 / 已有人参加 / 正常上船" do
      mod = Kantele.World.RoomActions.Tulong.Haigang.Accept

      assert output(mod.run(conn(room: "tulong:haigang"), %{room_id: "tulong:haigang"})) ==
               "什么？\n"

      Room.put_state_by_id("tulong:daobian", "bai_go", 1)

      c = conn(room: "tulong:haigang", temp: %{"to_wang" => 1})

      assert output(mod.run(c, %{room_id: "tulong:haigang"})) ==
               "真是可惜，已经有人比你早一步参加了。\n"

      Room.put_state_by_id("tulong:daobian", "bai_go", nil)
      result = mod.run(c, %{room_id: "tulong:haigang"})

      assert output(result) == "你决定去参加扬刀立威大会。\n\n"
      assert Room.get_state_by_id("tulong:daobian", "bai_go") == 1
      assert current_char(result).meta.combat.busy == 15
      assert current_char(result).meta.temp == %{}
    end

    test "road1 do_leave：want_leave 时送 heimuya:road3" do
      mod = Kantele.World.RoomActions.Tulong.Road1.Leave

      assert current_char(mod.run(conn(room: "tulong:road1"), %{room_id: "tulong:road1"})).room_id ==
               "tulong:road1"

      result =
        mod.run(conn(room: "tulong:road1", temp: %{"want_leave" => 1}), %{
          room_id: "tulong:road1"
        })

      assert output(result) == "你决定离开万安寺。\n"
      assert current_char(result).room_id == "heimuya:road3"
    end
  end

  # ---- valid_leave ---------------------------------------------------------

  describe "valid_leave vetoes" do
    test "daobian：未砸船禁 east；砸船后白龟寿拦路并广播" do
      mover = conn().character

      assert Vetoes.check(%{id: "tulong:daobian"}, %{}, mover, "east") ==
               {:deny, "一进了会场就是生死之斗，还是先砸了他们的船(break boat)以防不测。\n"}

      assert Vetoes.check(%{id: "tulong:daobian"}, %{}, mover, "south") == :allow

      FakeRoom.set_characters("tulong:daobian", [npc("白龟寿", ["bai guishou"])])

      dao_mover = %{mover | meta: PlayerMeta.put_temp(mover.meta, "dao", 1)}

      assert {:deny, "向东的路被白龟寿拦住了。\n", effects: effects} =
               Vetoes.check(%{id: "tulong:daobian"}, %{}, dao_mover, "east")

      assert {:vision, "白龟寿喝道：{npc}，去死吧！\n"} in effects
      assert {:npc_kill, "bai guishou"} in effects
      assert {:npc_kill, "jiao zhong 4"} in effects
    end

    test "万安寺四层金刚按方向拦路" do
      cases = [
        {"tulong:was_dadian", "bo seng", "north", "钹僧齐声喝道：哪里走？滚下来！\n"},
        {"tulong:was_dadian", "bo seng", "south", "钹僧齐声喝道：哪里逃？纳命来！\n"},
        {"tulong:was_houdian", "dao seng", "up", "刀僧齐声喝道：哪里走？滚下来！\n"},
        {"tulong:was_houdian", "dao seng", "south", "刀僧齐声喝道：哪里逃？纳命来！\n"},
        {"tulong:was_lou2", "zhang seng", "up", "杖僧齐声喝道：哪里走？滚下来！\n"},
        {"tulong:was_lou2", "zhang seng", "down", "杖僧齐声喝道：哪里逃？纳命来！\n"},
        {"tulong:was_lou3", "jian seng", "up", "剑僧齐声喝道：哪里走？滚下来！\n"},
        {"tulong:was_lou3", "jian seng", "down", "剑僧齐声喝道：哪里逃？纳命来！\n"}
      ]

      mover = conn().character

      for {room_id, alias_, dir, msg} <- cases do
        FakeRoom.set_characters(room_id, [npc("守卫", [alias_])])
        assert Vetoes.check(%{id: room_id}, %{}, mover, dir) == {:deny, msg}
        assert Vetoes.check(%{id: room_id}, %{}, mover, "other") == :allow
      end
    end

    test "was_damen / was_dayuan：守卫开战并拦路" do
      mover = conn().character
      FakeRoom.set_characters("tulong:was_damen", [npc("千夫长", ["qianfu zhang"])])

      assert {:deny, "大门被蒙古兵挡住了。\n", effects: effects} =
               Vetoes.check(%{id: "tulong:was_damen"}, %{}, mover, "in")

      assert {:npc_kill, "guan bing 4"} in effects

      FakeRoom.set_characters("tulong:was_dayuan", [npc("赵一伤", ["zhao yishang"])])

      assert {:deny, "向北的路被神箭八雄拦住了。\n", effects: effects} =
               Vetoes.check(%{id: "tulong:was_dayuan"}, %{}, mover, "north")

      assert {:npc_kill, "wang bashuai"} in effects
      assert Vetoes.check(%{id: "tulong:was_dayuan"}, %{}, mover, "east") == :allow
    end

    test "npc_kill 副作用由房间 movement_request 转成 combat/attack 事件" do
      c = conn(pid: self())
      npc_char = Map.put(npc("千夫长", ["qianfu zhang"]), :pid, self())
      FakeRoom.set_characters("tulong:was_damen", [npc_char])
      room = %Room{id: "tulong:was_damen"}
      room_exit = %{exit_name: "in", end_room_id: "tulong:was_dadian"}

      event = %Event{
        topic: "characters/move",
        from_pid: self(),
        data: %{exit_name: "in", character: c.character}
      }

      assert {:abort, _event, {:veto_text, msg, effects}} =
               Kalevala.World.Room.Callbacks.movement_request(
                 room,
                 %{characters: [npc_char]},
                 event,
                 room_exit
               )

      assert msg == "大门被蒙古兵挡住了。\n"
      assert {:vision, "千夫长喝道：乱党贼子，敢在这里撒野？去死吧！\n"} in effects
      refute Enum.any?(effects, &match?({:npc_kill, _}, &1))

      assert_received %Event{
                        topic: "combat/attack",
                        from_pid: pid,
                        data: %{name: "张三", type: "kill"}
                      }
                      when pid == self()
    end
  end

  # ---- 房间 init -----------------------------------------------------------

  describe "Tulong.Init" do
    test "huichang：铜鼎中播种屠龙刀并置 dao_in_ding" do
      ding = %Kalevala.World.Item.Instance{
        id: "inst_ding",
        item_id: "tulong:ding",
        meta: %{}
      }

      :sys.replace_state({:global, {Kalevala.World.Room, "tulong:huichang"}}, fn state ->
        put_in(state, [:private, :item_instances], [ding])
      end)

      result = Init.on_enter(conn(room: "tulong:huichang"), "tulong:huichang")
      assert Room.get_state_by_id("tulong:huichang", "dao_in_ding") == 1
      assert vision_texts(result) == ["\n常金鹏哈哈一笑，手一挥，将那屠龙宝刀掷进了烈焰冲天的大铁鼎中。\n\n"]

      [updated_ding] = Room.item_instances_by_id("tulong:huichang")

      assert Enum.map(Kantele.World.Container.contents(updated_ding), & &1.item_id) ==
               ["tulong:tulongdao"]

      # 重复进房不重播
      assert Init.on_enter(conn(room: "tulong:huichang"), "tulong:huichang") ==
               conn(room: "tulong:huichang")
    end

    test "haigang：门槛满足时发邀请并置 to_wang" do
      Room.put_state_by_id("tulong:huichang", "dao_in_ding", 1)
      stats = conn(exp: 1_000_001).character.meta.stats
      stats = %{stats | weiwang: 100_001}

      c = conn(room: "tulong:haigang")
      char = %{c.character | meta: %{c.character.meta | stats: stats}}
      c = %{c | character: char}

      result = Init.on_enter(c, "tulong:haigang")

      assert output(result) ==
               "\n只见岸边上泊满了海船，所有的海船全部标记着天鹰教的标志。\n" <>
                 "\n白龟寿对你说道：此次我天鹰教得到了屠龙宝刀，这位武林同道可愿意参加扬刀立威大会，选出此刀该为何人所有？\n" <>
                 "\n你愿意参加(accept)王盘山岛扬刀立威大会吗？\n"

      assert current_char(result).meta.temp["to_wang"] == 1
    end

    test "road1 init：播夜深文案并置 want_leave" do
      result = Init.on_enter(conn(room: "tulong:road1"), "tulong:road1")
      assert current_char(result).meta.temp["want_leave"] == 1
      assert vision_texts(result) == ["夜已经深了，翻过南边的小高岗可以由小路返回京城。\n"]
    end

    test "was_damen init：携倚天剑且 parry<400 时 1 拍后广播韦一笑夺剑" do
      sword = %Kalevala.World.Item.Instance{id: "inst_sword", item_id: "tulong:yitianjian"}

      c =
        conn(room: "tulong:was_damen", inventory: [sword], skills: %{"parry" => 399}, pid: self())

      Init.on_enter(c, "tulong:was_damen")

      assert_receive %Event{topic: "trap/effect", data: %{effects: effects}}, 2_000
      assert {:vision, vision} = hd(effects)
      assert String.starts_with?(vision, "\n只听一声诡异的长笑")
      assert {:delete_item, "yitian sword"} in effects

      assert Enum.any?(effects, fn
               {:text, text} -> String.starts_with?(text, "韦一笑长啸一声")
               _ -> false
             end)
    end
  end

  # ---- TrapEvent 新增 effect ----------------------------------------------

  describe "TrapEvent 新增 effect" do
    test "text_if_in / delete_item / give_item / consume_container_item / grant_once / :score" do
      sword = %Kalevala.World.Item.Instance{id: "inst_sword", item_id: "tulong:yitianjian"}

      ding = %Kalevala.World.Item.Instance{
        id: "inst_ding",
        item_id: "tulong:ding",
        meta: %{
          "contents" => [
            %Kalevala.World.Item.Instance{id: "inst_blade", item_id: "tulong:tulongdao"}
          ]
        }
      }

      :sys.replace_state({:global, {Kalevala.World.Room, "tulong:huichang"}}, fn state ->
        put_in(state, [:private, :item_instances], [ding])
      end)

      c = conn(room: "tulong:huichang", inventory: [sword])

      effects = [
        {:text_if_in, "tulong:huichang", "仍在房间"},
        {:text_if_in, "tulong:other", "不该出现"},
        {:delete_item, "yitian sword"},
        {:consume_container_item, "tulong:huichang", "tulong:ding", "tulong:tulongdao"},
        {:give_item, "tulong:zhenjing"},
        {:grant_once, "guan/王盘扬刀威名扬", [{:add, :score, 5_000}]}
      ]

      result = TrapEvent.run(c, %{data: %{effects: effects}})
      assert output(result) == "仍在房间"
      assert Enum.map(current_char(result).inventory, & &1.item_id) == ["tulong:zhenjing"]
      assert current_char(result).meta.stats.score == 5_000
      assert current_char(result).meta.marks["guan/王盘扬刀威名扬"] == 1

      [updated_ding] = Room.item_instances_by_id("tulong:huichang")
      assert Kantele.World.Container.contents(updated_ding) == []
    end
  end

  # ---- NPC ----------------------------------------------------------------

  describe "NPC 动作与 init" do
    test "赵敏 do_get：get <x> from shelf 播两句并拦截" do
      mod = Kantele.World.NpcActions.TulongZhaoGet

      assert :not_handled ==
               mod.run(conn(), %{
                 verb: "get",
                 trailing: "book from ding",
                 room_id: "tulong:was_lou4"
               })

      result =
        mod.run(conn(room: "tulong:was_lou4"), %{
          verb: "get",
          trailing: "yitian sword from shelf",
          room_id: "tulong:was_lou4"
        })

      assert vision_texts(result) == [
               "\n赵敏喝道：无耻贼子，休得无理！\n",
               "\n赵敏轻声哼了声，道：要想得到倚天剑也可以，但是首先得比赢(bi)我的手下！\n"
             ]
    end

    test "蒙古官兵 killer 条件入房开战" do
      conds = %{"killer" => %{"duration" => 100}}
      c = %{conn() | session: %{"conditions" => conds}}

      Kantele.World.NpcInit.Quanzhen.init(
        %{id: "tulong:bing1", name: "蒙古官兵", pid: self()},
        %{id: "player:tulong_test"},
        c
      )

      assert_receive %Event{topic: "npc/call-out"} = ev, 2_000
      assert ev.data.module == Kantele.World.NpcInit.Quanzhen
      assert ev.data.function == :kill_ob
    end

    test "Schedule.send_effects 向 pid 投递 trap/effect" do
      Schedule.send_effects(self(), [{:text, "hi"}], 0)
      assert_receive %Event{topic: "trap/effect", data: %{effects: [{:text, "hi"}]}}, 2_000
    end
  end

  # ---- helpers -------------------------------------------------------------

  defp npc(name, aliases) do
    %{
      id: "npc:#{name}",
      name: name,
      meta: %{aliases: aliases}
    }
  end

  defp conn(opts \\ []) do
    stats = %Stats{
      str: 20,
      con: 20,
      per: 20,
      dex: 20,
      int: Keyword.get(opts, :int, 20),
      skills: Keyword.get(opts, :skills, %{"literate" => 10}),
      mapped: %{"force" => "hunyuan-yiqi"},
      combat_exp: Keyword.get(opts, :exp, 0),
      jiali: Keyword.get(opts, :jiali, 0),
      score: Keyword.get(opts, :score, 0)
    }

    vitals =
      Keyword.get(opts, :vitals, %Vitals{qi: 300, max_qi: 300, jing: 100, max_jing: 100, water: 0})

    combat =
      cond do
        Keyword.get(opts, :combat_busy, false) -> %Combat{busy: 2}
        Keyword.get(opts, :combat_fighting, false) -> %Combat{enemies: [%{id: "npc:1"}]}
        true -> %Combat{}
      end

    meta = %PlayerMeta{
      temp: Keyword.get(opts, :temp, %{}),
      vitals: vitals,
      stats: stats,
      env: %{"gender" => "男性", "age" => 30},
      combat: combat
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:tulong_test",
        pid: Keyword.get(opts, :pid, nil),
        name: "张三",
        room_id: Keyword.get(opts, :room, "tulong:huichang"),
        meta: meta,
        inventory: Keyword.get(opts, :inventory, [])
      },
      private: %Private{channel_changes: []},
      output: []
    }
  end

  defp current_char(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current_char(%{character: c}), do: c

  defp output(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  # Conn.publish_message 把新条目前置，Foreman.Channel 消费前 reverse；
  # 因此按 Enum.reverse 还原 LPC message_vision 的播报先后顺序。
  defp vision_texts(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.flat_map(fn
      {:publish, _chan, %Event{data: %Event.Message{text: text}}, _opts, _err} -> [text]
      {:publish, _chan, %{data: %{data: text}}, _opts, _err} -> [text]
      _ -> []
    end)
  end
end
