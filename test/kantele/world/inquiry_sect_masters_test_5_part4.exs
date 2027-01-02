defmodule Kantele.World.InquirySectMastersTest5_part4 do
  @moduledoc """
  拆自 inquiry_sect_masters_test_5.exs 的第 4 个 describe，避免单文件过大导致容器 OOM。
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

  describe "天地会 UCL 数据回填（Task #619）" do
    defp yl(world, name, room) do
      npc = npc(world, name, room)
      assert npc, "#{name} 应随世界加载（#{room}）"
      npc
    end

    test "三名天地会 NPC 的 teach 落位；陈近南 不带 family", %{world: world} do
      # 陈近南：11 技能；teach 无 family（疾电门控不含门派校验，见计划 §2.3）
      chen = yl(world, "陈近南", "beijing:qingmu_dating")
      assert chen.meta.teach

      assert chen.meta.teach.family == nil,
             "陈近南 teach 不应带 family（LPC ask_me 无 family 门）"

      assert map_size(chen.meta.teach.teach_skills) == 11
      assert chen.meta.teach.teach_skills["ningxue-shenzhao"].max == 250

      # 马超兴：13 技能，family = 云龙门
      ma = yl(world, "马超兴", "city:beimen")
      assert ma.meta.teach.family == "云龙门"
      assert map_size(ma.meta.teach.teach_skills) == 13

      # 玄贞道长：15 技能（beijing.ucl 置其于 qingmu_dayuan 大院）
      xz = yl(world, "玄贞道长", "beijing:qingmu_dayuan")
      assert xz.meta.teach.family == "云龙门"
      assert map_size(xz.meta.teach.teach_skills) == 15
    end

    test "三名 NPC 全部 deny_all 拒收（yunlong.h permit_recruit 直接 return 0）", %{
      world: world
    } do
      for {name, room} <- [
            {"陈近南", "beijing:qingmu_dating"},
            {"马超兴", "city:beimen"},
            {"玄贞道长", "beijing:qingmu_dayuan"}
          ] do
        a = yl(world, name, room).meta.apprentice
        assert a.deny_all == true, "#{name} 应拒收"
        assert a.deny_msg == "对不起，我云龙门不对外收徒。", name
      end
    end

    test "陈近南 4 键 ask_me 同闭包：疾电授艺 + shen 下限 + 凝血神爪 250", %{
      world: world
    } do
      npc = yl(world, "陈近南", "beijing:qingmu_dating")

      for key <- ["绝技", "绝招", "疾电", "凝血神爪"] do
        cfg = inquiry(npc, key)
        assert cfg["kind"] == "sect_master_grant", key
        assert cfg["perform_id"] == "ningxue-shenzhao/ji", key
        assert cfg["skill"] == "ningxue-shenzhao", key
        assert cfg["gate_order"] == "lpc_yunlong_chen", key
        # LPC ask_me 第二条：`if (! me->query("story/shenzhao"))`
        assert cfg["required_mark"] == "story/shenzhao", key
        assert cfg["mark_deny"] == "你打听这个干嘛？", key
        # LPC `shen < 1000000` → 「侠」字文案
        assert cfg["min_shen"] == 1_000_000, key
        assert cfg["shen_deny"] == "习武之人最重一个“侠”字，侠义方面你还做得不够！", key
        # LPC 末条 `query_skill("ningxue-shenzhao", 1) < 250`
        assert cfg["min_perform_skill"] == "ningxue-shenzhao", key
        assert cfg["min_levels"] == %{"ningxue-shenzhao" => 250}, key
        assert cfg["level_deny"]["ningxue-shenzhao"] == "你的凝血神爪还不到家，要多练练！", key
        assert cfg["maxed"] == "你真会开玩笑，会了还来找我。", key
        assert cfg["learned"] == "你学会了「疾电」这一招。", key
        assert cfg["improve_skills"] == ["claw"], key
        # 疾电无贡献门槛（LPC 不判 gongxian）
        refute Map.has_key?(cfg, "min_gongxian"), key
        refute Map.has_key?(cfg, "cost_gongxian"), key
      end

      # 2 条纯文本直答 + 2 条退会说明
      # "天地会" 为纯文本（LPC tiandihui.h do_join 首行 return，无可移植 map 结构）
      assert inquiry(npc, "天地会") == "只要是英雄好汉，都可以入我天地会(join tiandihui)。"
      assert inquiry(npc, "入会") == "还不快快如天地会一同反清复明。"

      for key <- ["退会", "tuihui"] do
        quit = inquiry(npc, key)
        assert quit["kind"] == "tiandihui_quit", key
        assert quit["party_name"] == "天地会", key
        assert quit["not_member_msg"] =~ "你还没加入我天地会呢，退什么退？", key
        assert quit["quit_say"] == "反清复明，就要坚贞志士，你去吧! ", key
      end
    end

    test "门控联验：陈近南 疾电 按 LPC 顺序（story → shen → 凝血神爪 → 过门）", %{
      world: world
    } do
      npc = yl(world, "陈近南", "beijing:qingmu_dating")
      cfg = inquiry(npc, "疾电")

      # 无 family 门：外派玩家（family 非云龙门）同样只按 story/shen/技能判定
      base = %{
        family: nil,
        marks: %{"story/shenzhao" => 1},
        shen: 1_000_000,
        gongxian: 0,
        performs: MapSet.new(),
        skills: %{"ningxue-shenzhao" => 250}
      }

      assert {:ok, "ningxue-shenzhao/ji", 0} =
               SectMaster.inquiry_grant(disciple(base), npc_stats(npc), cfg)

      # story/shenzhao 缺失 → 即使 shen 不足、技能未学也先命中 mark_deny
      no_mark = disciple(%{base | marks: %{}, shen: 0, skills: %{}})

      assert {:error, "你打听这个干嘛？\n"} = SectMaster.inquiry_grant(no_mark, npc_stats(npc), cfg)

      # 侠义不足（shen 0）→ shen_deny；LPC 的 shen 门早于技能门
      low_shen = disciple(%{base | shen: 0, skills: %{}})

      assert {:error, "习武之人最重一个“侠”字，侠义方面你还做得不够！\n"} =
               SectMaster.inquiry_grant(low_shen, npc_stats(npc), cfg)

      # 凝血神爪 249 → 「还不到家」（min_perform_skill 门）
      low_skill = disciple(%{base | skills: %{"ningxue-shenzhao" => 249}})

      assert {:error, "你的凝血神爪还不到家，要多练练！"} =
               SectMaster.inquiry_grant(low_skill, npc_stats(npc), cfg)

      # 完全未学 → skill_deny
      no_skill = disciple(%{base | skills: %{}})

      assert {:error, "你连这门功夫都没学，还谈什么绝招可言？\n"} =
               SectMaster.inquiry_grant(no_skill, npc_stats(npc), cfg)

      # 已学会 → maxed（先于 story 门）
      known = disciple(%{base | marks: %{}, performs: MapSet.new(["ningxue-shenzhao/ji"])})
      assert {:error, "你真会开玩笑，会了还来找我。\n"} = SectMaster.inquiry_grant(known, npc_stats(npc), cfg)
    end

    test "天地会 join 为死代码；退会两条键走 tiandihui_quit（tiandihui.h do_join 首行 return）", %{
      world: world
    } do
      # LPC tiandihui.h 的 do_join 首行即 notify_fail，永不可达 → 无「入会」可移植逻辑
      chen = yl(world, "陈近南", "beijing:qingmu_dating")
      assert is_map(chen.meta.inquiries)
      # "天地会" / "入会" 为纯文本（LPC tiandihui.h do_join 首行 return，死代码）
      assert chen.meta.inquiries["天地会"] == "只要是英雄好汉，都可以入我天地会(join tiandihui)。"
      assert chen.meta.inquiries["入会"] == "还不快快如天地会一同反清复明。"
      assert chen.meta.inquiries["退会"]["kind"] == "tiandihui_quit"
      assert chen.meta.inquiries["tuihui"]["kind"] == "tiandihui_quit"
    end
  end

  # ---------------------------------------------------------------------------
  # 大理段氏（duan / 段氏皇族）—— Task #838-#842 本批
  # LPC: kungfu/class/duan/{duan.h,*.c}（14 NPC / 14 ask_skill / 11 permit_recruit）
  # ---------------------------------------------------------------------------
end
