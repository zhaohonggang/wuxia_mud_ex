defmodule Kantele.Quest.StaticTest do
  @moduledoc """
  静态任务定义注册表定向测试（LPC adm/daemons/quest/*.c + data/quest_d.o）。
  """

  use ExUnit.Case, async: true

  alias Kantele.Quest.Static

  test "注册表包含 LPC quest_d.o 实际登记的 11 个任务" do
    assert length(Static.all()) == 11
    assert Enum.map(Static.all(), & &1.file) == Enum.uniq(Enum.map(Static.all(), & &1.file))
  end

  test "NPC ID 映射到真实 EX 区域角色键" do
    assert Static.assigner_id("_0_tutorial1.c") == "liuxi:butong"
    assert Static.rewarder_id("_0_tutorial1.c") == "liuxi:butong"
    assert Static.rewarder_id("_0_tutorial4.c") == "wuguan:guojing"
    assert Static.assigner_id("_2_demon.c") == "clone_lib:adm_zixu"
    assert Enum.map(Static.for_assigner_id("city:mao18"), & &1.file) == ["_1_mao18.c"]
    assert Static.reward_mode("_1_mao18.c") == "direct"
    assert Static.reward_mode("_0_tutorial1.c") == "gift"
  end

  test "新手第一份工作逐项对齐 LPC" do
    file = "_0_tutorial1.c"

    assert Static.name(file) == "第一份工作"
    assert Static.level(file) == 1
    assert Static.detail(file) =~ "任务要求：帮铁匠打铁20次"
    assert Static.assigner(file) == "/u/mudren/npc/butong.c"
    assert Static.rewarder(file) == "/u/mudren/npc/butong.c"
    assert length(Static.assign_messages(file)) == 4
    assert Static.reward_text(file) == " - 经验：500+\n - 潜能：100+\n - 江湖阅历：10+\n"
    assert Static.precondition(file) == %{op: :combat_exp_lt, value: 10_000}
    assert Static.postcondition(file) == %{op: :mark_gte, key: "mark/job_smith", value: 20}
    assert Static.reward(file).exp == [500, 549]
    refute Static.repeatable?(file)
    refute Static.no_give_up?(file)
  end

  test "新手任务链前置条件指向上一任务" do
    assert Static.precondition("_0_tutorial2.c") == %{op: :solved, quest: "_0_tutorial1.c"}
    assert Static.precondition("_0_tutorial7.c") == %{op: :solved, quest: "_0_tutorial6.c"}
  end

  test "打铁任务由铁匠发布与交付，后置条件为 10000 次打铁" do
    file = "_0_smith.c"

    assert Static.name(file) == "打铁还需自身硬"
    assert Static.assigner(file) == "/d/city/npc/smith.c"
    assert Static.rewarder(file) == "/d/city/npc/smith.c"
    assert Static.postcondition(file) == %{op: :mark_gte, key: "mark/job_smith", value: 10_000}
    assert Static.reward(file).item == "clone_lib:qiankun_stone"
  end

  test "郭府任务发布人与交付人不同" do
    assert Static.assigner("_0_tutorial4.c") == "/u/mudren/npc/butong.c"
    assert Static.rewarder("_0_tutorial4.c") == "/d/wuguan/npc/guojing.c"
  end

  test "茅十八/史松任务互斥且包含击杀与物品要求" do
    assert Static.kill("_1_mao18.c") == %{"city:shisong" => 1}
    assert Static.item("_1_mao18.c") == %{"clone_lib:heilongbian" => 1}

    assert Static.precondition("_1_mao18.c") == %{
             all: [
               %{op: :combat_exp_gt, value: 10_000},
               %{op: :not_todo_solved, quest: "_1_shisong.c"}
             ]
           }

    assert Static.precondition("_1_shisong.c") == %{
             all: [
               %{op: :combat_exp_gt, value: 10_000},
               %{op: :not_todo_solved, quest: "_1_mao18.c"}
             ]
           }
  end

  test "心魔任务可重复、不可放弃，要求击杀 20 次" do
    file = "_2_demon.c"

    assert Static.name(file) == "幻境心魔"
    assert Static.level(file) == 100
    assert Static.kill(file) == %{"clone_lib:xinmo" => 20}
    assert Static.precondition(file) == %{op: :combat_exp_gt, value: 100_000}
    assert Static.repeatable?(file)
    assert Static.no_give_up?(file)
  end

  test "按 NPC 文件查询发布/交付任务" do
    assert length(Static.for_assigner("/u/mudren/npc/butong.c")) == 7
    assert length(Static.for_rewarder("/u/mudren/npc/butong.c")) == 6

    assert Static.for_rewarder("/d/wuguan/npc/guojing.c") |> Enum.map(& &1.file) == [
             "_0_tutorial4.c"
           ]
  end

  test "未知任务返回安全缺省值" do
    assert Static.get("missing.c") == nil
    assert Static.detail("missing.c") == ""
    assert Static.kill("missing.c") == %{}
    assert Static.item("missing.c") == %{}
    refute Static.repeatable?("missing.c")
  end
end
