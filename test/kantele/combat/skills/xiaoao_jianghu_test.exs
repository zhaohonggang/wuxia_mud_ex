defmodule Kantele.Combat.Skills.XiaoaoJianghuTest do
  @moduledoc """
  笑傲江湖曲「xiaoao-jianghu」do_effect 系列 EX 移植测试。

  对照 `kungfu/skill/xiaoao-jianghu.c`：
  - do_effect/3(conn, character, jifa)：lvl < 100 return；jifa 非 chuixiao/tanqin
    也 return（对应 LPC `previous_object()` 判定）
  - 单人演奏：目标 temp 记录 `xajh/xiao|qin`（时间）、`xajh/player`、
    `xajh/player_name`，提示「你听了…的曲子，觉得非常的慷慨豪迈。」
  - 双人合奏（目标 30 秒内被另一人演奏过、无 powerup）：
    `min(lvl, 目标 force)/6` 的 apply/attack+dodge，`xajh/powerup` 标记，
    lvl/2 秒后到期回收，提示「…合奏的笑傲江湖，只觉得心潮澎湃，充满了力量。」
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Combat.Skills.XiaoaoJianghu
  alias Kantele.Character.Combat
  alias Kantele.Character.Stats
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Vitals
  alias Kalevala.Character

  @skill_id "xiaoao-jianghu"
  @room "test:room"

  defp stats(overrides \\ %{}) do
    base = %Stats{
      str: 25,
      dex: 25,
      con: 25,
      int: 25,
      combat_exp: 100_000,
      skills: %{@skill_id => 300, "force" => 300},
      mapped: %{"force" => "force"},
      prepared: %{"force" => "force"},
      performs: MapSet.new([@skill_id])
    }

    if map_size(overrides) == 0 do
      base
    else
      Kernel.struct(Stats, Map.merge(Map.from_struct(base), overrides))
    end
  end

  defp vitals() do
    %Vitals{qi: 1500, max_qi: 1500, jing: 1500, max_jing: 1500, neili: 1500, max_neili: 3000}
  end

  defp build(overrides \\ []) do
    %Character{
      id: Keyword.get(overrides, :id, "player-1"),
      name: Keyword.get(overrides, :name, "张三"),
      pid: self(),
      room_id: @room,
      meta: %PlayerMeta{
        stats: Keyword.get(overrides, :stats, stats()),
        vitals: Keyword.get(overrides, :vitals, vitals()),
        combat: Keyword.get(overrides, :combat, %Combat{enemies: [], dead: false}),
        temp: Keyword.get(overrides, :temp, %{})
      }
    }
  end

  defp conn_with_targets(character, targets) do
    conn = build_conn(character)
    %{conn | private: %{conn.private | room: %{characters: targets}}}
  end

  defp publishes(result) do
    Enum.filter(result.private.channel_changes, fn
      {:publish, "rooms:" <> @room, _, _, _} -> true
      _ -> false
    end)
  end

  defp publish_texts(result) do
    Enum.map(publishes(result), fn {:publish, _ch, event, _opts, _fun} ->
      event.data.text |> IO.iodata_to_binary()
    end)
  end

  # ---------------------------------------------------------------------------
  # 门栓
  # ---------------------------------------------------------------------------

  describe "do_effect/3：门栓" do
    test "lvl < 100 → 空操作" do
      character = build(stats: stats(%{skills: %{@skill_id => 99}}))
      conn = conn_with_targets(character, [build(id: "t1", name: "李四")])

      result = XiaoaoJianghu.do_effect(conn, character, "tanqin-jifa")

      assert result == conn
    end

    test "jifa 非 chuixiao/tanqin → 空操作（LPC previous_object 不匹配）" do
      character = build()
      conn = conn_with_targets(character, [build(id: "t1", name: "李四")])

      result = XiaoaoJianghu.do_effect(conn, character, "guzheng-jifa")

      assert result == conn
    end

    test "do_effect/2（无 jifa 上下文）→ 空操作" do
      character = build()
      conn = conn_with_targets(character, [build(id: "t1", name: "李四")])

      result = XiaoaoJianghu.do_effect(conn, character)

      assert result == conn
    end
  end

  # ---------------------------------------------------------------------------
  # 单人演奏
  # ---------------------------------------------------------------------------

  describe "do_effect/3：单人演奏" do
    test "目标首次听曲 → 「慷慨豪迈」提示，且只广播 1 条" do
      character = build()
      target = build(id: "t1", name: "李四")
      conn = conn_with_targets(character, [target])

      result = XiaoaoJianghu.do_effect(conn, character, "chuixiao-jifa")

      texts = publish_texts(result)
      assert Enum.any?(texts, &(&1 =~ "你听了张三的曲子，觉得非常的慷慨豪迈。"))
      assert length(publishes(result)) == 1
    end

    test "目标已有 powerup → 仍走单人分支（不重复加合奏加成）" do
      character = build()
      target = build(id: "t1", name: "李四", temp: %{"xajh/powerup" => 1})
      conn = conn_with_targets(character, [target])

      result = XiaoaoJianghu.do_effect(conn, character, "tanqin-jifa")

      texts = publish_texts(result)
      assert Enum.any?(texts, &(&1 =~ "觉得非常的慷慨豪迈"))
      refute Enum.any?(texts, &(&1 =~ "合奏的笑傲江湖"))
    end

    test "同一演奏者重复演奏（player == 自己）→ 单人分支" do
      character = build()
      now = System.system_time(:second)

      target =
        build(
          id: "t1",
          name: "李四",
          temp: %{"xajh/qin" => now, "xajh/player" => "player-1"}
        )

      conn = conn_with_targets(character, [target])

      result = XiaoaoJianghu.do_effect(conn, character, "chuixiao-jifa")

      texts = publish_texts(result)
      assert Enum.any?(texts, &(&1 =~ "觉得非常的慷慨豪迈"))
      refute Enum.any?(texts, &(&1 =~ "合奏的笑傲江湖"))
    end

    test "自身不作为目标" do
      character = build()
      target = build(id: "player-1", name: "张三")
      conn = conn_with_targets(character, [target])

      result = XiaoaoJianghu.do_effect(conn, character, "tanqin-jifa")

      assert publishes(result) == []
    end
  end

  # ---------------------------------------------------------------------------
  # 双人合奏
  # ---------------------------------------------------------------------------

  describe "do_effect/3：双人合奏" do
    test "30 秒内被他人演奏过 → 「合奏的笑傲江湖」提示" do
      character = build()
      now = System.system_time(:second)

      target =
        build(
          id: "t1",
          name: "李四",
          temp: %{
            "xajh/qin" => now,
            "xajh/player" => "other-1",
            "xajh/player_name" => "琴师"
          }
        )

      conn = conn_with_targets(character, [target])

      result = XiaoaoJianghu.do_effect(conn, character, "chuixiao-jifa")

      texts = publish_texts(result)
      assert Enum.any?(texts, &(&1 =~ "你听了张三和琴师合奏的笑傲江湖，只觉得心潮澎湃，充满了力量。"))
      refute Enum.any?(texts, &(&1 =~ "觉得非常的慷慨豪迈"))
    end

    test "上次演奏超过 30 秒 → 回到单人分支" do
      character = build()
      long_ago = System.system_time(:second) - 31

      target =
        build(
          id: "t1",
          name: "李四",
          temp: %{
            "xajh/qin" => long_ago,
            "xajh/player" => "other-1",
            "xajh/player_name" => "琴师"
          }
        )

      conn = conn_with_targets(character, [target])

      result = XiaoaoJianghu.do_effect(conn, character, "chuixiao-jifa")

      texts = publish_texts(result)
      assert Enum.any?(texts, &(&1 =~ "觉得非常的慷慨豪迈"))
      refute Enum.any?(texts, &(&1 =~ "合奏的笑傲江湖"))
    end
  end

  # ---------------------------------------------------------------------------
  # 加成数值与到期事件
  # ---------------------------------------------------------------------------

  describe "powerup_amount/2" do
    test "min(lvl, force) / 6" do
      assert XiaoaoJianghu.powerup_amount(300, 120) == 20
      assert XiaoaoJianghu.powerup_amount(300, 900) == 50
      assert XiaoaoJianghu.powerup_amount(120, 300) == 20
    end
  end

  describe "remove_effect_event/2" do
    test "到期事件撤掉 attack/dodge 加成，延迟 lvl/2 秒" do
      {event, delay} = XiaoaoJianghu.remove_effect_event(300, 20)

      assert event.topic == "combat/buff-expire"
      assert event.data.key == "xajh/powerup"
      assert event.data.applies == %{attack: -20, dodge: -20}
      assert event.data.message == "你的心情渐渐的平息下来。\n"
      assert delay == 150_000
    end

    test "lvl 很小时延迟至少 1 秒" do
      {_event, delay} = XiaoaoJianghu.remove_effect_event(1, 0)
      assert delay == 1_000
    end
  end
end
