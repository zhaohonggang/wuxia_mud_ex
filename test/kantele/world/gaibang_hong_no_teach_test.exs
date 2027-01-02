defmodule Kantele.World.GaibangHongNoTeachTest do
  @moduledoc """
  #993 洪七公 `no_teach` 双闭包定向测试。
  
  LPC 依据：`kungfu/class/gaibang/hong.c:98-101`（`no_teach` 两项闭包）、
  `:234-256` `try_to_learn_db`（打狗棒法）、`:261-335` `try_to_learn_ds`
  （降龙十八掌十八路子技能）。
  """

  use ExUnit.Case, async: true

  alias Kantele.SectMaster
  alias Kantele.World.Loader

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  defp npc(world, alias_key) do
    Enum.find(world.characters, fn c ->
      Enum.any?(c.meta.aliases || [], &(&1 == alias_key))
    end)
  end

  defp student(family, stats_overrides, marks \\ %{}) do
    stats = Map.merge(%{shen: 100_000, combat_exp: 500_000, skills: %{}}, stats_overrides)

    %{
      meta: %{family: family, stats: stats, marks: marks, temp: %{}}
    }
  end

  describe "UCL 数据落位" do
    test "洪七公 no_teach 双闭包", %{world: world} do
      checks = npc(world, "gaibang_hong").meta.teach.no_teach_check

      assert checks["xianglong-zhang"].profile == "hong_xianglong"
      assert checks["xianglong-zhang"].min_beggarlvl == 9
      assert checks["xianglong-zhang"].min_shen == 80_000
      assert length(checks["xianglong-zhang"].grant_skills) == 18
      assert "kanglong-youhui" in checks["xianglong-zhang"].grant_skills

      assert checks["dagou-bang"].profile == "hong_dagou"
      assert checks["dagou-bang"].mark == "can_learn/hong/dagou-bang"
      assert checks["dagou-bang"].min_beggarlvl == 7
    end
  end

  describe "打狗棒法 try_to_learn_db" do
    setup %{world: world} do
      %{hong: npc(world, "gaibang_hong")}
    end

    test "袋数 < 7 → 辈分不足", %{hong: hong} do
      s = student(%{name: "丐帮", beggarlvl: 6}, %{})
      assert {:error, msg} = SectMaster.teachable?(hong, s, "dagou-bang")
      assert msg =~ "什么辈分"
    end

    test "侠义 < 80000 → 侠义不够", %{hong: hong} do
      s = student(%{name: "丐帮", beggarlvl: 7}, %{shen: 79_999})
      assert {:error, msg} = SectMaster.teachable?(hong, s, "dagou-bang")
      assert msg =~ "侠义正事"
    end

    test "达标 → 写标记并回三句台词", %{hong: hong} do
      s = student(%{name: "丐帮", beggarlvl: 7}, %{shen: 80_000})

      assert {:unlock, msg, "can_learn/hong/dagou-bang"} =
               SectMaster.teachable?(hong, s, "dagou-bang")

      assert msg =~ "历代继任帮主"
      assert msg =~ "学之无妨"
    end

    test "已持标记 → recognize/no_teach 不再拦截", %{hong: hong} do
      s =
        student(
          %{name: "丐帮", beggarlvl: 7},
          %{shen: 80_000},
          %{"can_learn/hong/dagou-bang" => 1}
        )

      # 同门非嫡传随后由既有 Master.prevent_learn? 拦下（与 no_teach 无关）。
      assert {:error, msg} = SectMaster.teachable?(hong, s, "dagou-bang")
      assert msg =~ "你已入别派"
    end
  end

  describe "降龙十八掌 try_to_learn_ds" do
    setup %{world: world} do
      %{hong: npc(world, "gaibang_hong")}
    end

    test "本帮袋数 < 9 → 先当长老", %{hong: hong} do
      s = student(%{name: "丐帮", beggarlvl: 8}, %{})
      assert {:error, msg} = SectMaster.teachable?(hong, s, "xianglong-zhang")
      assert msg =~ "本帮长老"
    end

    test "他派且无标记 → 一边呆着去", %{hong: hong} do
      s = student(%{name: "武当派", beggarlvl: 0}, %{})
      assert {:error, msg} = SectMaster.teachable?(hong, s, "xianglong-zhang")
      assert msg =~ "一边呆着去"
    end

    test "他派持标记可继续（侠义门）", %{hong: hong} do
      s =
        student(
          %{name: "武当派", beggarlvl: 0},
          %{shen: 79_999},
          %{"can_learn/hong/xianglong-zhang" => 1}
        )

      assert {:error, msg} = SectMaster.teachable?(hong, s, "xianglong-zhang")
      assert msg =~ "侠义正事"
    end

    test "已会降龙十八掌 → 自己练", %{hong: hong} do
      s = student(%{name: "丐帮", beggarlvl: 9}, %{skills: %{"xianglong-zhang" => 1}})
      assert {:error, msg} = SectMaster.teachable?(hong, s, "xianglong-zhang")
      assert msg =~ "不是已经会了"
    end

    test "首次 → 授予 18 子技能至 10 级并拒绝", %{hong: hong} do
      s = student(%{name: "丐帮", beggarlvl: 9}, %{})

      assert {:refuse, msg, effects} = SectMaster.teachable?(hong, s, "xianglong-zhang")
      assert msg =~ "十八路掌法"
      assert msg =~ "融会贯通"
      assert length(effects) == 18
      assert {:set_skill, "kanglong-youhui", 10} in effects
    end

    test "子技能全达 10 级 → 融会贯通后再来", %{hong: hong} do
      checks = npc_world_check(hong)
      skills = Map.new(checks.grant_skills, &{&1, 10})
      s = student(%{name: "丐帮", beggarlvl: 9}, %{skills: skills})

      assert {:error, msg} = SectMaster.teachable?(hong, s, "xianglong-zhang")
      assert msg =~ "融会贯通再来"
    end
  end

  defp npc_world_check(hong), do: hong.meta.teach.no_teach_check["xianglong-zhang"]
end
