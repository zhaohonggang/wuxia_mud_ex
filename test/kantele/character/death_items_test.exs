defmodule Kantele.Character.DeathItemsTest do
  @moduledoc """
  Task #1411：`death = { items, quest, once }` 条件掉落。

  对应 LPC `d/death/npc/{baihu,qinglong,xuanwu,zhuque}.c::die()`：

      if (objectp(me = query_last_damage_from()) &&
          me->query("wang_get/虎骨") && me->query("wang_get/虎皮") && userp(me))
      { gu->move(me); pi->move(me);
        me->delete("wang_get/虎骨", 1); me->delete("wang_get/虎皮", 1); … }

  - `quest` 在办 ←→ LPC `wang_get/*` 已由阎罗 do_accept 置位；
  - `once` 每件只掉一次 ←→ LPC 掉后 `delete("wang_get/…")`；
  - 只对玩家生效 ←→ LPC `userp(me)`。
  """

  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.Combat
  alias Kantele.Character.CombatEvent
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Quest

  @quest "hell_quest/锁阳丹"

  defp player(opts \\ []) do
    stats =
      Stats.new()
      |> struct(
        Keyword.merge(
          [str: 20, dex: 20, con: 20, int: 20, skills: %{}, potential: 100],
          Keyword.get(opts, :stats, [])
        )
      )

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: self(),
      room_id: "test:room",
      meta: %PlayerMeta{
        vitals: Vitals.new(),
        stats: stats,
        combat: Combat.new(),
        quests: Keyword.get(opts, :quests)
      }
    }
  end

  # 模拟「已接受锁阳丹任务」
  defp with_suoyangdan(character) do
    {:ok, quests} =
      Quest.set_todo(Quest.new(), %{
        file: @quest,
        kill: [],
        item: ~w(longdan hugu yumao jiake)
      })

    %{character | meta: %{character.meta | quests: quests}}
  end

  defp kill(character, death_items, victim_id \\ "death:baihu") do
    conn =
      CombatEvent.enemy_died(build_conn(character), %{
        topic: "combat/enemy-died",
        data: %{
          id: victim_id,
          exp: 5,
          potential: 2,
          death_items: death_items
        }
      })

    conn.private.update_character || conn.character
  end

  defp item_ids(character), do: Enum.map(character.inventory, & &1.item_id)

  @baihu %{items: ["death:hugu", "death:hupi"], quest: @quest, once: true}

  test "任务在办：击杀白虎掉虎骨+虎皮各一件" do
    c = player() |> with_suoyangdan() |> kill(@baihu)

    assert "death:hugu" in item_ids(c)
    assert "death:hupi" in item_ids(c)
  end

  test "once=true：同一任务周期内重复击杀不再掉（LPC delete wang_get/*）" do
    c =
      player()
      |> with_suoyangdan()
      |> kill(@baihu)
      |> kill(@baihu)
      |> kill(@baihu)

    assert Enum.count(item_ids(c), &(&1 == "death:hugu")) == 1
    assert Enum.count(item_ids(c), &(&1 == "death:hupi")) == 1
  end

  test "任务不在办：不掉（对应 wang_get/* 未置位）" do
    c = player() |> kill(@baihu)

    refute "death:hugu" in item_ids(c)
    refute "death:hupi" in item_ids(c)
  end

  test "无 quest 配置的 death_items：无条件掉落，且每杀都掉" do
    cfg = %{items: ["death:jiake"], quest: nil, once: false}

    c = player() |> kill(cfg, "death:xuanwu") |> kill(cfg, "death:xuanwu")

    assert Enum.count(item_ids(c), &(&1 == "death:jiake")) == 2
  end

  test "不同神兽的 once 标记互不干扰" do
    c =
      player()
      |> with_suoyangdan()
      |> kill(%{items: ["death:jiake"], quest: @quest, once: true}, "death:xuanwu")
      |> kill(%{items: ["death:yumao"], quest: @quest, once: true}, "death:zhuque")
      |> kill(%{items: ["death:jiake"], quest: @quest, once: true}, "death:xuanwu")

    assert Enum.count(item_ids(c), &(&1 == "death:jiake")) == 1
    assert Enum.count(item_ids(c), &(&1 == "death:yumao")) == 1
  end

  test "death_items 为 nil（普通 NPC）：背包不变" do
    c = player() |> kill(nil)

    assert item_ids(c) == []
  end
end
