defmodule Kantele.Character.CombatEvent.ArmorValidDamageTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.Combat
  alias Kantele.Character.CombatEvent
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.Items
  alias Kalevala.World.Item

  @room "test:room"

  # 私有前缀，避免与其他 async 测试文件共用 item id
  @cloth_id "avdtest:cloth_armor"
  @tianjing_id "avdtest:tianjing_armor"
  @daub_armor_id "avdtest:daub_armor"
  @daub_poison_id "avdtest:daub_poison"

  @daub %{
    "level" => 50,
    "duration" => 300,
    "remain" => 10,
    "id" => "poison:avdtest",
    "name" => "测试毒",
    "who_id" => "attacker-1",
    "type" => "剧毒"
  }

  setup_all do
    # 布甲：stable=0，永不磨损（对应 LPC cloth stable=0）
    Items.put(@cloth_id, %Item{
      id: @cloth_id,
      name: "布甲",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %{"armor_type" => "cloth", "armor" => 10, "stable" => 0, "consistence" => 100}
    })

    # 天晶甲：stable>=2 但 material="tian jing"，永不磨损
    Items.put(@tianjing_id, %Item{
      id: @tianjing_id,
      name: "天晶甲",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %{
        "armor_type" => "cloth",
        "armor" => 10,
        "stable" => 5,
        "material" => "tian jing",
        "consistence" => 100
      }
    })

    # 毒甲：stable=5，可磨损；instance meta 带 daub
    Items.put(@daub_armor_id, %Item{
      id: @daub_armor_id,
      name: "毒甲",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %{"armor_type" => "cloth", "armor" => 10, "stable" => 5, "consistence" => 100}
    })

    Items.put(@daub_poison_id, %Item{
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

    :ok
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp published_text(conn) do
    conn.private.channel_changes
    |> Enum.flat_map(fn
      {:publish, _channel, %Kalevala.Event{topic: Kalevala.Event.Message, data: data}, _, _} ->
        [data.text]

      _ ->
        []
    end)
    |> Enum.join("")
  end

  defp victim(overrides \\ %{}) do
    vitals = %Vitals{
      jing: 2000,
      max_jing: 2000,
      jingli: 2000,
      neili: 9000,
      max_neili: 10000,
      max_jingli: 2000,
      qi: 5000,
      max_qi: 5000
    }

    stats = %Stats{
      str: 10,
      dex: 10,
      con: 10,
      int: 10,
      skills: %{"dodge" => 0, "parry" => 0},
      mapped: %{},
      performs: MapSet.new(),
      combat_exp: 0,
      score: 0,
      potential: 0,
      weiwang: 0
    }

    combat = %Combat{
      enemies: [%{id: "attacker-1", pid: self(), name: "攻击者", room_id: @room}],
      # 保证 AttackPlan 决定攻击
      busy: 1,
      equipped: %{}
    }

    character = %Kalevala.Character{
      id: "victim-1",
      name: "受害者",
      pid: self(),
      room_id: @room,
      inventory: [],
      meta: %PlayerMeta{vitals: vitals, stats: stats, combat: combat}
    }

    struct(character, overrides)
  end

  defp attacker_fighter(overrides \\ %{}) do
    %Kantele.Combat.Fighter{
      id: "attacker-1",
      name: "攻击者",
      pid: self(),
      room_id: @room,
      str: 40,
      dex: 40,
      con: 10,
      int: 10,
      combat_exp: 10000,
      skills: %{"sword" => 100},
      raw_skills: %{"sword" => 100},
      mapped: %{},
      applies: %{damage: 80, armor: 0},
      busy: 0,
      jiali: 0,
      neili: 5000,
      max_neili: 10000,
      qi: 5000,
      eff_qi: 5000,
      max_qi: 5000,
      shen: 0,
      no_kill: false,
      is_attacking: false,
      action_flag: 0,
      gender: "男",
      is_npc: false,
      alignment: 0,
      attack_skill: "sword",
      weapon_name: nil,
      weapon_skill_type: nil,
      marks: nil,
      freezing_buff: nil,
      family_name: nil
    }
    |> struct(overrides)
  end

  defp attacker_ref do
    %{id: "attacker-1", pid: self(), name: "攻击者", room_id: @room}
  end

  defp equip_armor(character, item_id, slot \\ :cloth, meta \\ %{}) do
    item = Kantele.World.Item.fetch(item_id)

    instance = %Kalevala.World.Item.Instance{
      id: "inst-#{item_id}",
      item_id: item_id,
      created_at: DateTime.utc_now(),
      meta: meta
    }

    snapshot = %{
      name: item.name,
      item_id: item_id,
      instance: instance,
      armor: Map.get(item.meta, :armor) || 0,
      prop: Map.get(item.meta, :armor_prop),
      consistence:
        Map.get(instance.meta, "consistence") ||
          Map.get(item.meta, :consistence) || 100
    }

    combat = Combat.equip(character.meta.combat, slot, snapshot)
    %{character | meta: %{character.meta | combat: combat}}
  end

  defp incoming(conn, attacker_fighter) do
    event = %Kalevala.Event{
      from_pid: self(),
      topic: "combat/incoming",
      data: %{attacker: attacker_ref(), fighter: attacker_fighter}
    }

    CombatEvent.incoming(conn, event)
  end

  describe "consistence 门槛（不扣耐久）" do
    test "stable=0 布甲：命中后 consistence 不变" do
      p =
        victim()
        |> equip_armor(@cloth_id, :cloth)

      conn = incoming(build_conn(p), attacker_fighter())
      updated = conn.private.update_character || conn.character

      cloth = Map.get(updated.meta.combat.equipped, :cloth)
      assert cloth != nil
      assert cloth.consistence == 100
    end

    test "material='tian jing'：命中后 consistence 不变" do
      p =
        victim()
        |> equip_armor(@tianjing_id, :cloth)

      conn = incoming(build_conn(p), attacker_fighter())
      updated = conn.private.update_character || conn.character

      tj = Map.get(updated.meta.combat.equipped, :cloth)
      assert tj != nil
      assert tj.consistence == 100
    end
  end

  describe "daub 毒钩（空手命中）" do
    test "攻击者空手、护甲带 daub → 受害者中毒，daub 被删除" do
      p =
        victim()
        |> equip_armor(@daub_armor_id, :cloth, %{"daub" => @daub})

      conn = incoming(build_conn(p), attacker_fighter(weapon_name: nil))
      IO.inspect(output_text(conn) <> published_text(conn), label: "DAUB_UNPOISONED_TEXT")

      text = output_text(conn) <> published_text(conn)
      assert text =~ "中毒了" or text =~ "不对劲"

      updated = conn.private.update_character || conn.character
      cloth = Map.get(updated.meta.combat.equipped, :cloth)
      assert cloth != nil
      assert Map.get(cloth.instance.meta, "daub") == nil
    end

    test "攻击者有武器、护甲带 daub → 受害者不中毒，daub 保留" do
      p =
        victim()
        |> equip_armor(@daub_armor_id, :cloth, %{"daub" => @daub})

      conn = incoming(build_conn(p), attacker_fighter(weapon_name: "长剑"))

      text = output_text(conn) <> published_text(conn)
      refute text =~ "中毒了"
      refute text =~ "不对劲"

      updated = conn.private.update_character || conn.character
      cloth = Map.get(updated.meta.combat.equipped, :cloth)
      assert cloth != nil
      assert Map.get(cloth.instance.meta, "daub") != nil
    end
  end
end
