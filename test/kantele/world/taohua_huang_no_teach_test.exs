defmodule Kantele.World.TaohuaHuangNoTeachTest do
  @moduledoc """
  GAP #909 LPC huang.c `no_teach` 三条件解锁定向测试。
  
  LPC 依据：`kungfu/class/taohua/huang.c:117-121` (`no_teach` 三项)、
  `:294-311` `try_to_learn_bibo`（bihai-chaosheng>=120 && chuixiao-jifa>=120 →
    set can_learn/huang/bibo-shengong）、
  `:313-333` `try_to_learn_tanzhi`（qimen-wuxing/jingluo-xue/finger/throwing>=120 →
    set can_learn/huang/tanzhi-shentong）、
  `:276-292` `try_to_learn_count`（mathematics>=100 → set can_learn/huang/count）。
  
  ex 走 `SectMaster.teachable?/3` → `check_mark_exp_unlock/3` 的 `min_skills`
  复合门（AND，严格大于，对齐 LPC `>= N`，故 UCL 填 N-1）。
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

  # 黄药师唯一实体在 clone_lib.ucl 的 `taohua_huang`（原 taohua.ucl 的 huangyaoshi
  # 重复块已合并删除，dating 大厅只放置 taohua_huang）。
  @huang_alias "taohua_huang"

  defp student(stats_overrides, marks \\ %{}) do
    stats = Map.merge(%{shen: 100_000, combat_exp: 500_000, skills: %{}}, stats_overrides)

    %{
      meta: %{
        family: %{name: "丐帮", master_id: "gaibang:hong"},
        stats: stats,
        marks: marks,
        temp: %{}
      }
    }
  end

  describe "UCL 数据落位（huang no_teach_unlock）" do
    test "黄药师 no_teach 复合技能门落位", %{world: world} do
      huang = npc(world, @huang_alias)
      unlocks = huang.meta.teach.no_teach_unlock

      assert %{"bibo-shengong" => bibo} = Map.take(unlocks, ["bibo-shengong"])
      assert bibo.mark == "can_learn/huang/bibo-shengong"
      assert bibo.min_skills == %{"bihai-chaosheng" => 119, "chuixiao-jifa" => 119}
      assert bibo.learned == "想不到你萧技居然已达此境界，今日老夫就传你碧波神功吧。"
      assert bibo.locked == "尔非性情中人，这碧波神功并不适合你。"

      assert %{"tanzhi-shentong" => tanzhi} = Map.take(unlocks, ["tanzhi-shentong"])
      assert tanzhi.mark == "can_learn/huang/tanzhi-shentong"

      assert tanzhi.min_skills == %{
               "qimen-wuxing" => 119,
               "jingluo-xue" => 119,
               "finger" => 119,
               "throwing" => 119
             }

      assert tanzhi.learned == "看来你武功已有了一定的根基，今日老夫就传你此套绝技。"
      assert tanzhi.locked == "你此时功力太浅，何以领会弹指神通？"

      assert %{"count" => count} = Map.take(unlocks, ["count"])
      assert count.mark == "can_learn/huang/count"
      assert count.min_skills == %{"mathematics" => 99}
      assert count.learned == "看来你对算术也颇有见解，今日老夫就教你些阴阳八卦的知识。"
      assert count.locked == "阴阳八卦我不轻易传授。"
    end
  end

  describe "bibo-shengong try_to_learn_bibo" do
    setup %{world: world} do
      %{huang: npc(world, @huang_alias)}
    end

    test "碧海潮生/吹箫口诀 任一未达 120 → 拒绝", %{huang: huang} do
      s = student(%{skills: %{"bihai-chaosheng" => 119, "chuixiao-jifa" => 200}})
      assert {:error, msg} = SectMaster.teachable?(huang, s, "bibo-shengong")
      assert msg =~ "尔非性情中人"

      s = student(%{skills: %{"bihai-chaosheng" => 200, "chuixiao-jifa" => 119}})
      assert {:error, msg} = SectMaster.teachable?(huang, s, "bibo-shengong")
      assert msg =~ "尔非性情中人"
    end

    test "两项皆达 120 → 解锁并写标记", %{huang: huang} do
      s = student(%{skills: %{"bihai-chaosheng" => 120, "chuixiao-jifa" => 120}})

      assert {:unlock, msg, "can_learn/huang/bibo-shengong"} =
               SectMaster.teachable?(huang, s, "bibo-shengong")

      assert msg =~ "萧技居然已达此境界"
      assert msg =~ "传你碧波神功吧"
    end

    test "已持 can_learn/huang/bibo-shengong → 标记分支放行", %{huang: huang} do
      s =
        student(
          %{skills: %{"bihai-chaosheng" => 1, "chuixiao-jifa" => 1}},
          %{"can_learn/huang/bibo-shengong" => 1}
        )

      assert {:unlock, _msg, nil} = SectMaster.teachable?(huang, s, "bibo-shengong")
    end
  end

  describe "tanzhi-shentong try_to_learn_tanzhi" do
    setup %{world: world} do
      %{huang: npc(world, @huang_alias)}
    end

    test "四项技能任一未达 120 → 拒绝", %{huang: huang} do
      s =
        student(%{
          skills: %{
            "qimen-wuxing" => 119,
            "jingluo-xue" => 200,
            "finger" => 200,
            "throwing" => 200
          }
        })

      assert {:error, msg} = SectMaster.teachable?(huang, s, "tanzhi-shentong")
      assert msg =~ "功力太浅"
    end

    test "四项皆达 120 → 解锁并写标记", %{huang: huang} do
      s =
        student(%{
          skills: %{
            "qimen-wuxing" => 120,
            "jingluo-xue" => 120,
            "finger" => 120,
            "throwing" => 120
          }
        })

      assert {:unlock, msg, "can_learn/huang/tanzhi-shentong"} =
               SectMaster.teachable?(huang, s, "tanzhi-shentong")

      assert msg =~ "武功已有了一定的根基"
      assert msg =~ "传你此套绝技"
    end
  end

  describe "count try_to_learn_count" do
    setup %{world: world} do
      %{huang: npc(world, @huang_alias)}
    end

    test "算术未达 100 → 拒绝", %{huang: huang} do
      s = student(%{skills: %{"mathematics" => 99}})
      assert {:error, msg} = SectMaster.teachable?(huang, s, "count")
      assert msg =~ "我不轻易传授"
    end

    test "算术达 100 → 解锁并写标记", %{huang: huang} do
      s = student(%{skills: %{"mathematics" => 100}})

      assert {:unlock, msg, "can_learn/huang/count"} = SectMaster.teachable?(huang, s, "count")

      assert msg =~ "算术也颇有见解"
      assert msg =~ "阴阳八卦的知识"
    end
  end
end
