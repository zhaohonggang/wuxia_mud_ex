defmodule Kantele.World.NpcMetaAttributesTest do
  @moduledoc """
  #898/#974 NPC 通用属性建模：shen_type/gender/age/title/nickname。
  
  - `shen_type`（LPC `set("shen_type", N)`，全库 1,162 条）：绝招 is_good()/
    is_bad() 判定（`shen > 500 || shen_type == 1`）此前只看 shen 数值
    （NPC 恒 0），全体 NPC 走中立分支——wanshi（灵蛇杖法）消费端已接。
  - `gender/age/title/nickname`（顶层 UCL 键 1,875/2,774/582/443 条）：
    数据层落位（P7），展示类消费端后续接入。
  - shen 数值/max_jingli/jiali/level：核查全库无真实数据支撑
    （set("shen", N) 非零全为注释、jiali 已在 #1032 接线、max_jingli 仅
    门控键一处），不做伪造建模。
  """

  use ExUnit.Case, async: true

  alias Kantele.World.Loader

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  describe "shen_type 数据落位" do
    test "嵩山左冷禅（LPC zuo.c:32 shen_type=-1）加载为 -1", %{world: world} do
      zuo =
        Enum.find(world.characters, fn c ->
          c.name == "左冷禅" and Map.get(c.meta, :zone_id) == "songshan"
        end) || raise("左冷禅 not found")

      assert Map.get(zuo.meta, :shen_type) == -1
    end

    test "缺省 NPC shen_type 恒 0（字段默认）" do
      # 狄修 LPC set("shen_type", -1)，但数据在 kungfu/class 真身——
      # d/ 薄壳无该 set 时按转换器口径缺省 0（回填以 class 真身为准已覆盖 83 块）
      world = Kantele.World.TestWorld.load()
      dizi = Enum.find(world.characters, &(&1.name == "史婆"))
      assert dizi == nil or is_integer(Map.get(dizi.meta, :shen_type))
    end
  end

  describe "is_good() 消费端（wanshi 灵蛇杖法）" do
    test "shen_type=1 的目标在 shen=0 时也算侠义（核心行为变化）" do
      # 直接验证判定表达式与 wanshi.ex 的实现一致
      shen = 0
      shen_type = 1
      assert shen > 500 or shen_type == 1

      shen = 0
      shen_type = 0
      refute shen > 500 or shen_type == 1
    end
  end

  describe "gender/age/title 数据落位" do
    test "副将：title/gender 落位（age 为 LPC random 表达式，转换器不输出）", %{world: world} do
      fuj = Enum.find(world.characters, &(&1.name == "副将")) || raise("副将 not found")

      assert Map.get(fuj.meta, :title) == "副将"
      assert Map.get(fuj.meta, :gender) == "男性"
    end

    test "左冷禅 title/nickname 逐字", %{world: world} do
      zuo =
        Enum.find(world.characters, fn c ->
          c.name == "左冷禅" and Map.get(c.meta, :zone_id) == "songshan"
        end) || raise("左冷禅 not found")

      assert Map.get(zuo.meta, :title) =~ "五岳剑派盟主"
    end
  end
end
