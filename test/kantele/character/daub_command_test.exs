defmodule Kantele.Character.DaubCommandTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.DaubCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.Items
  alias Kalevala.World.Item

  # 物品 id 用私有前缀，避免与其他 async 测试文件共用 "test:sword" 等 id ——
  # 各文件 setup_all 并发 Items.put 同 id 不同 meta 会互相覆盖，导致偶发「不是武器」误判
  @poison_id "daubtest:poison"
  @weapon_id "daubtest:sword"
  @armor_id "daubtest:cloth"
  @non_daubable_id "daubtest:bread"

  setup_all do
    Items.put(@poison_id, %Item{
      id: @poison_id,
      name: "砒霜",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %{
        "can_daub" => true,
        "poison_type" => "毒药",
        "poison_level" => 50,
        "poison_duration" => 300,
        "poison_remain" => 10
      }
    })

    Items.put(@weapon_id, %Item{
      id: @weapon_id,
      name: "金蛇剑",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %{"type" => "sword"}
    })

    Items.put(@armor_id, %Item{
      id: @armor_id,
      name: "铁甲",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %{"type" => "armor"}
    })

    Items.put(@non_daubable_id, %Item{
      id: @non_daubable_id,
      name: "馒头",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %{}
    })

    :ok
  end

  defp player(opts \\ []) do
    vitals = %Vitals{
      jing: 2000,
      jingli: 2000,
      neili: 9000,
      max_neili: 10000,
      max_jingli: 2000,
      qi: 5000,
      max_qi: 5000
    }

    stats = %Stats{
      str: 20,
      dex: 20,
      con: 20,
      int: 20,
      skills: Keyword.get(opts, :skills, %{}),
      mapped: %{},
      performs: MapSet.new(),
      combat_exp: 1000,
      score: 0,
      potential: 100,
      weiwang: 0
    }

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: "张三",
      pid: self(),
      room_id: "test:room",
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Kantele.Character.Combat.new(),
        temp: Keyword.get(opts, :temp, %{})
      }
    }
  end

  defp inst(item_id, opts \\ []) do
    %Item.Instance{
      id: Keyword.get(opts, :id, "inst-#{System.unique_integer([:positive])}"),
      item_id: item_id,
      created_at: DateTime.utc_now(),
      meta: Keyword.get(opts, :meta, %{})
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

  defp output_vision(conn) do
    conn.events
    |> Enum.filter(fn e ->
      match?(
        %Kalevala.Event{
          topic: Kalevala.Event.Message,
          data: %Kalevala.Event.Message{type: "vision"}
        },
        e
      )
    end)
    |> Enum.map(fn e -> e.data.text end)
    |> Enum.join("")
  end

  describe "daub 缺参/无毒药" do
    test "缺少参数提示格式" do
      conn = DaubCommand.run(build_conn(player()), %{})
      assert output_text(conn) =~ "指令格式：daub"
    end

    test "空参数提示格式" do
      conn = DaubCommand.run(build_conn(player()), %{"poison" => "", "target" => ""})
      assert output_text(conn) =~ "指令格式：daub"
    end

    test "身上没有毒药报错" do
      conn = DaubCommand.run(build_conn(player()), %{"poison" => "砒霜", "target" => "金蛇剑"})
      assert output_text(conn) =~ "你身上没有这样毒药"
    end
  end

  describe "daub 毒药不可涂" do
    test "物品没有 can_daub 属性" do
      Items.put("daubtest:herb", %Item{
        id: "daubtest:herb",
        name: "草药",
        verbs: [],
        callback_module: Kantele.World.Item,
        meta: %{}
      })

      p = player(inventory: [inst("daubtest:herb")])
      conn = DaubCommand.run(build_conn(p), %{"poison" => "草药", "target" => "金蛇剑"})
      assert output_text(conn) =~ "这不是可用于涂毒的药物"
    end
  end

  describe "daub 目标查找" do
    test "背包中没有匹配目标" do
      p = player(inventory: [inst(@poison_id)])
      conn = DaubCommand.run(build_conn(p), %{"poison" => "砒霜", "target" => "金蛇剑"})
      assert output_text(conn) =~ "你身上没有这样武器或防具"
    end

    test "目标物品类型不可涂毒" do
      p = player(inventory: [inst(@poison_id), inst(@non_daubable_id)])
      conn = DaubCommand.run(build_conn(p), %{"poison" => "砒霜", "target" => "馒头"})
      assert output_text(conn) =~ "这不是可涂毒的武器或防具"
    end
  end

  describe "daub 武器涂毒" do
    test "技能不足提示" do
      p =
        player(
          inventory: [inst(@poison_id), inst(@weapon_id)],
          skills: %{"force" => 0, "poison" => 0}
        )

      conn = DaubCommand.run(build_conn(p), %{"poison" => "砒霜", "target" => "金蛇剑"})
      assert output_text(conn) =~ "你的毒技不够纯熟，无法给武器涂毒"
    end

    test "技能足够涂毒成功" do
      p =
        player(
          inventory: [inst(@poison_id), inst(@weapon_id)],
          skills: %{"force" => 30, "poison" => 30}
        )

      conn = DaubCommand.run(build_conn(p), %{"poison" => "砒霜", "target" => "金蛇剑"})
      text = output_text(conn)
      assert text =~ "砒霜"
      assert text =~ "金蛇剑"

      updated = conn.private.update_character || conn.character
      weapon_inst = Enum.find(updated.inventory, &(&1.item_id == @weapon_id))
      assert weapon_inst.meta["daub"] != nil
      assert weapon_inst.meta["daub"]["level"] == 50
    end

    test "已有毒的武器混毒" do
      existing_daub = %{
        "level" => 80,
        "duration" => 200,
        "remain" => 5,
        "id" => "old:poison",
        "name" => "鹤顶红"
      }

      p =
        player(
          inventory: [inst(@poison_id), inst(@weapon_id, meta: %{"daub" => existing_daub})],
          skills: %{"force" => 30, "poison" => 30}
        )

      conn = DaubCommand.run(build_conn(p), %{"poison" => "砒霜", "target" => "金蛇剑"})
      assert output_text(conn) =~ "砒霜"

      updated = conn.private.update_character || conn.character
      weapon_inst = Enum.find(updated.inventory, &(&1.item_id == @weapon_id))
      merged = weapon_inst.meta["daub"]
      assert merged["id"] == @poison_id
      assert merged["name"] == "砒霜"
      assert merged["level"] == 80 + div(50, 4)
    end
  end

  describe "daub 防具涂毒" do
    test "技能足够涂毒成功" do
      p =
        player(
          inventory: [inst(@poison_id), inst(@armor_id)],
          skills: %{"force" => 20, "poison" => 20}
        )

      conn = DaubCommand.run(build_conn(p), %{"poison" => "砒霜", "target" => "铁甲"})
      text = output_text(conn)
      assert text =~ "砒霜"
      assert text =~ "铁甲"

      updated = conn.private.update_character || conn.character
      armor_inst = Enum.find(updated.inventory, &(&1.item_id == @armor_id))
      assert armor_inst.meta["daub"] != nil
      assert armor_inst.meta["daub"]["level"] == 50
    end
  end

  describe "daub 手部涂毒" do
    test "技能足够涂毒到手" do
      :rand.seed(:exsss, {42, 42, 42})

      p =
        player(
          inventory: [inst(@poison_id)],
          skills: %{"force" => 30, "poison" => 30}
        )

      conn = DaubCommand.run(build_conn(p), %{"poison" => "砒霜", "target" => "手"})
      text = output_text(conn)
      assert text =~ "砒霜"
      assert text =~ "手上"

      updated = conn.private.update_character || conn.character
      assert updated.meta.temp["daub/hand"] != nil
      assert updated.meta.temp["daub/hand"]["level"] == 50
    end

    test "技能不足提示" do
      p =
        player(
          inventory: [inst(@poison_id)],
          skills: %{"force" => 0, "poison" => 0}
        )

      conn = DaubCommand.run(build_conn(p), %{"poison" => "砒霜", "target" => "手"})
      assert output_text(conn) =~ "你的毒技不够纯熟，无法涂毒手部"
    end

    test "自毒检测：低 poison_skill 高概率自毒" do
      p =
        player(
          inventory: [inst(@poison_id)],
          skills: %{"force" => 30, "poison" => 30}
        )

      conn = DaubCommand.run(build_conn(p), %{"poison" => "砒霜", "target" => "手"})
      text = output_text(conn)
      # 自毒概率 ~33%（poison_skill=30 → chance=div(100,3)=33），
      # 两种可能：自毒或涂毒成功，至少验证两种分支之一可达
      assert text =~ "砒霜" or text =~ "一不小心"
    end
  end

  # ---- check_poison 单元测试（对应 LPC daub.c::check_poison/3）----

  describe "check_poison 中毒判定" do
    @daub_low_level %{
      "level" => 50,
      "duration" => 300,
      "remain" => 10,
      "id" => "poison:snake",
      "name" => "蛇毒",
      "who_id" => "other-player",
      "type" => "毒药"
    }

    @daub_high_level %{
      "level" => 200,
      "duration" => 300,
      "remain" => 10,
      "id" => "poison:snake",
      "name" => "蛇毒",
      "who_id" => "other-player",
      "type" => "毒药"
    }

    defp high_skill_player do
      player(skills: %{"force" => 200, "poison" => 200})
    end

    defp low_skill_player do
      player(skills: %{"force" => 10, "poison" => 10})
    end

    test "self-exemption：who_id 与角色 id 相同→不中毒（跳过）" do
      p = player(id: "other-player", skills: %{"force" => 10, "poison" => 10})
      conn = build_conn(p)

      {result, conn} = DaubCommand.check_poison(conn, p, @daub_low_level, "测试物品", false)
      assert result == :skipped

      text = output_text(conn)
      assert text != "中毒了"
    end

    test "低技能 + 低等级毒 → 中毒（lvl < 100）" do
      p = low_skill_player()
      conn = build_conn(p)

      {result, conn} = DaubCommand.check_poison(conn, p, @daub_low_level, "测试物品", false)
      assert result == :poisoned

      text = output_text(conn)
      assert text =~ "中毒了"
    end

    test "低技能 + 高等级毒 → 中毒（lvl < level）" do
      p = low_skill_player()
      conn = build_conn(p)

      {result, conn} = DaubCommand.check_poison(conn, p, @daub_high_level, "测试物品", false)
      assert result == :poisoned

      text = output_text(conn)
      assert text =~ "中毒了"
    end

    test "高技能 + 低等级毒 → 抵抗（lvl >= 100 且 lvl >= level）" do
      p = high_skill_player()
      conn = build_conn(p)

      {result, conn} = DaubCommand.check_poison(conn, p, @daub_low_level, "测试物品", false)
      assert result == :resisted

      text = output_text(conn)
      # level=50 <= 120，iknow=false，who_id != id → 提示上面带毒
      assert text =~ "上面带毒"
    end

    test "高技能 + 高等级毒（level > 120，iknow=true）→ 抵抗并提示毒性猛烈" do
      p = high_skill_player()
      conn = build_conn(p)

      {result, conn} = DaubCommand.check_poison(conn, p, @daub_high_level, "铁甲", true)
      assert result == :resisted

      text = output_text(conn)
      assert text =~ "毒性甚是猛烈"
      assert text =~ "抵挡得住"
    end

    test "高技能 + 高等级毒（level > 120，iknow=false）→ 抵抗并提示他人物品带毒" do
      p = high_skill_player()
      conn = build_conn(p)

      {result, conn} = DaubCommand.check_poison(conn, p, @daub_high_level, "铁甲", false)
      assert result == :resisted

      text = output_text(conn)
      assert text =~ "毒性甚是猛烈"
      assert text =~ "幸免无事"
    end

    test "高技能 + 中等级毒（level <= 120，iknow=false，非自己制）→ 提示带毒" do
      mid_daub = %{
        "level" => 100,
        "duration" => 300,
        "remain" => 10,
        "id" => "poison:snake",
        "name" => "蛇毒",
        "who_id" => "other-player",
        "type" => "毒药"
      }

      p = high_skill_player()
      conn = build_conn(p)

      {result, conn} = DaubCommand.check_poison(conn, p, mid_daub, "测试物品", false)
      assert result == :resisted

      text = output_text(conn)
      assert text =~ "上面带毒"
    end

    test "daub map 缺必要字段（非 map / 无 id / 无 level）→ 跳过" do
      p = low_skill_player()
      conn = build_conn(p)

      {result1, _} = DaubCommand.check_poison(conn, p, nil, "物品", false)
      assert result1 == :skipped

      {result2, _} = DaubCommand.check_poison(conn, p, %{}, "物品", false)
      assert result2 == :skipped

      {result3, _} = DaubCommand.check_poison(conn, p, %{"level" => 50}, "物品", false)
      assert result3 == :skipped
    end
  end
end
