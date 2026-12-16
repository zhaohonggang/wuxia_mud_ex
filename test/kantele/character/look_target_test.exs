defmodule Kantele.Character.LookTargetTest do
  @moduledoc """
  `look <目标>` 目标查看（P0-4，LPC `cmds/std/look.c`），逐条对齐。

  覆盖三层：
  1. 路由（`look <两字目标>`/`of` 整串、`watch` 同步、`look2` 不受影响）；
  2. 纯函数层 `Look2.description_look/1`（男女 40 档边界、色码、「现在/生得」分界）；
  3. 命令层（present 环境→自己、of here/me/人物、look_item 附加属性分隔行、
     look_living 容貌走 look 版表、盯视广播、失败语）。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Character.Commands
  alias Kantele.Character.Combat
  alias Kantele.Character.Look2
  alias Kantele.Character.LookCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  @room_id "test:looktarget:room"
  @hic "\e[1;36m"
  @hiw "\e[1;37m"
  @hig "\e[1;32m"
  @nor "\e[0m"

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
          max_neili: 1000,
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
        family: Keyword.get(opts, :family)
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
      description: "一个店小二。",
      attributes: %{"wiz_level" => 0, "can_speak" => true},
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
        stats: %Stats{str: 20, dex: 20, con: 20, int: 20, per: 20, skills: %{}, combat_exp: 100},
        combat: Combat.new(),
        env: %{"gender" => "男性", :born => "扬州人氏"}
      }
    }
  end

  defp item_instance(opts) do
    %Kalevala.World.Item.Instance{
      id: Keyword.get(opts, :id, "inst-1"),
      item_id: Keyword.get(opts, :item_id, "sword"),
      created_at: DateTime.utc_now(),
      item: %Kalevala.World.Item{
        id: Keyword.get(opts, :item_id, "sword"),
        name: Keyword.get(opts, :name, "长剑"),
        description: Keyword.get(opts, :description, "这是一把长剑。"),
        callback_module: Kantele.World.Item,
        meta: Keyword.get(opts, :item_meta, %{})
      },
      meta: Keyword.get(opts, :instance_meta, %{})
    }
  end

  defp room_snapshot(opts) do
    %{
      name: "长安城",
      data: %{
        name: "长安城",
        description: "这是长安城。",
        state: %{},
        exits:
          Keyword.get(opts, :exits, [
            %{exit_name: "北", end_room_id: "test:looktarget:room2"}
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
    test "look <两字目标> 走 LookCommand/run，rest 为整串" do
      {:ok, parsed} = Commands.parse("look 长剑")
      assert parsed.module == LookCommand
      assert parsed.function == :run
      assert Map.get(parsed.params, "rest") == "长剑"
    end

    test "look <物品> of me 保留 of 语法（旧 word(:target) 会截断）" do
      {:ok, parsed} = Commands.parse("look 长剑 of me")
      assert parsed.module == LookCommand
      assert Map.get(parsed.params, "rest") == "长剑 of me"
    end

    test "watch <目标> 同步整串" do
      {:ok, parsed} = Commands.parse("watch 店小二")
      assert parsed.module == LookCommand
      assert Map.get(parsed.params, "rest") == "店小二"
    end

    test "look2 不被 look 抢走（注册序不变）" do
      {:ok, parsed} = Commands.parse("look2 长剑")
      assert parsed.module == Kantele.Character.Look2Command
      assert Map.get(parsed.params, "rest") == "长剑"
    end
  end

  # ==========================================================================
  # 2. 纯函数层：look.c 40 档相貌表
  # ==========================================================================

  describe "Look2.description_look/1（look.c 40 档）" do
    test "男性顶档与「现在/生得」分界（per==31 现在、30 生得）" do
      assert Look2.description_look(player(per: 40)) ==
               @hiw <> "现在一派神人气度，仙风道骨，举止出尘。\n" <> @nor

      assert Look2.description_look(player(per: 45)) == Look2.description_look(player(per: 40))
      assert Look2.description_look(player(per: 39)) =~ "现在神清气爽，骨格清奇，宛若仙人。"
      assert Look2.description_look(player(per: 31)) =~ "现在双眼光华莹润，透出摄人心魄的光芒。"
      assert Look2.description_look(player(per: 30)) =~ "生得英俊潇洒，风流倜傥。"
      assert Look2.description_look(player(per: 24)) =~ "生得虎背熊腰，壮健有力，英姿勃发。"
      assert Look2.description_look(player(per: 10)) =~ "生得眉歪眼斜，瘌头癣脚，不象人样。"
      assert Look2.description_look(player(per: 11)) =~ "生得呲牙咧嘴，黑如锅底，奇丑无比。"
    end

    test "女性顶档、无句号句（LPC 原文无「。」）与末档" do
      female = [env: %{"gender" => "女性", :born => "扬州人氏"}]

      assert Look2.description_look(player([per: 40] ++ female)) ==
               @hiw <> "现在宛如玉雕冰塑，似梦似幻，已不再是凡间人物\n" <> @nor

      assert Look2.description_look(player([per: 31] ++ female)) =~
               "现在娇若春花，媚如秋月，真的能沉鱼落雁。。"

      assert Look2.description_look(player([per: 30] ++ female)) =~
               "生得闲静如姣花照水，行动似弱柳扶风，体态万千。"

      assert Look2.description_look(player([per: 10] ++ female)) =~ "长得和无盐有点相似耶。"
      assert Look2.description_look(player([per: 20] ++ female)) =~ "生得风姿楚楚，明丽动人。"
    end

    test "40 档与粗档版互不串扰（look2 仍 6 档无色）" do
      assert Look2.description_look(player(per: 30)) =~ "生得英俊潇洒，风流倜傥。"
      assert Look2.description(player(per: 30)) =~ "长得宛如玉树临风，风流倜傥，顾盼之间，神采飞扬。"
      refute Look2.description(player(per: 30)) =~ "生得英俊潇洒"
    end

    test "无性走男性表" do
      neutral = [env: %{"gender" => "无性", :born => "扬州人氏"}]
      assert Look2.description_look(player([per: 30] ++ neutral)) =~ "生得英俊潇洒，风流倜傥。"
    end
  end

  # ==========================================================================
  # 3. 命令层
  # ==========================================================================

  describe "look <目标> 命令层" do
    test "看房间里的物品（present 环境）" do
      me = player()
      sword = item_instance([])
      conn = conn_for(me, items: [sword])
      conn = LookCommand.run(conn, %{"rest" => "长剑"})
      text = output_text(conn)
      assert text =~ "这是一把长剑。"
    end

    test "看自己背包里的物品（present 自己）" do
      me = player(inventory: [item_instance(name: "玉佩", item_id: "jade", description: "一块温玉。")])
      conn = conn_for(player())
      # 用当前 conn 的 character（背包在 conn.character）
      conn = Map.put(conn, :character, me)
      conn = LookCommand.run(conn, %{"rest" => "玉佩"})
      assert output_text(conn) =~ "一块温玉。"
    end

    test "看人走 look 版相貌表（40 档、带色码）" do
      me = player(id: "me-1")
      other = player(id: "other-1", name: "李四", per: 40)
      conn = conn_for(me, characters: [other])
      conn = LookCommand.run(conn, %{"rest" => "李四"})
      text = output_text(conn)
      assert text =~ "现在一派神人气度，仙风道骨，举止出尘。"
      assert text =~ @hiw
      # 不走 look2 粗档
      refute text =~ "长得宛如玉树临风"
    end

    test "无目标命中 → 「你要看什么？」（LPC look_room_item 兜底）" do
      conn = LookCommand.run(conn_for(player()), %{"rest" => "不存在的东西"})
      assert output_text(conn) =~ "你要看什么？"
    end

    test "房间 item_desc 静态文命中" do
      conn = conn_for(player(), item_desc: [{"告示", "这是一张告示。"}])
      conn = LookCommand.run(conn, %{"rest" => "告示"})
      assert output_text(conn) =~ "这是一张告示。"
    end

    test "look 长剑 of me：看自己身上（present me）" do
      me = player(inventory: [item_instance([])])
      conn = conn_for(me)
      conn = LookCommand.run(conn, %{"rest" => "长剑 of me"})
      assert output_text(conn) =~ "这是一把长剑。"
    end

    test "look 长剑 of here：看环境" do
      conn = conn_for(player(), items: [item_instance([])])
      conn = LookCommand.run(conn, %{"rest" => "长剑 of here"})
      assert output_text(conn) =~ "这是一把长剑。"
    end

    test "look X of 不认识的人 → 「你要看哪里的东西？」" do
      conn = LookCommand.run(conn_for(player()), %{"rest" => "长剑 of 不存在"})
      assert output_text(conn) =~ "你要看哪里的东西？"
    end

    test "look X of me 无此物 → 「那里没有这样东西。」" do
      conn = LookCommand.run(conn_for(player()), %{"rest" => "长剑 of me"})
      assert output_text(conn) =~ "那里没有这样东西。"
    end

    test "旧入参 target 兼容（直接调用 run/2）" do
      conn = conn_for(player(), items: [item_instance([])])
      conn = LookCommand.run(conn, %{"target" => "长剑"})
      assert output_text(conn) =~ "这是一把长剑。"
    end

    test "附加属性块：look 版分隔行无前导换行" do
      sword = item_instance(item_meta: %{skill_type: "sword", weapon_prop: %{"damage" => 10}})

      conn = conn_for(player(), items: [sword])
      conn = LookCommand.run(conn, %{"rest" => "长剑"})
      text = output_text(conn)
      assert text =~ "---------------附加属性--------------"
      # look.c：序号行后紧跟分隔行（无空行）；look2 版带前导换行形成空行
      assert text =~ "-------------------------------------\n"
      refute text =~ "\n\n-------------------------------------\n"
    end

    test "装备行 □ 后有空格（look.c 「  □ 」）" do
      combat = %{
        Combat.new()
        | equipped: %{
            cloth: %{name: "布衣", unit: "件"},
            weapon: %{name: "长剑", unit: "把", skill_type: "sword"}
          }
      }

      me = player(combat: combat)
      conn = conn_for(me)

      # 看自己身上的剑（of me → present me）：走 look_item 路径之外不可达装备清单，
      # 故看「房间里的别人」验证装备行；让 other 穿戴同样装备
      other_combat = %{
        Combat.new()
        | equipped: %{
            cloth: %{name: "布衣", unit: "件"},
            weapon: %{name: "长剑", unit: "把", skill_type: "sword"}
          }
      }

      other = player(id: "other-2", name: "王五", combat: other_combat)
      conn = conn_for(me, characters: [other])
      conn = LookCommand.run(conn, %{"rest" => "王五"})
      text = output_text(conn)
      assert text =~ @hic <> "  □ " <> @nor <> "布衣"
    end
  end
end
