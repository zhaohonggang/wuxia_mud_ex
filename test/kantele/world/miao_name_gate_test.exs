defmodule Kantele.World.MiaoNameGateTest do
  @moduledoc """
  #884 苗人凤收徒姓名门 4 分支（LPC miao.c:167-198 attempt_apprentice）。

  permit_recruit 通过后按玩家显示名拒绝：
  - 苗人凤        → 「你怎么也取这个名字？」
  - 苗若兰        → 「你就不能换个别的名字？」
  - 苗鬼凤/苗人龙 → 「你安心要和我作对是不是？」
  否则 → sigh + recruit + 两句 accept_msg。

  引擎新增 `reject_name_groups`（数组对象：names + msg），缺省 [] 零回归。
  """

  use ExUnit.Case, async: true

  alias Kantele.SectMaster
  alias Kantele.World.Loader

  setup_all do
    world = Loader.load()

    miao =
      Enum.find(world.characters, fn c ->
        c.name == "苗人凤" and Map.get(c.meta, :zone_id) == "zhongzhou"
      end) || raise("苗人凤 not found")

    %{config: miao.meta.apprentice}
  end

  defp student(opts \\ []) do
    %{
      name: Keyword.get(opts, :name, "普通弟子"),
      # born_family 读 meta.env（LPC setup_controller 写 meta.env.born_family）
      meta: %{env: %{born_family: Keyword.get(opts, :born_family, "中原苗家")}},
      family: Keyword.get(opts, :family, nil),
      shen: Keyword.get(opts, :shen, 1000),
      combat_exp: Keyword.get(opts, :exp, 1_000_000),
      skills: Keyword.get(opts, :skills, %{"miaojia-jian" => 100})
    }
  end

  describe "UCL 配置" do
    test "reject_name_groups 三组四名字逐字", %{config: config} do
      groups = config[:reject_name_groups]
      assert length(groups) == 3

      assert %{names: ["苗人凤"], msg: "你怎么也取这个名字？"} = Enum.at(groups, 0)
      assert %{names: ["苗若兰"], msg: "你就不能换个别的名字？"} = Enum.at(groups, 1)
      assert %{names: ["苗鬼凤", "苗人龙"], msg: "你安心要和我作对是不是？"} = Enum.at(groups, 2)
    end
  end

  describe "recruit_gate? 姓名门" do
    test "苗人凤 → 第一组文案", %{config: config} do
      assert {:error, "你怎么也取这个名字？"} =
               SectMaster.recruit_gate?(%{}, student(name: "苗人凤"), config)
    end

    test "苗若兰 → 第二组文案", %{config: config} do
      assert {:error, "你就不能换个别的名字？"} =
               SectMaster.recruit_gate?(%{}, student(name: "苗若兰"), config)
    end

    test "苗鬼凤 / 苗人龙 → 第三组文案", %{config: config} do
      for name <- ["苗鬼凤", "苗人龙"] do
        assert {:error, "你安心要和我作对是不是？"} =
                 SectMaster.recruit_gate?(%{}, student(name: name), config)
      end
    end

    test "普通名字通过姓名门（不命中）", %{config: config} do
      result = SectMaster.recruit_gate?(%{}, student(name: "张三"), config)
      refute match?({:error, "你怎么也取这个名字？"}, result)
      refute match?({:error, "你就不能换个别的名字？"}, result)
      refute match?({:error, "你安心要和我作对是不是？"}, result)
    end

    test "姓名门在出生门之后（非苗家出身先报 born_family_deny）", %{config: config} do
      assert {:error, msg} =
               SectMaster.recruit_gate?(
                 %{},
                 student(name: "苗人凤", born_family: "武当派"),
                 config
               )

      assert msg =~ "我苗家向来便不收容外人。"
    end
  end
end
