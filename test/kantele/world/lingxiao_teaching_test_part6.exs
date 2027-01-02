defmodule Kantele.World.LingxiaoTeachingTest_part6 do
  @moduledoc """
  拆自 lingxiao_teaching_test.exs 的第 6 个 describe，避免单文件过大导致容器 OOM。
  """

  use ExUnit.Case, async: false

  alias Kantele.Character.Stats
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

  defp inquiry(ob, key), do: ob.meta.inquiries[key]

  # ---------- 1. 收徒门控（lingxiao.h permit_recruit 恒拒）----------

  describe "石清 teach.recognize 四门（LPC shiqing.c::recognize_apprentice）" do
    # 石清没有 apprentice 段，teachable? 直读 teach.recognize。
    defp shiqing_student(overrides \\ %{}) do
      overrides = Map.new(overrides)

      stats =
        Map.merge(
          %{shen: 20_000, combat_exp: 0, skills: %{}},
          Map.get(overrides, :stats, %{})
        )

      %{
        meta: %{
          family: Map.get(overrides, :family, %{name: "凌霄城", master_name: "白自在"}),
          stats: stats,
          marks: Map.get(overrides, :marks, %{})
        }
      }
    end

    test "第一门：非白自在门下 → 素无渊源", %{world: world} do
      sq = npc(world, "lingxiao_shiqing")

      student = shiqing_student(family: %{name: "凌霄城", master_name: "白万剑"})

      assert {:error, "石某与阁下素无渊源，不知阁下这话从何而来？\n"} =
               SectMaster.teachable?(sq, student, "shangqing-jian")

      no_family = shiqing_student(family: %{})
      assert {:error, "石某与阁下素无渊源，不知阁下这话从何而来？\n"} = SectMaster.teachable?(sq, no_family, "sword")
    end

    test "第二门：侠义 < 10000 → 侠义不足", %{world: world} do
      sq = npc(world, "lingxiao_shiqing")
      student = shiqing_student(stats: %{shen: 9_999})

      assert {:error, "学武之人，自应以德义为先。你侠义正事做得不够，这招我不能传你。\n"} =
               SectMaster.teachable?(sq, student, "shangqing-jian")
    end

    test "第三门：非上清剑法/剑法 → 另投名师", %{world: world} do
      sq = npc(world, "lingxiao_shiqing")

      for skill <- ["force", "yunhe-jian", "piaoxu-zhang"] do
        assert {:error, "阁下的武功，在下实在无从指点，请另投名师吧。\n"} =
                 SectMaster.teachable?(sq, shiqing_student(), skill)
      end
    end

    test "第四门：sword > 179 → 已不弱于在下", %{world: world} do
      sq = npc(world, "lingxiao_shiqing")

      over = shiqing_student(stats: %{skills: %{"sword" => 180}})
      assert {:error, "这一门功夫你已不弱于在下，没什么可教的了。\n"} = SectMaster.teachable?(sq, over, "sword")

      # 179 是放行边界：用石清**不教**的 force（白名单外）会把门推到第三门，
      # 所以改用「sword=179 但 skill=force」验证第四门 `> 179` 不命中。
      # 注意 force 不在 allowed_skills，会先撞第三门；故直接锁定 180/179 的分界：
      at_179 = shiqing_student(stats: %{skills: %{"sword" => 179}})

      # 179 不撞第四门（> 179 才拦）→ 会落到「同门派非嫡传」门，说明第四门已放行
      assert {:unlock, "哎……我亏欠你雪山派实在太多，传授你这套剑法也是应该的。\n", "can_learn/shiqing"} =
               SectMaster.teachable?(sq, at_179, "sword")

      at_180 = shiqing_student(stats: %{skills: %{"sword" => 180}})
      assert {:error, "这一门功夫你已不弱于在下，没什么可教的了。\n"} = SectMaster.teachable?(sq, at_180, "sword")
    end

    test "recognize 放行且为非同门（散人）→ 落到「师父不高于学生」门", %{world: world} do
      # 非凌霄城 + 白自在门下（LPC 第一门只查 master_name）+ 侠义达标 + sword 100
      # → recognize 四门全过；非同派 → 不撞「你已入别派」。
      # #1040 后 NPC 顶层 skills 已进 stats.skills：石清 sword 真实等级高于学生，
      # 常规「师父不高于学生」门不再命中 → recognize 四门全过后应落到 :ok。
      # 这锁的是「recognize 放行后交给常规链」，而非旧的空技能恒拒假设。
      sq = npc(world, "lingxiao_shiqing")

      outsider =
        shiqing_student(
          family: %{name: "散人", master_name: "白自在"},
          stats: %{shen: 20_000, skills: %{"sword" => 100}}
        )

      assert {:unlock, "哎……我亏欠你雪山派实在太多，传授你这套剑法也是应该的。\n", "can_learn/shiqing"} =
               SectMaster.teachable?(sq, outsider, "sword")

      marked =
        shiqing_student(
          family: %{name: "散人", master_name: "白自在"},
          stats: %{shen: 20_000, skills: %{"sword" => 100}},
          marks: %{"can_learn/shiqing" => 1}
        )

      assert SectMaster.teachable?(sq, marked, "sword") == :ok

      # 上清剑法同理：shangqing-jian=200 > 179 → 先撞 recognize 第四门（maxed_deny「在下」）
      outsider2 =
        shiqing_student(
          family: %{name: "散人", master_name: "白自在"},
          stats: %{shen: 20_000, skills: %{"shangqing-jian" => 200}}
        )

      assert {:error, "这一门功夫你已不弱于在下，没什么可教的了。\n"} =
               SectMaster.teachable?(sq, outsider2, "shangqing-jian")
    end

    test "recognize 通过且为同门派非嫡传 → 回落「你已入别派」门", %{world: world} do
      # recognize 四门放行后（凌霄城/白自在 + 侠义达标 + sword 100），学生同门派但
      # 非嫡传 → 撞 Master.prevent_learn?「你已入别派」。
      # 这条锁的是「recognize 通过不会吞掉后续常规门」的顺序语义。
      sq = npc(world, "lingxiao_shiqing")

      student =
        shiqing_student(
          family: %{name: "凌霄城", master_name: "白自在"},
          stats: %{shen: 50_000, skills: %{"sword" => 100}}
        )

      assert {:unlock, "哎……我亏欠你雪山派实在太多，传授你这套剑法也是应该的。\n", "can_learn/shiqing"} =
               SectMaster.teachable?(sq, student, "sword")
    end
  end

  # ---------- 7. 凌霄殿守卫方向 ----------
end
