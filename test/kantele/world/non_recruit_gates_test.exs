defmodule Kantele.World.NonRecruitGatesTest do
  @moduledoc """
  Task #1634/B2：LPC「先 permit_recruit 再无条件拒收」师父的门控保真测试。
  
  覆盖两组：
    1. clone_lib 中 15 位师父的专用 gate_order / deny_all 数据落位。
    2. SectMaster.recruit_gate?/3 直接判定：permit 门仍先生效，通过后才拒收。
  """

  use ExUnit.Case, async: true

  alias Kantele.SectMaster
  alias Kantele.World.Loader

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  defp npc(world, name) do
    Enum.find(world.characters, fn c -> c.name == name and c.meta.zone_id == "clone_lib" end)
  end

  test "B2 15 位非收徒师父的 UCL 门控落位", %{world: world} do
    duan_names = ~w(
      褚万里 刀白凤 范骅 傅思归 高升泰 古笃诚 华赫艮 朱丹臣
    )

    riyue_names = ~w(
      范松 张乘风 张乘云 赵鹤 童百熊 王诚
    )

    for name <- duan_names do
      npc = npc(world, name)
      assert npc, "#{name} 应随世界加载"
      assert npc.meta.apprentice.gate_order == "lpc_duan_no_recruit", name
      assert is_binary(npc.meta.apprentice.deny_msg), name
    end

    for name <- riyue_names do
      npc = npc(world, name)
      assert npc, "#{name} 应随世界加载"
      assert npc.meta.apprentice.gate_order == "lpc_riyue_no_recruit", name
      assert is_binary(npc.meta.apprentice.deny_msg), name
    end

    yideng = npc(world, "一灯大师")
    assert yideng, "一灯大师应随世界加载"
    assert yideng.meta.apprentice.deny_all == true
  end

  test "段氏家臣：permit 通过后按 LPC 逐字拒收" do
    config = %{
      family: "段氏皇族",
      permit_recruit: true,
      gate_order: "lpc_duan_no_recruit",
      required_born_family: "段氏皇族",
      deny_msg: "摇了摇头：世子殿下何需如此，只要有事吩咐在下一声便是。\n"
    }

    assert {:error, reason} =
             SectMaster.recruit_gate?(nil, student(%{env: %{born_family: "段氏皇族"}}), config)

    assert reason =~ "世子殿下何需如此"
  end

  test "段氏家臣：非本家出身先命中 permit 的出生门，不提前拒收" do
    config = %{
      family: "段氏皇族",
      permit_recruit: true,
      gate_order: "lpc_duan_no_recruit",
      required_born_family: "段氏皇族",
      born_family_deny: "我们段家乃皇族出身，不收外人。\n",
      deny_msg: "摇了摇头：世子殿下何需如此，只要有事吩咐在下一声便是。\n"
    }

    assert {:error, reason} =
             SectMaster.recruit_gate?(nil, student(%{env: %{born_family: "丐帮"}}), config)

    assert reason =~ "不收外人"
    refute reason =~ "世子殿下"
  end

  test "刀白凤女性分支：主拒绝文案后追加传鞭法文案" do
    config = %{
      family: "段氏皇族",
      permit_recruit: true,
      gate_order: "lpc_duan_no_recruit",
      required_born_family: "段氏皇族",
      deny_msg: "叹了口气：我早已看破红尘，你又来烦我做甚？\n",
      female_deny_msg: "待他日你功力深厚，我倒是可以传你一套鞭法。\n"
    }

    student = student(%{env: %{born_family: "段氏皇族", gender: "女性"}})

    assert {:error, reason} = SectMaster.recruit_gate?(nil, student, config)
    assert reason =~ "看破红尘"
    assert reason =~ "传你一套鞭法"
  end

  test "日月长老：permit 通过后按 LPC 逐字拒收" do
    config = %{
      family: "日月神教",
      permit_recruit: true,
      gate_order: "lpc_riyue_no_recruit",
      deny_msg: "老夫年岁已大，不再收徒，你去找其他长老好了。\n"
    }

    assert {:error, reason} = SectMaster.recruit_gate?(nil, student(), config)
    assert reason =~ "不再收徒"
  end

  test "日月长老：任我行弟子先命中 riyue.h 专属门" do
    config = %{
      family: "日月神教",
      permit_recruit: true,
      gate_order: "lpc_riyue_no_recruit",
      deny_msg: "走开，我不收徒。\n"
    }

    student =
      student(%{
        family: %{name: "日月神教", master_name: "任我行"}
      })

    assert {:error, reason} = SectMaster.recruit_gate?(nil, student, config)
    assert reason =~ "既然教主慧眼识青"
    refute reason =~ "走开"
  end

  defp student(overrides \\ %{}) do
    env =
      %{born_family: "段氏皇族", gender: "男性"}
      |> Map.merge(Map.get(overrides, :env, %{}))

    stats =
      %{shen: 100_000, combat_exp: 500_000, skills: %{}}
      |> Map.merge(Map.get(overrides, :stats, %{}))

    %{
      meta: %{
        env: env,
        family: Map.get(overrides, :family),
        stats: stats
      }
    }
  end
end
