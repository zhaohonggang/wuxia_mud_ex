defmodule Kantele.Character.CombatWantKillTest do
  use ExUnit.Case, async: true

  alias Kantele.Character.Combat

  test "clear_ahinfo/query_ahinfo/put_ahinfo 缓冲区" do
    combat = Combat.new()
    assert Combat.query_ahinfo(combat) == ""

    combat = Combat.put_ahinfo(combat, "毒素发作！\n")
    assert Combat.query_ahinfo(combat) == "毒素发作！\n"

    combat = Combat.put_ahinfo(combat, "断肠草发作！\n")
    assert Combat.query_ahinfo(combat) == "毒素发作！\n断肠草发作！\n"

    combat = Combat.clear_ahinfo(combat)
    assert Combat.query_ahinfo(combat) == ""
  end

  test "want_kill/is_killing? 单向敌意标记" do
    combat = Combat.new()
    refute Combat.is_killing?(combat, "npc:1")

    combat = Combat.want_kill(combat, "npc:1")
    assert Combat.is_killing?(combat, "npc:1")
    refute Combat.is_killing?(combat, "npc:2")

    # 重复添加不重复
    combat = Combat.want_kill(combat, "npc:1")
    assert MapSet.size(combat.wants_to_kill) == 1
  end

  test "kill_ob 在目标 combat 上建立敌对关系（add_enemy 语义）" do
    target_combat = Combat.new()
    attacker_ref = %{id: "attacker:1", pid: self(), name: "张三", room_id: "room:1"}

    target_combat = Combat.kill_ob(target_combat, attacker_ref)

    assert Combat.enemy?(target_combat, "attacker:1")
    assert Combat.fighting?(target_combat)
    assert length(target_combat.enemies) == 1
    assert hd(target_combat.enemies).name == "张三"
  end

  test "kill_ob 重复添加同一攻击者不重复条目" do
    target_combat = Combat.new()
    attacker_ref = %{id: "attacker:1", pid: self(), name: "张三", room_id: "room:1"}

    target_combat = Combat.kill_ob(target_combat, attacker_ref)
    target_combat = Combat.kill_ob(target_combat, attacker_ref)

    assert length(target_combat.enemies) == 1
    assert Combat.fighting?(target_combat)
  end

  test "new/0 ahinfo 和 wants_to_kill 默认值" do
    combat = Combat.new()
    assert combat.ahinfo == ""
    assert MapSet.size(combat.wants_to_kill) == 0
  end
end
