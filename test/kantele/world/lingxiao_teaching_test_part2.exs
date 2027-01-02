defmodule Kantele.World.LingxiaoTeachingTest_part2 do
  @moduledoc """
  拆自 lingxiao_teaching_test.exs 的第 2 个 describe，避免单文件过大导致容器 OOM。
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

  describe "chat_msg_combat 载荷逐字保留" do
    @payloads %{
      "baiwanjian" => ["sword.hui", "sword.chu", "cuff.jue", "strike.piao", "recover", "powerup"],
      "baizizai" => ["sword.hui", "sword.chu", "sword.feng", "cuff.san", "recover", "powerup"],
      "gengwanzhong" => ["sword.leng", "cuff.jue", "strike.piao", "recover", "powerup"],
      "huawanzi" => ["sword.leng", "cuff.jue", "strike.piao", "recover", "powerup"],
      "huyanwanshan" => ["sword.chong", "cuff.jue", "strike.piao", "recover", "powerup"],
      "kewanjun" => ["sword.chong", "cuff.jue", "strike.piao", "recover", "powerup"],
      "luwantong" => ["sword.chong", "cuff.jue", "strike.piao", "recover", "powerup"],
      "shipopo" => ["blade.chi", "cuff.jue", "strike.piao", "recover", "powerup"],
      "shiqing" => ["sword.zhuo", "sword.qing", "recover"],
      "wangwanren" => ["sword.leng", "cuff.jue", "strike.piao", "recover", "powerup"],
      "wenwanfu" => ["sword.chong", "cuff.jue", "strike.piao", "recover", "powerup"],
      "zhangwanfeng" => ["sword.chong", "cuff.jue", "strike.piao", "recover", "powerup"]
    }

    test "11 个 NPC + 石清的载荷与 LPC 逐条一致", %{world: world} do
      assert map_size(@payloads) == 12

      for {key, payload} <- @payloads do
        ob = npc(world, "lingxiao_#{key}")

        assert ob.meta.chat_msg_combat == payload, "lingxiao_#{key} chat_msg_combat"
      end
    end

    test "chat_chance_combat：石清 100，其余 120", %{world: world} do
      for {key, _payload} <- @payloads do
        ob = npc(world, "lingxiao_#{key}")
        expected = if key == "shiqing", do: 100, else: 120
        assert ob.meta.chat_chance_combat == expected, "lingxiao_#{key} chat_chance_combat"
      end
    end
  end

  # ---------- 3. 白自在 三连环 ----------
end
