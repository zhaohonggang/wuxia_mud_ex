defmodule Kantele.Character.WieldCommandTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Character.WieldCommand

  defp player() do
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
      skills: %{},
      combat_exp: 0,
      score: 0,
      potential: 0,
      weiwang: 0
    }

    combat = Kantele.Character.Combat.new()

    %Kalevala.Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: combat
      }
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

  describe "wield 命令" do
    test "身上没有武器报错" do
      p = player()
      conn = WieldCommand.wield(build_conn(p), %{"item_name" => "长剑"})
      text = output_text(conn)

      assert text =~ "你的身上没有这样东西"
    end

    test "未装备武器时卸下报错" do
      p = player()
      conn = WieldCommand.unwield(build_conn(p), %{"item_name" => "长剑"})
      text = output_text(conn)

      assert text =~ "你没有装备这样东西"
    end

    test "未穿戴护甲时卸下报错" do
      p = player()
      conn = WieldCommand.remove(build_conn(p), %{"item_name" => "铁甲"})
      text = output_text(conn)

      assert text =~ "你没有装备这样东西"
    end

    test "路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("wield 长剑")
      assert parsed.module == WieldCommand
    end
  end

  # ---- wear 中毒检测（对应 LPC wear.c::do_wear/1）----

  @daub_armor_id "wieldtest:daub_cloth"
  @daub_poison_id "wieldtest:daub_poison"

  setup_all do
    Kantele.World.Items.put(@daub_poison_id, %Kalevala.World.Item{
      id: @daub_poison_id,
      name: "剧毒药膏",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %{
        "can_daub" => true,
        "poison_type" => "剧毒",
        "poison_level" => 50,
        "poison_duration" => 300,
        "poison_remain" => 10
      }
    })

    Kantele.World.Items.put(@daub_armor_id, %Kalevala.World.Item{
      id: @daub_armor_id,
      name: "毒甲",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %{"armor_type" => "cloth", "armor" => 10}
    })

    :ok
  end

  describe "wear 带 daub 防具中毒" do
    defp daub_player(skills \\ %{"force" => 10, "poison" => 10}) do
      vitals = %Kantele.Character.Vitals{
        jing: 2000,
        jingli: 2000,
        neili: 9000,
        max_neili: 10000,
        max_jingli: 2000,
        qi: 5000,
        max_qi: 5000
      }

      stats = %Kantele.Character.Stats{
        str: 20,
        dex: 20,
        con: 20,
        int: 20,
        skills: skills,
        mapped: %{},
        performs: MapSet.new(),
        combat_exp: 1000,
        score: 0,
        potential: 100,
        weiwang: 0
      }

      combat = Kantele.Character.Combat.new()

      daub = %{
        "level" => 50,
        "duration" => 300,
        "remain" => 10,
        "id" => "poison:test",
        "name" => "测试毒",
        "who_id" => "another",
        "type" => "剧毒"
      }

      %Kalevala.Character{
        id: "player-1",
        name: "张三",
        pid: self(),
        room_id: "test:room",
        inventory: [
          %Kalevala.World.Item.Instance{
            id: "inst-daub-cloth",
            item_id: @daub_armor_id,
            created_at: DateTime.utc_now(),
            meta: %{"daub" => daub}
          }
        ],
        meta: %Kantele.Character.PlayerMeta{
          vitals: vitals,
          stats: stats,
          combat: combat
        }
      }
    end

    test "穿戴带 daub 的护具（低技能）→ 中毒，daub 被删除" do
      p = daub_player()
      conn = WieldCommand.wear(build_conn(p), %{"item_name" => "毒甲"})

      text = output_text(conn)
      assert text =~ "中毒了"

      updated = conn.private.update_character || conn.character
      cloth_inst = Enum.find(updated.inventory, &(&1.item_id == @daub_armor_id))
      assert cloth_inst.meta["daub"] == nil
    end

    test "穿戴带 daub 的护具（高技能）→ 抵抗，daub 保留" do
      p = daub_player(%{"force" => 200, "poison" => 200})
      conn = WieldCommand.wear(build_conn(p), %{"item_name" => "毒甲"})

      text = output_text(conn)
      assert text =~ "上面带毒"

      updated = conn.private.update_character || conn.character
      cloth_inst = Enum.find(updated.inventory, &(&1.item_id == @daub_armor_id))
      assert cloth_inst.meta["daub"] != nil
    end

    test "穿戴不带 daub 的护具 → 正常穿戴，无中毒" do
      p = daub_player()

      normal_armor = %Kalevala.World.Item{
        id: "wieldtest:normal_cloth",
        name: "普通布衣",
        verbs: [],
        callback_module: Kantele.World.Item,
        meta: %{"armor_type" => "cloth", "armor" => 5}
      }

      Kantele.World.Items.put("wieldtest:normal_cloth", normal_armor)

      p = %{
        p
        | inventory: [
            %Kalevala.World.Item.Instance{
              id: "inst-normal-cloth",
              item_id: "wieldtest:normal_cloth",
              created_at: DateTime.utc_now(),
              meta: %{}
            }
          ]
      }

      conn = WieldCommand.wear(build_conn(p), %{"item_name" => "普通布衣"})
      text = output_text(conn)
      assert text =~ "穿上了一件普通布衣"
      assert text != "中毒了"
    end
  end
end
