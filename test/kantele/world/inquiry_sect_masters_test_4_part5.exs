defmodule Kantele.World.InquirySectMastersTest4_part5 do
  @moduledoc """
  拆自 inquiry_sect_masters_test_4.exs 的第 5 个 describe，避免单文件过大导致容器 OOM。
  """

  use ExUnit.Case, async: false

  alias Kantele.Character.Stats
  alias Kantele.Character.Combat
  alias Kantele.SectMaster
  alias Kantele.World.InquiryHandlers.BornFamilyReply
  alias Kantele.World.Loader
  alias Kantele.World.Zone
  alias Kantele.World.NpcInit

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  # ---- NPC 定位（角色 id 是加载时生成的哈希，按 名字 + 房间 找） ----

  defp npc(world, name, room_id) do
    Enum.find(world.characters, fn c -> c.name == name and c.room_id == room_id end)
  end

  defp inquiry(npc, key), do: npc.meta.inquiries[key]

  # 同门派弟子（门派名按 NPC 传入；技能/贡献/杀气/内力按用例覆盖）
  # family / max_neili 不是 %Stats{} 字段：inquiry_grant 的宿主由调用方
  # （npc_script_event.stats_with_family/1）补进 map，这里如实镜像。
  defp disciple(overrides \\ %{}) do
    %Stats{skills: %{}, gongxian: 0, shen: 0, performs: MapSet.new()}
    |> Map.put(:family, nil)
    |> Map.put(:max_neili, 0)
    |> Map.merge(overrides)
  end

  # 镜像 npc_shop_event.teach_family/1 与 handler 的 npc_stats：inquiry_grant 的
  # 同门校验读 npc.family，生产路径由 `%{family: teach.family}` 注入（NPC struct 无顶层
  # :family）。测试喂真实加载的 npc 时须同构，否则 same_family? 恒真、family 门不触发。
  defp npc_stats(npc), do: %{family: (npc.meta.teach || %{}).family}

  describe "侠客岛 UCL 数据回填（Task #619）" do
    test "龙岛主/木岛主 离岛为 exp 门控传送服务（back/离岛 同配置）", %{world: world} do
      cases = [
        {"龙岛主", "xiakedao:shiroom24", "{npc}冷冷的看了一会儿{name}，才道：“你没长腿？”"},
        {"木岛主", "xiakedao:shiroom24", "{npc}皱皱眉头，对{name}道：“你不自己走么？”"}
      ]

      Enum.each(cases, fn {name, room, deny_vision} ->
        npc = npc(world, name, room)
        assert npc, "#{name} 应随世界加载（#{room}）"

        for key <- ["back", "离岛"] do
          cfg = inquiry(npc, key)
          assert cfg["kind"] == "teleport_service", "#{name} #{key}"
          assert cfg["target_room"] == "xiakedao:haitan"
          assert cfg["max_exp"] == 100_000
          assert cfg["max_exp_vision"] == deny_vision
        end

        assert is_map(inquiry(npc, "腊八粥"))
      end)
    end

    test "石破天 deny_all apprentice 与已回填文本问询落库", %{world: world} do
      shi = Enum.find(world.characters, &(&1.name == "石破天"))
      assert shi
      assert shi.meta.apprentice.deny_all == true
      assert shi.meta.apprentice.deny_msg == "石破天说道：那不成，那不成。我自己都还没学好呢。"

      assert inquiry(shi, "太玄功") == "我…我不知道，这个你别问我。"
      assert inquiry(shi, "石中玉") == "他是我的兄弟，他现在在摩天崖。"
      assert length(Map.keys(shi.meta.inquiries)) == 8
    end

    test "赏善罚恶令与黄衣使者雇助服务明确标记 GAP", %{world: world} do
      zhang = npc(world, "张三", "xiakedao:xkroad6")
      assert is_map(inquiry(zhang, "赏善罚恶令"))

      renter = npc(world, "黄衣使者", "xiakedao:haigang")
      assert is_map(inquiry(renter, "rent"))
      assert is_map(inquiry(renter, "同门"))
      assert is_map(inquiry(renter, "师兄"))
    end
  end
end
