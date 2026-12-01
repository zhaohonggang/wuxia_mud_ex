defmodule Kantele.Character.CarryTest do
  @moduledoc """
  GAP #962 前置：非活体角色搬运链路（`Kantele.Character.Carry`）。

  覆盖 LPC `cmds/std/get.c` / `drop.c` / `give.c` 依赖的四个能力：

  1. `living?/1` —— LPC 驱动 efun `living(ob)` 的五种「非活体」来源；
  2. `add/2` / `remove/2` / `find/2` —— `PlayerMeta.carrying` 的增删查；
  3. `mark/2` / `carried_by/1` —— 对应 LPC `environment(ob)` 的反查；
  4. `entry_from/1` —— 把房间角色快照转成 `accept_object` 需要的字段集。
  """

  use ExUnit.Case, async: false

  alias Kantele.Character.Carry
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Vitals

  setup do
    Carry.reset()
    :ok
  end

  # ---- living?/1 ----

  describe "living?/1（LPC living(ob)）" do
    test "普通 NPC 为活体" do
      assert Carry.living?(npc())
    end

    test "combat.dead 为真 → 非活体（NPC 倒下）" do
      npc = npc()
      npc = %{npc | meta: %{npc.meta | combat: %Kantele.Character.Combat{dead: true}}}
      refute Carry.living?(npc)
    end

    test "damage.ghost 为真 → 非活体（Feature.Damage.disable_player）" do
      meta = %PlayerMeta{vitals: Vitals.new(), damage: %{ghost: true}}
      refute Carry.living?(%{id: "p1", name: "甲", meta: meta})
    end

    test "env[\"ghost\"] 为真 → 非活体（玩家死亡幽灵态）" do
      meta = %PlayerMeta{vitals: Vitals.new(), env: %{"ghost" => true}}
      refute Carry.living?(%{id: "p1", name: "甲", meta: meta})
    end

    test "temp[\"block_msg/all\"] == 1 → 非活体（LPC unconcious 同时置位）" do
      meta = %PlayerMeta{vitals: Vitals.new(), temp: %{"block_msg/all" => 1}}
      refute Carry.living?(%{id: "p1", name: "甲", meta: meta})
    end

    test "status 含「尸体」且 StatusTracker 未启动时不误判" do
      # StatusTracker 未启动 → dead?/1 降级 false；status 文本本身不参与判定，
      # 与 LPC `is_character()` 仍为真的尸体由 accept 的 `is_corpse()` 门负责。
      assert Carry.living?(%{id: "npc:x", name: "甲", meta: %NonPlayerMeta{}, status: "甲"})
    end

    test "非 map 输入 → false" do
      refute Carry.living?(nil)
      refute Carry.living?("字符串")
    end

    test "non_living?/1 是反向便捷谓词" do
      meta = %PlayerMeta{vitals: Vitals.new(), damage: %{ghost: true}}
      assert Carry.non_living?(%{id: "p1", name: "甲", meta: meta})
      refute Carry.non_living?(npc())
    end
  end

  # ---- 反查表（environment(ob)） ----

  describe "mark/2 · carried_by/1 · unmark/1" do
    test "登记后可反查携带者" do
      assert :ok = Carry.mark(%{id: "npc:woman", name: "韦春芳"}, %{id: "p1", name: "甲"})
      assert %{id: "p1", name: "甲"} = Carry.carried_by("npc:woman")
      assert Carry.carried?("npc:woman")
    end

    test "未登记返回 nil" do
      assert Carry.carried_by("npc:nobody") == nil
      refute Carry.carried?("npc:nobody")
    end

    test "unmark 解除登记" do
      Carry.mark(%{id: "npc:woman"}, %{id: "p1"})
      assert :ok = Carry.unmark("npc:woman")
      refute Carry.carried?("npc:woman")
    end

    test "缺 id 的输入不写表（防御）" do
      assert :ok = Carry.mark(%{name: "无 id"}, %{id: "p1"})
      assert :ok = Carry.mark(%{id: "npc:woman"}, %{name: "无 id"})
      refute Carry.carried?("npc:woman")
    end
  end

  # ---- 携带者侧列表 ----

  describe "add/2 · remove/2 · find/2" do
    test "add 同时写 meta.carrying 与反查表" do
      character = player()
      entry = entry()

      character = Carry.add(character, entry)

      assert [^entry] = Carry.carrying(character)
      assert %{id: "player:test"} = Carry.carried_by("npc:woman")
    end

    test "同 id 重复 add 只保留一条" do
      character = player() |> Carry.add(entry()) |> Carry.add(entry(%{name: "新名字"}))

      assert [single] = Carry.carrying(character)
      assert single.name == "新名字"
    end

    test "remove 清列表与反查表" do
      character = player() |> Carry.add(entry())
      character = Carry.remove(character, "npc:woman")

      assert Carry.carrying(character) == []
      refute Carry.carried?("npc:woman")
    end

    test "find 支持 id / 全名 / 名字片段（LPC present 的宽松版）" do
      character = player() |> Carry.add(entry())

      assert %{id: "npc:woman"} = Carry.find(character, "npc:woman")
      assert %{id: "npc:woman"} = Carry.find(character, "韦春芳")
      assert %{id: "npc:woman"} = Carry.find(character, "春芳")
      assert Carry.find(character, "不存在") == nil
      assert Carry.find(character, "") == nil
    end

    test "carrying/1 对缺字段的裁剪 map 安全降级为 []" do
      assert Carry.carrying(%{id: "p1", meta: %{}}) == []
      assert Carry.carrying(%{}) == []
      assert Carry.carrying(nil) == []
    end
  end

  # ---- entry_from/1 ----

  describe "entry_from/1" do
    test "取齐 accept_object 需要的字段" do
      npc = npc()
      entry = Carry.entry_from(npc)

      assert entry.id == "npc:woman"
      assert entry.name == "韦春芳"
      assert entry.gender == "女性"
      assert entry.age == 20
      assert entry.per == 30
      assert entry.born_family == "没有"
      assert entry.userp == false
      assert entry.weight == 1_000_000
    end

    test "sex 两种写法归一（扁平 sex/xxx 与嵌套 map）" do
      npc = npc(%{env: %{"sex/欧阳克" => 2, "sex/times" => 1}})
      entry = Carry.entry_from(npc)

      assert Carry.sex_count(entry, "欧阳克") == 2
      assert Carry.sex_count(entry, "times") == 1

      npc = npc(%{env: %{"sex" => %{"欧阳克" => 3}}})
      assert Carry.sex_count(Carry.entry_from(npc), "欧阳克") == 3
    end

    test "sex_count 缺省 0" do
      assert Carry.sex_count(Carry.entry_from(npc()), "欧阳克") == 0
      assert Carry.sex_count(%{}, "欧阳克") == 0
    end

    test "非 map 输入返回空 map（不崩）" do
      assert Carry.entry_from(nil) == %{}
    end
  end

  # ---- 重量 ----

  describe "heavy?/1（LPC query_weight() > 20000）" do
    test "角色恒为重（fighter.c:11 set_weight(1000000)）" do
      assert Carry.heavy?(entry())
    end

    test "显式给出轻体重时走轻分支" do
      refute Carry.heavy?(entry(%{weight: 100}))
    end

    test "缺 weight 时按角色默认重" do
      assert Carry.heavy?(%{})
    end
  end

  # ---- fixtures ----

  defp entry(overrides \\ %{}) do
    Map.merge(
      %{
        id: "npc:woman",
        name: "韦春芳",
        pid: nil,
        gender: "女性",
        age: 20,
        per: 30,
        userp: false,
        born_family: "没有",
        family_name: nil,
        sex: %{},
        weight: 1_000_000,
        status: nil
      },
      overrides
    )
  end

  defp player do
    %Kalevala.Character{
      id: "player:test",
      name: "测试玩家",
      room_id: "city:kedian",
      inventory: [],
      meta: %PlayerMeta{vitals: Vitals.new()}
    }
  end

  defp npc(overrides \\ %{}) do
    meta = %NonPlayerMeta{
      vitals: Vitals.new(),
      gender: Map.get(overrides, :gender, "女性"),
      age: Map.get(overrides, :age, 20),
      env: Map.get(overrides, :env, %{}),
      family: Map.get(overrides, :family, %{born_family: "没有"}),
      stats: %Kantele.Character.Stats{per: Map.get(overrides, :per, 30)}
    }

    %Kalevala.Character{
      id: "npc:woman",
      name: "韦春芳",
      room_id: "city:lichunyuan",
      inventory: [],
      meta: meta
    }
  end
end
