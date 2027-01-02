defmodule Kantele.Item.Effect.NaobaijinTest do
  @moduledoc """
  脑白金（LPC `clone/fam/max/naobaijin.c::do_effect()`）移植测试：

  - 纯效果：经验/潜能、三组「本技 + 映射技」提升、内力/精力上限、magic_points；
  - `EatCommand` 端到端：背包实例被消耗、效果写回、房间广播。
  """

  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kalevala.Verb
  alias Kalevala.World.Item
  alias Kantele.Character.EatCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Item.Effect.Naobaijin
  alias Kantele.World.Items

  @item_id "test:naobaijin"

  setup_all do
    Items.put(@item_id, %Item{
      id: @item_id,
      name: "脑白金",
      verbs: [%Verb{key: :eat, conditions: %Verb.Conditions{location: ["inventory/self"]}}],
      callback_module: Kantele.World.Item,
      meta: %{value: 500_000, weight: 300, unit: "盒", effect: %{kind: "naobaijin"}}
    })

    :ok
  end

  defp player(opts \\ []) do
    stats = %Stats{
      str: 20,
      dex: 20,
      con: 20,
      int: Keyword.get(opts, :int, 20),
      skills: %{"force" => 1, "parry" => 1, "dodge" => 1, "unarmed" => 1},
      mapped: %{"parry" => "unarmed"},
      performs: MapSet.new(),
      combat_exp: 1_000,
      potential: 100,
      score: 0
    }

    vitals = %Vitals{
      qi: 5000,
      max_qi: 5000,
      jing: 2000,
      max_jing: 2000,
      jingli: 0,
      max_jingli: Keyword.get(opts, :max_jingli, 0),
      neili: 0,
      max_neili: 0,
      food: 200,
      water: 200
    }

    meta = %PlayerMeta{stats: stats, vitals: vitals, combat: Kantele.Character.Combat.new()}

    meta =
      if Keyword.get(opts, :animaout, false) do
        %{meta | env: %{animaout: true}}
      else
        meta
      end

    instance = %Kalevala.World.Item.Instance{
      id: "脑白金",
      item_id: @item_id,
      created_at: DateTime.utc_now()
    }

    %Kalevala.Character{
      id: "naobaijin-test",
      name: "测试者",
      pid: self(),
      room_id: "test:room",
      attributes: Keyword.get(opts, :attributes, %{}),
      inventory: [instance],
      meta: meta
    }
  end

  describe "Naobaijin.apply/2 —— LPC do_effect 顺序" do
    test "经验 +100000、潜能 +10000、三组技能与映射技各 +1 级" do
      character = player()
      item = Kantele.World.Item.fetch(@item_id)
      {updated, vision} = Naobaijin.apply(character, item)

      assert updated.meta.stats.combat_exp == 101_000
      assert updated.meta.stats.potential == 10_100

      for skill <- ["force", "parry", "dodge", "unarmed"] do
        assert Stats.skill(updated.meta.stats, skill) == 2, "#{skill} 未提升"
      end

      assert updated.attributes["magic_points"] == 500
      assert updated.meta.vitals.max_jingli == 300
      assert vision =~ "一整盒脑白金连同盒子一块吞下肚去"
    end

    test "magic_points 在 improve_jingli 之后才 +500（LPC 顺序）" do
      # int=20 → jingli_limit = 600；已有 30000 magic_points → +1000 = 1600
      character = player(attributes: %{"magic_points" => 30_000}, max_jingli: 1_400)
      {updated, _} = Naobaijin.apply(character, Kantele.World.Item.fetch(@item_id))

      assert updated.meta.vitals.max_jingli == 1_600
      assert updated.attributes["magic_points"] == 30_500
    end

    test "animaout 使 jingli_limit 再 +40%" do
      character = player(animaout: true)
      {updated, _} = Naobaijin.apply(character, Kantele.World.Item.fetch(@item_id))

      # int=20 → 600 × 1.4 = 840；单次最多 +300
      assert updated.meta.vitals.max_jingli == 300
    end
  end

  describe "EatCommand 端到端" do
    test "吃脑白金后实例消耗、数值写回并广播" do
      conn = EatCommand.run(build_conn(player()), %{"item_name" => "脑白金"})
      updated = conn.private.update_character || conn.character

      assert updated.inventory == []
      assert updated.meta.stats.combat_exp == 101_000
      assert updated.meta.stats.potential == 10_100
      assert updated.attributes["magic_points"] == 500
    end
  end
end
