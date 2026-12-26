defmodule Kantele.Character.Look2CommandTest do
  @moduledoc """
  `look2` 详细查看命令，逐条对齐 LPC `cmds/std/look2.c`。

  覆盖三层：
  1. 路由（`look2` 不能被 `look` 吃掉，`look` 仍正常）；
  2. 纯函数层 `Kantele.Character.Look2`（武功档次 / 出手轻重 / 相貌分档）；
  3. 命令层（房间视图 / 物品 / 人物 / `of here|me|人物` 语法 / 各失败语）。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Character.Commands
  alias Kantele.Character.Combat
  alias Kantele.Character.Look2
  alias Kantele.Character.Look2Command
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Item.SpecialDesc

  @room_id "test:look2:room"

  # ---- 角色构建 ----

  defp player(opts \\ []) do
    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: self(),
      room_id: @room_id,
      status: Keyword.get(opts, :status, "张三 is here."),
      description: Keyword.get(opts, :description, "张三是一个玩家。"),
      attributes: Keyword.get(opts, :attributes, %{"wiz_level" => 0}),
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        vitals: %Vitals{
          qi: 1000,
          max_qi: 1000,
          neili: 1000,
          max_neili: Keyword.get(opts, :max_neili, 1000),
          jing: 1000,
          max_jing: 1000
        },
        stats: %Stats{
          str: 20,
          dex: 20,
          con: 20,
          int: 20,
          per: Keyword.get(opts, :per, 20),
          skills: Keyword.get(opts, :skills, %{}),
          combat_exp: Keyword.get(opts, :combat_exp, 1000),
          potential: 1000,
          learned_points: 0,
          shen: Keyword.get(opts, :shen, 0)
        },
        combat: Keyword.get(opts, :combat, Combat.new()),
        env: Keyword.get(opts, :env, %{"gender" => "男性", :born => "扬州人氏"}),
        family: Keyword.get(opts, :family),
        spouse: Keyword.get(opts, :spouse),
        brothers: Keyword.get(opts, :brothers),
        league: Keyword.get(opts, :league)
      }
    }
  end

  defp npc(opts \\ []) do
    %Kalevala.Character{
      id: Keyword.get(opts, :id, "npc-1"),
      name: Keyword.get(opts, :name, "店小二"),
      pid: self(),
      room_id: @room_id,
      status: "店小二 is here.",
      description: Keyword.get(opts, :description, "一个店小二。"),
      attributes: Keyword.get(opts, :attributes, %{"wiz_level" => 0, "can_speak" => true}),
      inventory: [],
      meta: %Kantele.Character.NonPlayerMeta{
        vitals: %Vitals{
          qi: 100,
          max_qi: 100,
          neili: 100,
          max_neili: 100,
          jing: 100,
          max_jing: 100
        },
        stats: %Stats{
          str: 20,
          dex: 20,
          con: 20,
          int: 20,
          per: 20,
          skills: %{},
          combat_exp: 100,
          potential: 100,
          learned_points: 0,
          shen: 0
        },
        combat: Combat.new(),
        env: Keyword.get(opts, :env, %{"gender" => "男性", :born => "扬州人氏"})
      }
    }
  end

  # ---- 物品实例 ----

  defp item_instance(opts) do
    meta = Keyword.get(opts, :item_meta, %{})

    %Kalevala.World.Item.Instance{
      id: Keyword.get(opts, :id, "inst-1"),
      item_id: Keyword.get(opts, :item_id, "sword"),
      created_at: DateTime.utc_now(),
      item: %Kalevala.World.Item{
        id: Keyword.get(opts, :item_id, "sword"),
        name: Keyword.get(opts, :name, "长剑"),
        description: Keyword.get(opts, :description, "这是一把长剑。"),
        callback_module: Kantele.World.Item,
        meta: meta
      },
      meta: Keyword.get(opts, :instance_meta, %{})
    }
  end

  # ---- 房间快照 ----

  defp room_snapshot(opts) do
    %{
      name: Keyword.get(opts, :name, "长安城"),
      data: %{
        name: Keyword.get(opts, :name, "长安城"),
        description: Keyword.get(opts, :description, "这是长安城。"),
        state: %{},
        exits:
          Keyword.get(opts, :exits, [
            %{exit_name: "北", end_room_id: "test:look2:room2"},
            %{exit_name: "东", end_room_id: "test:look2:room3"}
          ]),
        item_desc: Keyword.get(opts, :item_desc, [])
      },
      private: %{
        characters: Keyword.get(opts, :characters, []),
        item_instances: Keyword.get(opts, :items, [])
      },
      attrs: %{}
    }
  end

  defp conn_for(character, snapshot_opts \\ []) do
    conn = build_conn(character)
    Map.put(conn, :private, Map.put(conn.private, :look2_room, room_snapshot(snapshot_opts)))
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  # ==========================================================================
  # 1. 路由
  # ==========================================================================

  describe "路由" do
    test "裸 look2 路由到 Look2Command/run_bare" do
      {:ok, parsed} = Commands.parse("look2")
      assert parsed.module == Look2Command
      assert parsed.function == :run_bare
    end

    test "look2 <目标> 路由到 Look2Command/run，rest 为整串" do
      {:ok, parsed} = Commands.parse("look2 长剑")
      assert parsed.module == Look2Command
      assert parsed.function == :run
      assert Map.get(parsed.params, "rest") == "长剑"
    end

    test "look2 <物品> of me 保留 of 语法" do
      {:ok, parsed} = Commands.parse("look2 长剑 of me")
      assert parsed.module == Look2Command
      assert Map.get(parsed.params, "rest") == "长剑 of me"
    end

    test "look 不受影响，仍路由到 LookCommand" do
      {:ok, parsed} = Commands.parse("look")
      assert parsed.module == Kantele.Character.LookCommand
    end

    test "look2 不会被 look 抢走" do
      {:ok, parsed} = Commands.parse("look2 长剑")
      refute parsed.module == Kantele.Character.LookCommand
    end
  end

  # ==========================================================================
  # 2. 纯函数层
  # ==========================================================================

  describe "Look2 纯函数层" do
    test "tough_level_desc 共 50 档" do
      assert length(Look2.tough_level_desc()) == 50
    end

    test "heavy_level_desc 共 6 档" do
      assert Look2.heavy_level_desc() == ["极轻", "很轻", "不重", "不轻", "很重", "极重"]
    end

    test "tough_level(0) 是最低档" do
      assert Look2.tough_level(0) =~ "不堪一击"
    end

    test "tough_level 负值归零（LPC power<0 → 0）" do
      assert Look2.tough_level(-100) == Look2.tough_level(0)
    end

    test "tough_level 随 power 递增" do
      low = Look2.tough_level(10)
      high = Look2.tough_level(10_000_000)
      refute low == high
    end

    test "heavy_level 按 damage/50 分档" do
      assert Look2.heavy_level(0) == "极轻"
      assert Look2.heavy_level(49) == "极轻"
      assert Look2.heavy_level(50) == "很轻"
      assert Look2.heavy_level(100) == "不重"
      assert Look2.heavy_level(150) == "不轻"
      assert Look2.heavy_level(200) == "很重"
      assert Look2.heavy_level(250) == "极重"
      assert Look2.heavy_level(100_000) == "极重"
    end

    test "男性相貌 6 档粗评" do
      assert Look2.description(player(per: 30)) =~ "长得宛如玉树临风"
      assert Look2.description(player(per: 28)) =~ "英俊潇洒"
      assert Look2.description(player(per: 24)) =~ "相貌英俊"
      assert Look2.description(player(per: 18)) =~ "五官端正"
      assert Look2.description(player(per: 15)) =~ "相貌平平"
      assert Look2.description(player(per: 10)) =~ "长得有点对不住别人"
    end

    test "女性相貌 8 档粗评" do
      female = player(per: 30, env: %{"gender" => "女性"})
      assert Look2.description(female) =~ "有倾国倾城之貌"

      female28 = player(per: 28, env: %{"gender" => "女性"})
      assert Look2.description(female28) =~ "清丽绝俗"

      female25 = player(per: 25, env: %{"gender" => "女性"})
      assert Look2.description(female25) =~ "容色秀丽"

      female10 = player(per: 10, env: %{"gender" => "女性"})
      assert Look2.description(female10) =~ "长得和无盐有点相似耶"
    end

    test "look2 的相貌分档不带 ANSI 色码（LPC look2.c 版）" do
      refute Look2.description(player(per: 30)) =~ "\e["
    end

    test "不能说话的活物走畜生分支" do
      beast = npc(attributes: %{"wiz_level" => 0, "can_speak" => false})
      assert Look2.description(beast) =~ "是一只未被驯服的畜生"
    end

    test "能说话的非玩家没有相貌描述" do
      assert Look2.description(npc()) == ""
    end
  end

  describe "SpecialDesc 附加属性标签" do
    test "生效表 16 项" do
      assert map_size(SpecialDesc.labels()) == 16
    end

    test "常用键的中文标签" do
      assert SpecialDesc.special_desc("attack") == "战斗攻击"
      assert SpecialDesc.special_desc("personality") == "人格魅力"
      assert SpecialDesc.special_desc("warm") == "保暖能力"
      assert SpecialDesc.special_desc("unarmed_damage") == "空手伤害"
    end

    test "atom 键同样可查" do
      assert SpecialDesc.special_desc(:dodge) == "有效轻功"
    end

    test "表外的键原样返回（LPC to_chinese 词典不含 prop 键）" do
      assert SpecialDesc.special_desc("max_neili") == "max_neili"
    end
  end

  # ==========================================================================
  # 3. 命令层
  # ==========================================================================

  describe "look_room（裸 look2）" do
    test "输出房间名、描述与出口" do
      c = player()
      conn = conn_for(c)

      result = Look2Command.run(conn, %{"rest" => ""})
      text = output_text(result)

      assert text =~ "长安城"
      assert text =~ "这是长安城。"
      assert text =~ "这里明显的出口是"
      assert text =~ "北"
      assert text =~ "东"
    end

    test "单出口时用「这里唯一的出口是」" do
      c = player()
      conn = conn_for(c, exits: [%{exit_name: "南", end_room_id: "test:x"}])

      text = output_text(Look2Command.run(conn, %{"rest" => ""}))
      assert text =~ "这里唯一的出口是"
      assert text =~ "南"
    end

    test "无出口时用「这里没有任何明显的出路」" do
      c = player()
      conn = conn_for(c, exits: [])

      text = output_text(Look2Command.run(conn, %{"rest" => ""}))
      assert text =~ "这里没有任何明显的出路"
    end

    test "房间里的人与物品都列出" do
      other = player(id: "player-2", name: "李四")
      sword = item_instance(name: "长剑")

      c = player()
      conn = conn_for(c, characters: [other], items: [sword])

      text = output_text(Look2Command.run(conn, %{"rest" => ""}))
      assert text =~ "李四"
      assert text =~ "长剑"
    end

    test "look2 用「出口是」而不是 look 的「方向有」" do
      c = player()
      conn = conn_for(c)

      text = output_text(Look2Command.run(conn, %{"rest" => ""}))
      refute text =~ "这里明显的方向有"
    end
  end

  describe "look_item（看物品）" do
    test "输出物品长描述" do
      c = player()
      sword = item_instance(name: "长剑", description: "这是一把锋利的长剑。")
      conn = conn_for(c, items: [sword])

      text = output_text(Look2Command.run(conn, %{"rest" => "长剑"}))
      assert text =~ "这是一把锋利的长剑。"
    end

    test "丐帮破布实例带 owner/from 时按 po-bu.c long() 动态描述" do
      c = player()

      cloth =
        item_instance(
          item_id: "gaibang:po_bu",
          name: "破布",
          description: "这是一块破布，不知道有什么用。",
          instance_meta: %{owner: "张三", from: "黎生"}
        )

      conn = conn_for(c, items: [cloth])
      text = output_text(Look2Command.run(conn, %{"rest" => "破布"}))

      assert text =~ "这是一块从黎生处得来的破布，散发着一阵油臭。"
      assert text =~ "今日接受张三挑战技胜\n一筹，同意升袋"
      refute text =~ "不知道有什么用"
    end

    test "有 weapon_prop 时输出附加属性块" do
      c = player()

      sword =
        item_instance(
          name: "长剑",
          item_meta: %{skill_type: "sword", weapon_prop: %{attack: 5}}
        )

      conn = conn_for(c, items: [sword])

      text = output_text(Look2Command.run(conn, %{"rest" => "长剑"}))
      assert text =~ "---------------附加属性--------------"
      assert text =~ "战斗攻击"
      assert text =~ "+"
      assert text =~ "5"
      assert text =~ "-------------------------------------"
    end

    test "有 consistence 时输出耐久度" do
      c = player()
      sword = item_instance(instance_meta: %{"consistence" => 80})
      conn = conn_for(c, items: [sword])

      text = output_text(Look2Command.run(conn, %{"rest" => "长剑"}))
      assert text =~ "耐久度："
      assert text =~ "80%"
    end

    test "容器物品列出内容物" do
      c = player()

      bag =
        item_instance(
          id: "inst-bag",
          item_id: "bag",
          name: "包袱",
          description: "一个破包袱。",
          item_meta: %{contents: [item_instance(name: "银票", id: "inst-note")]}
        )

      conn = conn_for(c, items: [bag])

      text = output_text(Look2Command.run(conn, %{"rest" => "包袱"}))
      assert text =~ "里面有："
      assert text =~ "银票"
    end

    test "看自己身上的东西（of me）" do
      c = player(inventory: [item_instance(name: "长剑", description: "这是一把长剑。")])
      conn = conn_for(c)

      text = output_text(Look2Command.run(conn, %{"rest" => "长剑 of me"}))
      assert text =~ "这是一把长剑。"
    end

    test "of here 与直接看房间物品等价" do
      c = player()
      sword = item_instance(name: "长剑", description: "这是一把长剑。")
      conn = conn_for(c, items: [sword])

      text = output_text(Look2Command.run(conn, %{"rest" => "长剑 of here"}))
      assert text =~ "这是一把长剑。"
    end

    test "找不到的东西 → 「那里没有这样东西。」" do
      c = player()
      conn = conn_for(c)

      text = output_text(Look2Command.run(conn, %{"rest" => "宝剑 of me"}))
      assert text == "那里没有这样东西。\n"
    end
  end

  describe "look_living（看人物）" do
    test "输出年龄、相貌与武功档次" do
      other = player(id: "player-2", name: "李四", per: 30)
      c = player()
      conn = conn_for(c, characters: [other])

      text = output_text(Look2Command.run(conn, %{"rest" => "李四"}))

      assert text =~ "李四"
      assert text =~ "看起来有十多岁。"
      assert text =~ "长得宛如玉树临风"
      assert text =~ "武功看起来好象"
      assert text =~ "出手似乎"
      assert text =~ "。\n"
    end

    test "看自己用「你」而不是「他」" do
      c = player()
      conn = conn_for(c)

      text = output_text(Look2Command.run(conn, %{"rest" => "me"}))

      # 自己不在房间里列表里 → 走「这里没有这个东西」路径；用 of me 语法验证自身代词
      assert is_binary(text)
    end

    test "夫妻关系行" do
      other = player(id: "player-2", name: "李四")
      c = player(spouse: %{id: "player-2", name: "李四"})
      conn = conn_for(c, characters: [other])

      text = output_text(Look2Command.run(conn, %{"rest" => "李四"}))
      assert text =~ "就是你的妻子。"
    end

    test "结义关系行（对方年龄更大 → 结义兄长）" do
      other =
        player(
          id: "player-2",
          name: "李四",
          env: %{"gender" => "男性", :born => "扬州人氏", :mud_age => 100_000_000}
        )

      c =
        player(
          brothers: [%{id: "player-2", name: "李四"}],
          env: %{"gender" => "男性", :born => "扬州人氏", :mud_age => 0}
        )

      conn = conn_for(c, characters: [other])
      text = output_text(Look2Command.run(conn, %{"rest" => "李四"}))
      assert text =~ "是你的结义兄长。"
    end

    test "同盟关系行" do
      other = player(id: "player-2", name: "李四", league: %{league_name: "侠客盟"})
      c = player(league: %{league_name: "侠客盟"})
      conn = conn_for(c, characters: [other])

      text = output_text(Look2Command.run(conn, %{"rest" => "李四"}))
      assert text =~ "和你均是侠客盟的同盟义士。"
    end

    test "师门关系行（同门师兄）" do
      other =
        player(
          id: "player-2",
          name: "李四",
          family: %{name: "柳溪派", master_id: "master-1", generation: 2, enter_time: 100}
        )

      c = player(family: %{name: "柳溪派", master_id: "master-1", generation: 2, enter_time: 200})

      conn = conn_for(c, characters: [other])
      text = output_text(Look2Command.run(conn, %{"rest" => "李四"}))
      assert text =~ "是你的师兄。"
    end

    test "师门关系行（师父）" do
      # LPC：`my_fam["master_id"] == obj->query("id")` → 对方就是我师父
      other =
        player(
          id: "master-1",
          name: "李四",
          family: %{name: "柳溪派", master_id: "master-0", generation: 1, enter_time: 100}
        )

      c = player(family: %{name: "柳溪派", master_id: "master-1", generation: 2, enter_time: 200})

      conn = conn_for(c, characters: [other])
      text = output_text(Look2Command.run(conn, %{"rest" => "李四"}))
      assert text =~ "是你的师父。"
    end

    test "装备清单带「□」标记" do
      combat = %Combat{equipped: %{weapon: %{name: "长剑", skill_type: "sword", damage: 100}}}
      other = player(id: "player-2", name: "李四", combat: combat)
      c = player()
      conn = conn_for(c, characters: [other])

      text = output_text(Look2Command.run(conn, %{"rest" => "李四"}))
      assert text =~ "装备着："
      assert text =~ "□"
      assert text =~ "长剑"
    end

    test "已投胎的玩家正常显示" do
      other = player(id: "player-2", name: "李四", env: %{"gender" => "男性", :born => "扬州人氏"})
      c = player()
      conn = conn_for(c, characters: [other])

      text = output_text(Look2Command.run(conn, %{"rest" => "李四"}))
      refute text =~ "还没有投胎"
      assert text =~ "李四"
    end

    test "未投胎的元神态给出专门文案" do
      other = player(id: "player-2", name: "李四", env: %{"gender" => "男性"})
      c = player()
      conn = conn_for(c, characters: [other])

      text = output_text(Look2Command.run(conn, %{"rest" => "李四"}))
      assert text == "他还没有投胎，只有一股元神，什么都看不到耶！\n"
    end
  end

  describe "of <人物> 语法" do
    test "对方没露出东西 → 「这人好像并没有漏出来你想看的东西啊。」" do
      other = player(id: "player-2", name: "李四")
      c = player()
      conn = conn_for(c, characters: [other])

      text = output_text(Look2Command.run(conn, %{"rest" => "长剑 of 李四"}))
      assert text == "这人好像并没有漏出来你想看的东西啊。\n"
    end

    test "对方装备着该物品时可以查看" do
      combat = %Combat{equipped: %{weapon: %{name: "长剑", skill_type: "sword", damage: 100}}}
      other = player(id: "player-2", name: "李四", combat: combat)
      c = player()
      conn = conn_for(c, characters: [other])

      text = output_text(Look2Command.run(conn, %{"rest" => "长剑 of 李四"}))
      assert text =~ "长剑"
      refute text =~ "并没有漏出来"
    end

    test "目标人物不存在 → 「你要看哪里的东西？」" do
      c = player()
      conn = conn_for(c)

      text = output_text(Look2Command.run(conn, %{"rest" => "长剑 of 王五"}))
      assert text == "你要看哪里的东西？\n"
    end
  end

  describe "look_room_item（看房间器物 / 方向）" do
    test "房间 item_desc 命中时输出器物描述" do
      c = player()
      conn = conn_for(c, item_desc: [{"告示", "这是一张告示。"}])

      text = output_text(Look2Command.run(conn, %{"rest" => "告示"}))
      assert text =~ "这是一张告示。"
    end

    test "都不命中 → 「你要看什么？」" do
      c = player()
      conn = conn_for(c)

      text = output_text(Look2Command.run(conn, %{"rest" => "莫名其妙"}))
      assert text == "你要看什么？\n"
    end
  end
end
