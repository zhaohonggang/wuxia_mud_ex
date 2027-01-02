defmodule Kantele.Character.CombatPunishCountTest do
  @moduledoc """
  T1：combat/need_punish + combat/today 计数与清除（LPC combatd.c 打晕/杀人计数）

  覆盖：
  - 首次杀人：today 初始化，未达阈值不设 need_punish
  - 同一人第 3 次 → need_punish = "这厮逼人太甚，真是岂有此理！"
  - 当日第 9 次 → need_punish = "丧尽天良，大肆屠戮，罪无可恕！"
  - 跨天重置：which_day 变更后计数清零
  - 巫师凶手：不累计、不设 need_punish
  - 非玩家凶手：不累计
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Event
  alias Kantele.Character.Combat
  alias Kantele.Character.CombatEvent
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  defp player(overrides \\ []) do
    stats =
      Stats.new()
      |> Map.put(:combat_exp, Keyword.get(overrides, :combat_exp, 100_000))

    meta = %PlayerMeta{
      vitals: Vitals.new(),
      stats: stats,
      combat: Combat.new(),
      env: Keyword.get(overrides, :env, %{})
    }

    %Kalevala.Character{
      id: Keyword.get(overrides, :id, "player:killer"),
      name: Keyword.get(overrides, :name, "杀手"),
      pid: self(),
      room_id: "z:room",
      attributes: Keyword.get(overrides, :attributes, %{}),
      meta: meta
    }
  end

  defp conn(character), do: build_conn(character)

  # put_character/2 只写 conn.private.update_character，不改 conn.character。
  # 读更新后的角色必须从 conn.private.update_character 取。
  defp updated_char(conn) do
    conn.private.update_character || conn.character
  end

  defp punish_count_event(victim_id) do
    %Event{
      from_pid: self(),
      topic: "combat/punish-count",
      data: %{victim_id: victim_id, victim_name: "受害者"}
    }
  end

  describe "today 计数累计" do
    test "首次杀人：today 初始化，victim_count=1，total_count=1，无 need_punish" do
      c = player()
      conn = CombatEvent.punish_count(conn(c), punish_count_event("player:victim-a"))

      today = updated_char(conn).meta.env["combat/today"]
      assert today == %{"which_day" => td(), "total_count" => 1, "player:victim-a" => 1}
      refute Map.has_key?(updated_char(conn).meta.env, "combat/need_punish")
    end

    test "同一人再杀：victim_count 递增，total_count 递增" do
      c =
        player(
          env: %{
            "combat/today" => %{"which_day" => td(), "total_count" => 1, "player:victim-a" => 1}
          }
        )

      conn = CombatEvent.punish_count(conn(c), punish_count_event("player:victim-a"))

      today = updated_char(conn).meta.env["combat/today"]
      assert today["player:victim-a"] == 2
      assert today["total_count"] == 2
    end

    test "不同受害者：各自 victim_count 独立，total_count 累加" do
      c =
        player(
          env: %{
            "combat/today" => %{"which_day" => td(), "total_count" => 1, "player:victim-a" => 1}
          }
        )

      conn = CombatEvent.punish_count(conn(c), punish_count_event("player:victim-b"))

      today = updated_char(conn).meta.env["combat/today"]
      assert today["player:victim-a"] == 1
      assert today["player:victim-b"] == 1
      assert today["total_count"] == 2
    end
  end

  describe "need_punish 阈值" do
    test "同一人第 2 次：未达阈值，不设 need_punish" do
      c =
        player(
          env: %{
            "combat/today" => %{"which_day" => td(), "total_count" => 1, "player:victim-a" => 1}
          }
        )

      conn = CombatEvent.punish_count(conn(c), punish_count_event("player:victim-a"))

      refute Map.has_key?(updated_char(conn).meta.env, "combat/need_punish")
    end

    test "同一人第 3 次：need_punish = \"这厮逼人太甚，真是岂有此理！\"" do
      c =
        player(
          env: %{
            "combat/today" => %{"which_day" => td(), "total_count" => 2, "player:victim-a" => 2}
          }
        )

      conn = CombatEvent.punish_count(conn(c), punish_count_event("player:victim-a"))

      assert updated_char(conn).meta.env["combat/need_punish"] ==
               "这厮逼人太甚，真是岂有此理！"
    end

    test "当日第 9 次（不同受害者）：need_punish = \"丧尽天良，大肆屠戮，罪无可恕！\"" do
      today =
        Enum.reduce(1..8, %{"which_day" => td(), "total_count" => 8}, fn i, acc ->
          Map.put(acc, "player:victim-#{i}", 1)
        end)

      c = player(env: %{"combat/today" => today})
      conn = CombatEvent.punish_count(conn(c), punish_count_event("player:victim-9"))

      assert updated_char(conn).meta.env["combat/need_punish"] ==
               "丧尽天良，大肆屠戮，罪无可恕！"
    end

    test "总次数已超 8 但同一人未超 2：以总次数阈值优先（后设覆盖先设）" do
      today = %{"which_day" => td(), "total_count" => 8, "player:victim-a" => 1}
      c = player(env: %{"combat/today" => today})
      conn = CombatEvent.punish_count(conn(c), punish_count_event("player:victim-a"))

      assert updated_char(conn).meta.env["combat/need_punish"] ==
               "丧尽天良，大肆屠戮，罪无可恕！"
    end

    test "已有 need_punish 且本次不触发新阈值：保留原值" do
      c =
        player(
          env: %{
            "combat/today" => %{"which_day" => td(), "total_count" => 2, "player:victim-a" => 1},
            "combat/need_punish" => "这厮逼人太甚，真是岂有此理！"
          }
        )

      conn = CombatEvent.punish_count(conn(c), punish_count_event("player:victim-b"))

      assert updated_char(conn).meta.env["combat/need_punish"] ==
               "这厮逼人太甚，真是岂有此理！"
    end
  end

  describe "跨天重置" do
    test "which_day 变更：计数清零，重新从 1 开始" do
      c =
        player(
          env: %{
            "combat/today" => %{"which_day" => td() - 1, "total_count" => 99, "player:old" => 99}
          }
        )

      conn = CombatEvent.punish_count(conn(c), punish_count_event("player:new"))

      today = updated_char(conn).meta.env["combat/today"]
      assert today["which_day"] == td()
      assert today["total_count"] == 1
      assert today["player:new"] == 1
      refute Map.has_key?(today, "player:old")
    end
  end

  describe "门控" do
    test "巫师凶手：不累计 today，不设 need_punish" do
      c =
        player(
          attributes: %{"wiz_level" => 1},
          env: %{"combat/today" => %{"which_day" => td(), "total_count" => 8}}
        )

      conn = CombatEvent.punish_count(conn(c), punish_count_event("player:victim"))

      refute Map.has_key?(updated_char(conn).meta.env, "combat/need_punish")

      assert updated_char(conn).meta.env["combat/today"] ==
               %{"which_day" => td(), "total_count" => 8}
    end

    test "NPC 凶手（非 player: id 前缀）：不累计" do
      c = player(id: "npc:killer")
      conn = CombatEvent.punish_count(conn(c), punish_count_event("player:victim"))

      refute Map.has_key?(updated_char(conn).meta.env, "combat/need_punish")
      refute Map.has_key?(updated_char(conn).meta.env, "combat/today")
    end
  end

  defp td(), do: div(System.system_time(:second), 86_400)
end
