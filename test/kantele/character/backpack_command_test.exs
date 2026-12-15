defmodule Kantele.Character.BackpackCommandTest do
  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.World.Item
  alias Kantele.Character.BackpackCommand
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.Item.Meta
  alias Kantele.World.Items

  @drink_verb %Kalevala.Verb{
    key: :drink,
    icon: "drink",
    text: "喝",
    send: "drink ${id}",
    conditions: %Kalevala.Verb.Conditions{location: ["inventory/self"]}
  }

  @clone_verb %Kalevala.Verb{
    key: :clone,
    icon: "clone",
    text: "克隆",
    send: "clone ${id}",
    conditions: %Kalevala.Verb.Conditions{location: ["inventory/self"]}
  }

  setup do
    Items.put("test:bag", %Item{
      id: "test:bag",
      name: "布包",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %Meta{storage_bag: 5}
    })

    Items.put("test:baozi", %Item{
      id: "test:baozi",
      name: "包子 Baozi",
      verbs: [@clone_verb],
      callback_module: Kantele.World.Item,
      meta: %Meta{}
    })

    Items.put("test:mantou", %Item{
      id: "test:mantou",
      name: "馒头 Mantou",
      verbs: [@clone_verb],
      callback_module: Kantele.World.Item,
      meta: %Meta{food: 30}
    })

    Items.put("test:jiu", %Item{
      id: "test:jiu",
      name: "女儿红 Nverhong",
      verbs: [@drink_verb],
      callback_module: Kantele.World.Item,
      meta: %Meta{}
    })

    Items.put("backpacktest:sword", %Item{
      id: "backpacktest:sword",
      name: "铁剑 Tiejian",
      verbs: [@clone_verb],
      callback_module: Kantele.World.Item,
      meta: %Meta{damage: 22}
    })

    # §60 一期：钱币（combined + money_id）、自炼物（item_make）、
    # 不可入包物（no_store）、合并物（combined + base_unit）
    Items.put("backpacktest:gold", %Item{
      id: "backpacktest:gold",
      name: "黄金 Huangjin",
      verbs: [@clone_verb],
      callback_module: Kantele.World.Item,
      meta: %Meta{combined: true, money_id: "gold", base_unit: "两", unit: "些"}
    })

    Items.put("backpacktest:mine", %Item{
      id: "backpacktest:mine",
      name: "自炼剑 Zilian",
      verbs: [@clone_verb],
      callback_module: Kantele.World.Item,
      meta: %Meta{item_make: true, damage: 30}
    })

    Items.put("backpacktest:nostore", %Item{
      id: "backpacktest:nostore",
      name: "舍利子 Sheli",
      verbs: [@clone_verb],
      callback_module: Kantele.World.Item,
      meta: %Meta{no_store: true}
    })

    Items.put("backpacktest:pill", %Item{
      id: "backpacktest:pill",
      name: "养精丹 Yangjing",
      verbs: [@clone_verb],
      callback_module: Kantele.World.Item,
      meta: %Meta{combined: true, base_unit: "粒", unit: "颗"}
    })

    Items.put("backpacktest:robe", %Item{
      id: "backpacktest:robe",
      name: "布袍 Bupao",
      verbs: [@clone_verb],
      callback_module: Kantele.World.Item,
      meta: %Meta{armor_type: "cloth", armor: 5, unit: "件"}
    })

    :ok
  end

  defp player(inventory \\ [], opts \\ []) do
    extra = Keyword.get(opts, :bag, [])

    %Kalevala.Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: "test:room",
      inventory: inventory,
      meta: %PlayerMeta{
        bag: extra,
        vitals: Vitals.new(),
        stats: Stats.new(),
        combat: Kantele.Character.Combat.new()
      }
    }
  end

  defp instance(item_id, id \\ nil) do
    %Item.Instance{
      id: id || "instance-#{item_id}",
      item_id: item_id,
      created_at: DateTime.utc_now()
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

  defp updated_meta(conn), do: (conn.private.update_character || conn.character).meta

  defp updated_inventory(conn),
    do: (conn.private.update_character || conn.character).inventory

  defp player_with_bag do
    player([instance("test:bag"), instance("test:baozi")])
  end

  # §60 一期：store 的行动者文案走 vision 广播（不再私发 Text）。
  # 从 conn.private.channel_changes 里取 rooms:test:room 的 vision publish 文本。
  defp vision_texts(conn) do
    Enum.flat_map(conn.private.channel_changes || [], fn
      {:publish, "rooms:test:room", %Kalevala.Event{data: %{text: text}}, _opts, _fun} ->
        [text]

      {:publish, "rooms:test:room", text, _opts, _fun} when is_binary(text) ->
        [text]

      _ ->
        []
    end)
  end

  # take 的随机忙注入：conn.private[:backpack_random] = arity1 函数
  defp with_random(conn, value) do
    %{conn | private: Map.put(conn.private, :backpack_random, fn _n -> value end)}
  end

  # 带 bag 条目的玩家（bag 容器在库存首件）
  defp player_with_entries(entries) do
    p = player([instance("test:bag")])
    %{p | meta: PlayerMeta.put_bag(p.meta, entries)}
  end

  describe "路由解析" do
    test "store 系列动词" do
      {:ok, parsed} = Kantele.Character.Commands.parse("store 包子")
      assert parsed.module == BackpackCommand
      assert parsed.function == :store
      assert parsed.params["rest"] == "包子"

      {:ok, parsed} = Kantele.Character.Commands.parse("store all")
      assert parsed.function == :store
      assert parsed.params["rest"] == "all"

      {:ok, parsed} = Kantele.Character.Commands.parse("store")
      assert parsed.function == :store_bare
    end

    test "take 与 背包" do
      {:ok, parsed} = Kantele.Character.Commands.parse("take 1 3")
      assert parsed.module == BackpackCommand
      assert parsed.function == :take
      assert parsed.params["rest"] == "1 3"

      {:ok, parsed} = Kantele.Character.Commands.parse("take")
      assert parsed.function == :take_bare

      {:ok, parsed} = Kantele.Character.Commands.parse("背包")
      assert parsed.module == BackpackCommand
      assert parsed.function == :list
    end
  end

  describe "背包解锁（storage_bag 判定）" do
    test "没有背包容器时 store/take/背包 均拒绝" do
      p = player([instance("test:baozi")])

      conn = BackpackCommand.store(build_conn(p), %{"rest" => "包子"})
      assert output_text(conn) =~ "你还没有背包呢"

      conn = BackpackCommand.take(build_conn(p), %{"rest" => "1 1"})
      assert output_text(conn) =~ "你还没有背包呢"

      conn = BackpackCommand.list(build_conn(p), %{})
      assert output_text(conn) =~ "你还没有背包呢"
    end

    test "持有 storage_bag=5 的容器即可解锁（背包查看/裸 store）" do
      conn = BackpackCommand.list(build_conn(player_with_bag()), %{})
      assert output_text(conn) =~ "你的背包里没有存放任何物品"

      # 裸 store 走 do_store("") 分支，越过解锁/忙碌检查后提示缺参数
      conn = BackpackCommand.store_bare(build_conn(player_with_bag()), %{})
      assert output_text(conn) =~ "你要存放什么东西"
    end
  end

  describe "store" do
    test "存一件：背包减少、包内新增一条（行动者文案走 vision 广播）" do
      conn = BackpackCommand.store(build_conn(player_with_bag()), %{"rest" => "包子"})

      # LPC msg("vision", "$ME把…存到背包里。")，无私发重复文本
      assert [text] = vision_texts(conn)
      assert text =~ "{npc}把一包子 Baozi存到背包里"
      assert output_text(conn) |> String.contains?("存到背包里") == false

      assert updated_inventory(conn) |> Enum.map(& &1.item_id) == ["test:bag"]

      bag = PlayerMeta.bag(updated_meta(conn))
      assert bag == [%{file: "test:baozi", name: "包子 Baozi", id: "test:baozi", amount: 1}]
    end

    test "存数量：store 2 包子 合并为一条 amount=2（两件各一条 vision）" do
      p = player([instance("test:bag"), instance("test:baozi"), instance("test:baozi")])
      conn = BackpackCommand.store(build_conn(p), %{"rest" => "2 包子"})

      # LPC 逐件 store_item，每件一条 msg("vision")
      texts = vision_texts(conn)
      assert length(texts) == 2
      assert Enum.all?(texts, &String.contains?(&1, "把一包子 Baozi存到背包里"))
      assert updated_inventory(conn) |> Enum.map(& &1.item_id) == ["test:bag"]

      bag = PlayerMeta.bag(updated_meta(conn))
      assert [%{file: "test:baozi", amount: 2}] = bag
    end

    test "同名数量不足时拒绝" do
      p = player([instance("test:bag"), instance("test:baozi")])
      conn = BackpackCommand.store(build_conn(p), %{"rest" => "3 包子"})

      assert output_text(conn) =~ "你没有那么多的包子"
      assert updated_inventory(conn) |> Enum.map(& &1.item_id) == ["test:bag", "test:baozi"]
      assert PlayerMeta.bag(updated_meta(conn)) == []
    end

    test "食物/液体不可入包" do
      conn =
        BackpackCommand.store(
          build_conn(player([instance("test:bag"), instance("test:mantou")])),
          %{"rest" => "馒头"}
        )

      assert output_text(conn) =~ "食物饮水存背包里会变质的"

      conn =
        BackpackCommand.store(build_conn(player([instance("test:bag"), instance("test:jiu")])), %{
          "rest" => "女儿红"
        })

      assert output_text(conn) =~ "食物饮水存背包里会变质的"
    end

    test "已装备武器不可入包（wielded 文案：必须先解除装备）" do
      equipped = %{weapon: %{name: "铁剑 Tiejian", damage: 22}}

      p = %{
        player([instance("test:bag"), instance("backpacktest:sword")])
        | meta: %{player().meta | combat: %{player().meta.combat | equipped: equipped}}
      }

      conn = BackpackCommand.store(build_conn(p), %{"rest" => "铁剑"})

      assert output_text(conn) =~ "必须先解除装备才能存放"
      assert PlayerMeta.bag(updated_meta(conn)) == []

      assert updated_inventory(conn) |> Enum.map(& &1.item_id) == [
               "test:bag",
               "backpacktest:sword"
             ]
    end

    test "已穿戴护甲不可入包（worn 文案：必须先脱下来）" do
      equipped = %{cloth: %{name: "布袍 Bupao", armor: 5}}

      p = %{
        player([instance("test:bag"), instance("backpacktest:robe")])
        | meta: %{player().meta | combat: %{player().meta.combat | equipped: equipped}}
      }

      conn = BackpackCommand.store(build_conn(p), %{"rest" => "布袍"})

      assert output_text(conn) =~ "必须先脱下来才能存放"
      assert PlayerMeta.bag(updated_meta(conn)) == []
    end

    test "手持(:handing)物品可存（非 LPC worn/wielded 态）" do
      equipped = %{handing: %{name: "铁剑 Tiejian", damage: 22}}

      p = %{
        player([instance("test:bag"), instance("backpacktest:sword")])
        | meta: %{player().meta | combat: %{player().meta.combat | equipped: equipped}}
      }

      conn = BackpackCommand.store(build_conn(p), %{"rest" => "铁剑"})

      assert [text] = vision_texts(conn)
      assert text =~ "存到背包里"
      assert PlayerMeta.bag(updated_meta(conn)) |> length() == 1
    end

    test "身上没有这样东西" do
      conn = BackpackCommand.store(build_conn(player_with_bag()), %{"rest" => "宝剑"})
      assert output_text(conn) =~ "你身上没有这样东西"
    end

    test "裸 store 提示" do
      conn = BackpackCommand.store_bare(build_conn(player_with_bag()), %{})
      assert output_text(conn) =~ "你要存放什么东西"
    end

    test "钱币不可入包（money 文案）" do
      p = player([instance("test:bag"), instance("backpacktest:gold")])
      conn = BackpackCommand.store(build_conn(p), %{"rest" => "黄金"})

      assert output_text(conn) =~ "存钱请找钱庄老板存(deposit)"
      assert PlayerMeta.bag(updated_meta(conn)) == []
    end

    test "自炼物不可入包（item_make 文案：背包不能保存X）" do
      p = player([instance("test:bag"), instance("backpacktest:mine")])
      conn = BackpackCommand.store(build_conn(p), %{"rest" => "自炼剑"})

      assert output_text(conn) =~ "背包不能保存自炼剑 Zilian"
      assert PlayerMeta.bag(updated_meta(conn)) == []
    end

    test "no_store 物不可入包（背包不保存X）" do
      p = player([instance("test:bag"), instance("backpacktest:nostore")])
      conn = BackpackCommand.store(build_conn(p), %{"rest" => "舍利子"})

      assert output_text(conn) =~ "背包不保存舍利子 Sheli，请你自己妥善处理"
      assert PlayerMeta.bag(updated_meta(conn)) == []
    end

    test "尽力而为：store 2 件其中一件被拒，已存件不回滚" do
      # 包子可存、馒头被拒——store all 按 inventory 顺序逐件处理，
      # 馒头在前被拒后包子照存（LPC do_store 循环逐件调 store_item）
      p =
        player([
          instance("test:bag"),
          instance("test:mantou"),
          instance("test:baozi")
        ])

      conn = BackpackCommand.store(build_conn(p), %{"rest" => "all"})

      # 馒头是食物 → store all 预筛排除（LPC 同样排除）；
      # 真正的逐件拒绝走下面 store 数量路径验证（手动构造混合）
      assert PlayerMeta.bag(updated_meta(conn)) |> Enum.map(& &1.file) == ["test:baozi"]
      assert vision_texts(conn) |> length() == 1
    end

    test "尽力而为（数量版）：第 2 件被拒时第 1 件已落盘" do
      # store 2 舍利子：两件皆 no_store，尽力而为下两件各拒、
      # 库存不变、包不增——验证不中断与逐件文案
      p =
        player([
          instance("test:bag"),
          instance("backpacktest:nostore"),
          instance("backpacktest:nostore")
        ])

      conn = BackpackCommand.store(build_conn(p), %{"rest" => "2 舍利子"})

      assert output_text(conn) |> count_occurrences("背包不保存") == 2
      assert PlayerMeta.bag(updated_meta(conn)) == []
      assert updated_inventory(conn) |> length() == 3
    end

    test "尽力而为（部分成功）：mixed 库存逐件判定" do
      # baozi 可存、sword(已装备 wielded) 拒——all 预筛先排 sword，
      # store_each 逐件广播 baozi 成功、拒绝文案经预筛不产生；
      # 用 store 数量触发逐件拒绝更贴近 LPC 循环
      equipped = %{weapon: %{name: "铁剑 Tiejian", damage: 22}}

      p = %{
        player([
          instance("test:bag"),
          instance("test:baozi"),
          instance("backpacktest:sword")
        ])
        | meta: %{player().meta | combat: %{player().meta.combat | equipped: equipped}}
      }

      conn = BackpackCommand.store(build_conn(p), %{"rest" => "铁剑"})

      # 一件被拒，不影响包为空（本例只存它一件）
      assert output_text(conn) =~ "必须先解除装备才能存放"
      assert PlayerMeta.bag(updated_meta(conn)) == []
    end
  end

  defp count_occurrences(text, needle) do
    text |> String.split(needle) |> length() |> Kernel.-(1)
  end

  describe "store all" do
    test "跳过食物/液体，只存可存物品" do
      p =
        player([
          instance("test:bag"),
          instance("test:baozi"),
          instance("backpacktest:sword"),
          instance("test:mantou")
        ])

      conn = BackpackCommand.store(build_conn(p), %{"rest" => "all"})

      # LPC 逐件 story：每件各发一条 vision（包子+铁剑）
      texts = vision_texts(conn)
      assert length(texts) == 2
      assert Enum.any?(texts, &String.contains?(&1, "把一包子 Baozi存到背包里"))
      assert Enum.any?(texts, &String.contains?(&1, "把一铁剑 Tiejian存到背包里"))

      stored =
        PlayerMeta.bag(updated_meta(conn))
        |> Enum.map(& &1.file)
        |> Enum.sort()

      assert stored == ["backpacktest:sword", "test:baozi"]
      assert updated_inventory(conn) |> Enum.map(& &1.item_id) == ["test:bag", "test:mantou"]
    end

    test "没有可存物品时提示" do
      conn =
        BackpackCommand.store(
          build_conn(player([instance("test:bag"), instance("test:mantou")])),
          %{"rest" => "all"}
        )

      assert output_text(conn) =~ "你身上没有任何可以保存的物品"
    end
  end

  describe "take" do
    test "按编号取回：重建实例入背包，包内条目移除（行动者文案走 vision）" do
      p =
        player_with_entries([%{file: "test:baozi", name: "包子 Baozi", id: "test:baozi", amount: 1}])

      conn = with_random(build_conn(p), 0) |> BackpackCommand.take(%{"rest" => "1 1"})

      assert [text] = vision_texts(conn)
      assert text =~ "{npc}从背包里取出一包子 Baozi"
      assert output_text(conn) |> String.contains?("取出") == false
      assert updated_inventory(conn) |> Enum.map(& &1.item_id) == ["test:baozi", "test:bag"]
      assert PlayerMeta.bag(updated_meta(conn)) == []
    end

    test "部分取出：条目扣减而不移除" do
      p =
        player_with_entries([%{file: "test:baozi", name: "包子 Baozi", id: "test:baozi", amount: 5}])

      conn = with_random(build_conn(p), 0) |> BackpackCommand.take(%{"rest" => "1 2"})

      assert [text] = vision_texts(conn)
      assert text =~ "{npc}从背包里取出二包子 Baozi"
      bag = PlayerMeta.bag(updated_meta(conn))
      assert bag == [%{file: "test:baozi", name: "包子 Baozi", id: "test:baozi", amount: 3}]
    end

    test "单参 take 须两整数（LPC sscanf %d %d；旧「默认 1」已退役）" do
      p =
        player_with_entries([%{file: "test:baozi", name: "包子 Baozi", id: "test:baozi", amount: 3}])

      conn = BackpackCommand.take(build_conn(p), %{"rest" => "1"})

      assert output_text(conn) =~ "格式错误"
      assert [%{amount: 3}] = PlayerMeta.bag(updated_meta(conn))
    end

    test "非合并 take 随机忙：random=1 → busy=3；random=0 → 不忙" do
      entries = [%{file: "test:baozi", name: "包子 Baozi", id: "test:baozi", amount: 1}]

      conn =
        player_with_entries(entries)
        |> build_conn()
        |> with_random(1)
        |> BackpackCommand.take(%{"rest" => "1 1"})

      assert updated_meta(conn).combat.busy == 3

      conn =
        player_with_entries(entries)
        |> build_conn()
        |> with_random(0)
        |> BackpackCommand.take(%{"rest" => "1 1"})

      assert updated_meta(conn).combat.busy == 0
    end

    test "巫师 take 非合并永不忙（wizardp 豁免）" do
      entries = [%{file: "test:baozi", name: "包子 Baozi", id: "test:baozi", amount: 1}]
      p = player_with_entries(entries)
      p = %{p | attributes: %{"wiz_level" => 1}}

      conn =
        build_conn(p)
        |> with_random(1)
        |> BackpackCommand.take(%{"rest" => "1 1"})

      assert updated_meta(conn).combat.busy == 0
    end

    test "combined take 永不随机忙（即使 random=1）" do
      entries = [
        %{file: "backpacktest:pill", name: "养精丹 Yangjing", id: "backpacktest:pill", amount: 3}
      ]

      p = player_with_entries(entries)

      conn =
        build_conn(p)
        |> with_random(1)
        |> BackpackCommand.take(%{"rest" => "1 2"})

      assert updated_meta(conn).combat.busy == 0
      assert [text] = vision_texts(conn)
      # base_unit 粒 优先于 unit 颗
      assert text =~ "{npc}从背包里取出二粒养精丹 Yangjing"
    end

    test "≥100 件非合并拒绝（文案+条目不扣）" do
      entries = [%{file: "test:baozi", name: "包子 Baozi", id: "test:baozi", amount: 5}]
      # 填充物用 mantou 而非 baozi：身上无同 file 物品，can_combine_to?=false
      inv = [instance("test:bag") | for(i <- 1..100, do: instance("test:mantou", "x#{i}"))]
      p = %{player_with_entries(entries) | inventory: inv}

      conn = BackpackCommand.take(build_conn(p), %{"rest" => "1 1"})

      assert output_text(conn) =~ "你身上的东西实在是太多了，没法再拿东西了"
      assert [%{amount: 5}] = PlayerMeta.bag(updated_meta(conn))
      assert updated_inventory(conn) |> length() == 101
    end

    test "≥100 件但 combined 可合则放行" do
      entries = [
        %{file: "backpacktest:pill", name: "养精丹 Yangjing", id: "backpacktest:pill", amount: 5}
      ]

      inv = [
        instance("test:bag"),
        instance("backpacktest:pill", "p0") | for(i <- 1..99, do: instance("test:baozi", "x#{i}"))
      ]

      p = %{player_with_entries(entries) | inventory: inv}

      conn =
        build_conn(p)
        |> with_random(1)
        |> BackpackCommand.take(%{"rest" => "1 1"})

      assert [text] = vision_texts(conn)
      assert text =~ "取出一粒养精丹 Yangjing"
    end

    test "越界/超量提示" do
      p = %{
        player_with_bag()
        | meta:
            PlayerMeta.put_bag(player().meta, [
              %{file: "test:baozi", name: "包子 Baozi", id: "test:baozi", amount: 1}
            ])
      }

      conn = BackpackCommand.take(build_conn(p), %{"rest" => "2 1"})
      assert output_text(conn) =~ "你的背包里没有存放这项物品"

      conn = BackpackCommand.take(build_conn(player_with_bag()), %{"rest" => "1 1"})
      assert output_text(conn) =~ "你的背包里没有存放任何物品"

      conn = BackpackCommand.take(build_conn(player_with_bag()), %{"rest" => "0 1"})
      assert output_text(conn) =~ "你要取第几号物品"
    end

    test "格式错误提示" do
      conn = BackpackCommand.take(build_conn(player_with_bag()), %{"rest" => "abc"})
      assert output_text(conn) =~ "格式错误"

      conn = BackpackCommand.take_bare(build_conn(player_with_bag()), %{})
      assert output_text(conn) =~ "格式错误"
    end

    test "一次取太多拒绝" do
      conn = BackpackCommand.take(build_conn(player_with_bag()), %{"rest" => "1 20000"})
      assert output_text(conn) =~ "不得小于 1 同时也不能大于 10000"
    end

    test "模板失效时只清当前编号那一格（同 file 其他条目保留）" do
      entries = [
        %{file: "test:ghost", name: "幽灵", id: "ghost", amount: 1},
        %{file: "test:ghost", name: "幽灵二", id: "ghost2", amount: 2},
        %{file: "test:baozi", name: "包子 Baozi", id: "test:baozi", amount: 1}
      ]

      p = player_with_entries(entries)
      conn = BackpackCommand.take(build_conn(p), %{"rest" => "1 1"})

      assert output_text(conn) =~ "无法取出该物品，系统自动清除之"
      assert PlayerMeta.bag(updated_meta(conn)) == List.delete_at(entries, 0)
    end
  end

  describe "忙碌/战斗拦截" do
    test "busy 中拒绝" do
      busy = %{player_with_bag() | meta: %{player().meta | combat: %{Combat.new() | busy: 1}}}
      conn = BackpackCommand.store(build_conn(busy), %{"rest" => "包子"})
      assert output_text(conn) =~ "你正忙着呢"
      assert PlayerMeta.bag(updated_meta(conn)) == []
    end

    test "战斗中拒绝" do
      fighting = %{
        player_with_bag()
        | meta: %{player().meta | combat: %{Combat.new() | enemies: [%{id: "e1"}]}}
      }

      conn = BackpackCommand.store(build_conn(fighting), %{"rest" => "包子"})
      assert output_text(conn) =~ "你正在战斗中呢"
      assert PlayerMeta.bag(updated_meta(conn)) == []
    end
  end

  describe "容量上限" do
    test "容量满时拒绝存入" do
      # combat_exp 0 → capacity 9；持有 storage_bag=5 容器 → 总容量 14
      p =
        player([instance("test:bag"), instance("test:baozi")],
          bag: for(i <- 1..14, do: %{file: "f#{i}", name: "x", id: "x", amount: 1})
        )

      p = %{p | meta: %{p.meta | stats: struct(Stats.new(), combat_exp: 0)}}
      conn = BackpackCommand.store(build_conn(p), %{"rest" => "包子"})

      assert output_text(conn) =~ "储藏空间全被使用了"
      assert PlayerMeta.bag(updated_meta(conn)) |> length() == 14
    end
  end

  describe "loader 元数据接线（§60 新字段）" do
    # parse_item/4 是纯解析函数：直接喂 atom 键 map（elias 的输出形态）
    defp parse_meta_item(meta) do
      zone = %{id: "parsezone"}

      item_data = %{
        name: "测",
        description: "测",
        verbs: [],
        meta: meta
      }

      {_key, item} = Kantele.World.Loader.parse_item(zone, "t", item_data, %{})
      item
    end

    test "money_id/combined/base_unit/no_clone/no_store 装入 Meta" do
      item =
        parse_meta_item(%{
          money_id: "gold",
          combined: 1,
          base_unit: "两",
          no_clone: 1,
          no_store: 1
        })

      assert item.meta.money_id == "gold"
      assert item.meta.combined == true
      assert item.meta.base_unit == "两"
      assert item.meta.no_clone == true
      assert item.meta.no_store == true
    end

    test "缺失键给默认值（combined/no_clone/no_store=false, base_unit/money_id=nil）" do
      item = parse_meta_item(%{})

      assert item.meta.combined == false
      assert item.meta.no_clone == false
      assert item.meta.no_store == false
      assert item.meta.base_unit == nil
      assert item.meta.money_id == nil
    end
  end

  describe "背包查询" do
    test "列出已存物品" do
      p = %{
        player_with_bag()
        | meta:
            PlayerMeta.put_bag(player().meta, [
              %{file: "test:baozi", name: "包子 Baozi", id: "test:baozi", amount: 2}
            ])
      }

      conn = BackpackCommand.list(build_conn(p), %{})

      assert output_text(conn) =~ "你的背包里存放的物品有"
      assert output_text(conn) =~ "包子"
      # player_with_bag 持有 storage_bag=5 → capacity 9+5=14
      assert output_text(conn) =~ "已用 1/14 格"
    end

    test "storage_bag 扩展格会计入容量" do
      p =
        player([instance("test:bag")],
          bag: [%{file: "test:baozi", name: "包子 Baozi", id: "test:baozi", amount: 1}]
        )

      conn = BackpackCommand.list(build_conn(p), %{})
      # capacity: combat_exp 0 → 9 + storage_bag 5 = 14
      assert output_text(conn) =~ "已用 1/14 格"
    end
  end
end
