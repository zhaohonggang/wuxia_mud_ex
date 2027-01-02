defmodule Kantele.World.LingxiaoTeachingTest_part8 do
  @moduledoc """
  拆自 lingxiao_teaching_test.exs 的第 8 个 describe，避免单文件过大导致容器 OOM。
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

  describe "render_msg1/2 渲染保真（ANSI 色码、占位符、换行）" do
    alias Kantele.World.InquiryHandlers.SectMasterGrant

    test "{HIY}/{NOR} 映射为 ANSI 转义序列", %{} do
      data = %{
        asker_name: "张三",
        npc_name: "白万剑",
        respect_title: ""
      }

      rendered = SectMasterGrant.render_msg1("{HIY}问候{NOR}", data)

      # {HIY} → 黄色加粗
      assert rendered =~ ~r/\e\[1;33m/
      # {NOR} → 重置
      assert rendered =~ ~r/\e\[0m/
      refute rendered =~ "{HIY}"
      refute rendered =~ "{NOR}"
    end

    test "{npc}/{name} 占位符替换", %{} do
      data = %{
        asker_name: "张三",
        npc_name: "白万剑",
        respect_title: ""
      }

      rendered = SectMasterGrant.render_msg1("{npc}对{name}微微一笑", data)

      assert rendered =~ "白万剑对张三微微一笑"
      refute rendered =~ "{npc}"
      refute rendered =~ "{name}"
    end

    test "$n/$N 占位符仍被替换（逐字归档兼容）", %{} do
      data = %{
        asker_name: "张三",
        npc_name: "白万剑",
        respect_title: ""
      }

      rendered = SectMasterGrant.render_msg1("$n招$N至跟前", data)

      assert rendered =~ "张三招白万剑至跟前"
      refute rendered =~ "$n"
      refute rendered =~ "$N"
    end

    test "{nl} 与 字面 \\n 都落地为真实换行", %{} do
      data = %{
        asker_name: "张三",
        npc_name: "白万剑",
        respect_title: ""
      }

      rendered_nl = SectMasterGrant.render_msg1("第一段{nl}第二段", data)
      rendered_literal = SectMasterGrant.render_msg1("第一段\\n第二段", data)

      assert rendered_nl == "第一段\n第二段"
      assert rendered_literal == "第一段\n第二段"
      assert rendered_nl == rendered_literal
    end

    test "凌霄城 msg_one 完整渲染（白万剑 冷剑决）", %{} do
      data = %{
        asker_name: "张三",
        npc_name: "白万剑",
        respect_title: ""
      }

      msg = "{HIY}{name}略微点了点头，将{npc}招至跟前。轻声在{npc}耳畔细说良久，时不时还伸手演化剑招，{npc}一边听一边点头。{nl}{NOR}"

      rendered = SectMasterGrant.render_msg1(msg, data)

      # {HIY} 生效
      assert rendered =~ ~r/\e\[1;33m/
      # {NOR} 生效
      assert rendered =~ ~r/\e\[0m/
      # {name} → 张三
      assert rendered =~ "张三略微点了点头"
      # {npc} → 白万剑
      assert rendered =~ "将白万剑招至跟前"
      # {npc} 多次出现
      assert rendered =~ "白万剑耳畔细说良久"
      # {npc} 多次出现
      assert rendered =~ "白万剑一边听一边点头"
      # {nl} → 换行
      assert rendered =~ "\n"
      refute rendered =~ "{HIY}"
      refute rendered =~ "{NOR}"
      refute rendered =~ "{nl}"
      refute rendered =~ "{name}"
      refute rendered =~ "{npc}"
      refute rendered =~ "$n"
      refute rendered =~ "$N"
    end
  end

  # 授艺玩家：`Stats` 缺 :max_neili 字段，显式 Map.put。
  defp grant_player(overrides) do
    %Stats{skills: %{}, gongxian: 0, shen: 0, performs: MapSet.new()}
    |> Map.put(:family, "凌霄城")
    |> Map.put(:max_neili, 6000)
    |> Map.merge(Map.new(overrides))
  end
end
