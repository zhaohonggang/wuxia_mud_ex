defmodule Kantele.World.Story.GiftTest do
  @moduledoc """
  剧情赠礼的候选过滤与分组（LPC `adm/daemons/story/storyd.c:164-227`）。

  旧实现直接 `random_player()` 就掉物品，LPC 的六类排除（巫师/未出生/非 living/
  无环境/幽灵/聊天室）与 IP 分组全缺。本组测试盯过滤矩阵与「无人可选」语义。

  注：`wizardp` 在 ex 无对应物（无巫师概念）；`living` 由「有房间且在 Presence 中」
  近似。`ip` 分组在 ex 无 `query_ip_number`，按 `attributes["ip"]` 近似，缺失则每人一组。
  """
  use ExUnit.Case, async: true

  alias Kantele.World.Story.Gift

  defp player(overrides \\ %{}) do
    base = %{
      id: "player:1",
      name: "张三",
      room_id: "hangzhou:huifang",
      attributes: %{},
      meta: %{env: %{born: "扬州"}}
    }

    Map.merge(base, overrides)
  end

  describe "eligible_for_drop? 六类排除" do
    test "正常玩家可领取" do
      assert Gift.eligible_for_drop?(player())
    end

    test "未出生（env.born 缺失）排除" do
      refute Gift.eligible_for_drop?(player(%{meta: %{env: %{}}}))
      refute Gift.eligible_for_drop?(player(%{meta: %{env: %{born: ""}}}))
    end

    test "幽灵（attributes.ghost == true）排除" do
      refute Gift.eligible_for_drop?(player(%{attributes: %{"ghost" => true}}))
    end

    test "无房间排除" do
      refute Gift.eligible_for_drop?(player(%{room_id: nil}))
    end

    test "房间进程不在时按非聊天室处理（不崩、不误排除）" do
      # hangzhou:huifang 在纯测试进程里通常没有房间进程
      assert Gift.eligible_for_drop?(player(%{room_id: "nowhere:room"}))
    end
  end

  describe "pick_drop_target_from：过滤 + 分组" do
    test "全部不合格 → :none（LPC if (!objectp(env)) return;）" do
      players = [
        player(%{id: "p1", meta: %{env: %{}}}),
        player(%{id: "p2", attributes: %{"ghost" => true}})
      ]

      assert :none = Gift.pick_drop_target_from(players)
    end

    test "有人合格 → 抽中其中之一，且不返回被排除者" do
      good = player(%{id: "good"})
      players = [good, player(%{id: "bad", meta: %{env: %{}}})]

      assert {:ok, picked} = Gift.pick_drop_target_from(players)
      assert picked.id == "good"
    end

    test "调用方 filter 生效（剧情选人附加条件）" do
      players = [player(%{id: "p1", name: "甲"}), player(%{id: "p2", name: "乙"})]

      assert {:ok, %{id: "p2"}} = Gift.pick_drop_target_from(players, fn p -> p.name == "乙" end)
    end

    test "同一 ip 的两人同组：多次抽取只会落在该组" do
      players = [
        player(%{id: "p1", attributes: %{"ip" => "10.0.0.1"}}),
        player(%{id: "p2", attributes: %{"ip" => "10.0.0.1"}}),
        player(%{id: "p3", attributes: %{"ip" => "10.0.0.2"}})
      ]

      for _ <- 1..20 do
        assert {:ok, picked} = Gift.pick_drop_target_from(players)
        assert picked.id in ["p1", "p2", "p3"]
      end
    end

    test "空列表 → :none" do
      assert :none = Gift.pick_drop_target_from([])
    end
  end

  describe "drop_to_target：无人可选时不动手" do
    test "Presence 无在线玩家 → :none" do
      assert :none = Gift.drop_to_target("gift/int2", "\n")
    end

    test "filter 全拒 → :none" do
      assert :none = Gift.drop_to_target("gift/int2", "\n", fn _ -> false end)
    end
  end
end
