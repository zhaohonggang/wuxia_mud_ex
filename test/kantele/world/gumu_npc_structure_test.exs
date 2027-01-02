defmodule Kantele.World.GumuNpcStructureTest do
  @moduledoc """
  GAP #1005 古墓 NPC 结构项定向测试：
  
    1. li/lin/longnv/yang 的 LPC `set_temp("apply/*")` → `combat.temp`；
    2. 杨过 `couple/id` / `couple/name`（含父 map）逐字落位；
    3. 杨过 `inherit F_GUARDER` 的门派与默认拒绝文案；
    4. 小龙女 `inherit F_COAGENT` 在 ex 已由 `Coagent.is_coagent?/1` 覆盖，
       且 LPC 未配置 `coagents` 召唤名单，故无需新增数据。
  
  全局 `static/sadly` 写入器属 #1005a（Task #1342），不在本测试范围。
  """

  use ExUnit.Case, async: true

  alias Kantele.Npc.Coagent
  alias Kantele.Npc.Guarder
  alias Kantele.World.Loader

  @applies %{
    attack: 150,
    defense: 150,
    damage: 100,
    unarmed_damage: 100,
    armor: 200
  }

  setup_all do
    world = Kantele.World.TestWorld.load()

    %{
      li: find(world, "李莫愁"),
      lin: find(world, "林朝英"),
      longnv: find(world, "小龙女"),
      yang: find(world, "杨过")
    }
  end

  defp find(world, name) do
    Enum.find(world.characters, fn c ->
      c.name == name and c.meta.zone_id == "clone_lib"
    end)
  end

  test "四名古墓 NPC 的 apply/* 五键进入 combat.temp", ctx do
    for key <- [:li, :lin, :longnv, :yang] do
      npc = ctx[key]
      temp = npc.meta.combat.temp

      for {field, value} <- @applies do
        assert Map.get(temp, field) == value,
               "#{npc.name}.combat.temp.#{field} 应为 #{value}"
      end
    end
  end

  test "combat_config.apply 同步保留 LPC 原始五键", ctx do
    for key <- [:li, :lin, :longnv, :yang] do
      assert Map.take(ctx[key].meta.combat_config.apply, Map.keys(@applies)) == @applies
    end
  end

  test "杨过 couple/id|name 与父 map 逐字落位", %{yang: yang} do
    assert yang.meta.env["couple/id"] == "xiao longnv"
    assert yang.meta.env["couple/name"] == "小龙女"
    assert yang.meta.env["couple"] == %{id: "xiao longnv", name: "小龙女"}
  end

  test "杨过 F_GUARDER：门派与 LPC 默认两句拒绝文案", %{yang: yang} do
    guarder = yang.meta.guarder

    assert Guarder.is_guarder?(yang)
    assert guarder.family == "古墓派"

    refuse_other = "{npc}伸手拦住{name}道：对不起，不是我们古墓派的人不得入内！"
    refuse_carry = "{npc}对{name}喝道：你背的是谁？还不快快放下！"

    assert guarder.msgs.refuse_other == refuse_other
    assert guarder.msgs.refuse_carry == refuse_carry

    assert Guarder.permit_pass(%{
             my_family: "古墓派",
             guest_family: "全真派",
             msgs: guarder.msgs
           }) == {:deny, refuse_other}

    assert Guarder.permit_pass(%{
             my_family: "古墓派",
             guest_family: "古墓派",
             guest_born_family: "古墓派",
             carried_families: ["全真派"],
             msgs: guarder.msgs
           }) == {:deny, refuse_carry}
  end

  test "杨过 guarder/env 在房间快照 Meta.trim 后保留", %{yang: yang} do
    trimmed = Kalevala.Meta.Trim.trim(yang.meta)

    assert trimmed.guarder == yang.meta.guarder
    assert trimmed.env["couple/id"] == "xiao longnv"
  end

  test "小龙女 F_COAGENT 已由引擎覆盖且无 coagents 召唤名单", %{longnv: longnv} do
    assert Coagent.is_coagent?(longnv)
    assert is_nil(longnv.meta.coagents)
  end
end
