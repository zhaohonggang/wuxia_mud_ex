defmodule Kantele.World.DongfangBubaiTest do
  @moduledoc """
  Task #1634/B2：东方不败六条 ask_* 问询保真回归。
  
  - UCL 占位全部替换为可执行配置（5 条 sect_master_grant + 1 条 dongfang_kuihua）。
  - `special_skill/guimai` 免除「无性」门；其余性别翻脸开打。
  - `ask_kuihua` 演示链最终替换 pixie-jian 为 kuihua-mogong。
  """

  use ExUnit.Case, async: true

  alias Kantele.Character.{Combat, PlayerMeta, Stats, Vitals}
  alias Kantele.SectMaster
  alias Kantele.World.InquiryHandlers.DongfangKuihua
  alias Kantele.World.Loader

  setup_all do
    world = Kantele.World.TestWorld.load()

    # LPC `d/heimuya/house1.c` 用 `random(6)==1` 决定刷东方不败还是侍女；
    # UCL 对应 `room_object_sets "house1"`（1/6 东方不败）。所以 `world.characters`
    # 里不一定有东方不败 —— 定义本身始终在 `heimuya` zone 的 characters 表里。
    heimuya = Enum.find(world.zones, &(&1.id == "heimuya"))
    dongfang = heimuya.characters[:dongfang]

    %{world: world, npc: dongfang}
  end

  test "六条 inquiry 已落地为非占位配置并覆盖全部绝招 id", %{npc: npc} do
    assert npc, "东方不败应随 heimuya.ucl 加载"

    inquiries = npc.meta.inquiries

    for key <- ~w(葵花魔功 无声无息 无穷无尽 无边无际 无法无天 无双无对) do
      config = Map.get(inquiries, key)
      assert is_map(config), "#{key} 应为配置 map，不再是 unimplemented 字符串"
      refute Map.get(config, "kind") == nil, key
    end

    assert Map.get(inquiries, "葵花魔功")["kind"] == "dongfang_kuihua"

    performs =
      ~w(无声无息 无穷无尽 无边无际 无法无天 无双无对)
      |> Enum.map(&Map.get(inquiries, &1))
      |> Enum.map(&Map.get(&1, "perform_id"))
      |> MapSet.new()

    assert performs == MapSet.new(~w(
             kuihua-mogong/sheng
             kuihua-mogong/qiong
             pixie-jian/po
             kuihua-mogong/tian
             kuihua-mogong/ws
           ))
  end

  test "teach_skills 含 pixie-jian（max=450, gongxian=3）", %{npc: npc} do
    teach = npc.meta.teach
    assert teach[:teach_skills]["pixie-jian"] == %{max: 450, gongxian: 3}
  end

  test "无 no_teach 针对 pixie-jian（recognize_apprentice 放行本技能）", %{npc: npc} do
    teach = npc.meta.teach
    no_teach = if is_map(teach[:no_teach]), do: teach[:no_teach], else: %{}
    refute Map.has_key?(no_teach, "pixie-jian"), "pixie-jian 不应在 no_teach 中"
  end

  test "ask_kuihua 门槛：guimai 免性别门，未学/已学分两种拒绝", %{npc: npc} do
    config = npc.meta.inquiries["葵花魔功"]

    assert {:hostile} = DongfangKuihua.gate_error(student(%{gender: "男性"}), config)

    assert {:deny, "滚开！就凭你也配问这个？！"} =
             DongfangKuihua.gate_error(
               student(%{gender: "无性", pixie: 299, kuihua: 0}),
               config
             )

    assert {:deny, "下去好好练习，别来烦我！"} =
             DongfangKuihua.gate_error(
               student(%{gender: "无性", pixie: 299, kuihua: 50}),
               config
             )

    assert {:ok, 300} =
             DongfangKuihua.gate_error(
               student(%{gender: "无性", pixie: 300, guimai: true}),
               config
             )

    assert {:shake} =
             DongfangKuihua.gate_error(
               student(%{gender: "无性", pixie: 300, temp: %{"teach_kh" => true}}),
               config
             )
  end

  test "ask_skill1 无同门/贡献门，仅看 kuihua-mogong 等级", %{npc: npc} do
    config = npc.meta.inquiries["无声无息"]

    stats = %{
      skills: %{"kuihua-mogong" => 200},
      performs: MapSet.new(),
      gongxian: 0,
      shen: 0
    }

    assert {:ok, "kuihua-mogong/sheng", 0} = SectMaster.inquiry_grant(stats, %{}, config)

    low = %{stats | skills: %{"kuihua-mogong" => 199}}

    assert {:error, msg} = SectMaster.inquiry_grant(low, %{}, config)
    assert msg =~ "葵花魔功还不够娴熟"

    known = %{stats | performs: MapSet.new(["kuihua-mogong/sheng"])}

    assert {:error, msg} = SectMaster.inquiry_grant(known, %{}, config)
    assert msg =~ "不是已经传了你这招"
  end

  test "演示链收尾：删除 pixie-jian 并按 LPC 公式设置 kuihua-mogong" do
    token = 4242
    character = player(pixie: 400, token: token)

    conn = %Kalevala.Character.Conn{character: character}

    data = %{
      token: token,
      lv: 400,
      j: 0,
      target: 1,
      npc_room_id: "heimuya:house1",
      npc_name: "东方不败",
      demo_index: 1,
      final_success: true
    }

    updated_conn = DongfangKuihua.step(conn, %{data: data})
    updated = updated_conn.private.update_character
    skills = updated.meta.stats.skills

    refute Map.has_key?(skills, "pixie-jian")
    assert Map.get(skills, "kuihua-mogong") == 300
    refute Map.has_key?(updated.meta.temp, "teach_kh")
    refute Map.has_key?(updated.meta.temp, DongfangKuihua.teach_token_key())
  end

  # ---------- helpers ----------

  defp student(opts) do
    attributes =
      if Map.get(opts, :guimai),
        do: %{"special_skills" => %{"guimai" => true}},
        else: %{}

    %{
      attributes: attributes,
      meta: %{
        env: %{gender: Map.get(opts, :gender, "无性")},
        temp: Map.get(opts, :temp, %{}),
        stats: %{
          skills: %{
            "pixie-jian" => Map.get(opts, :pixie, 300),
            "kuihua-mogong" => Map.get(opts, :kuihua, 0)
          }
        }
      }
    }
  end

  defp player(opts) do
    stats = %Stats{
      combat_exp: 5_000_000,
      str: 50,
      int: 39,
      con: 50,
      dex: 62,
      skills: %{"pixie-jian" => Keyword.get(opts, :pixie, 400)},
      performs: MapSet.new()
    }

    meta = %PlayerMeta{
      stats: stats,
      vitals: %Vitals{
        qi: 10_000,
        max_qi: 10_000,
        jing: 5_000,
        max_jing: 5_000,
        neili: 5_000,
        max_neili: 5_000
      },
      combat: %Combat{},
      env: %{gender: "无性"},
      temp: %{
        "teach_kh" => true,
        DongfangKuihua.teach_token_key() => Keyword.get(opts, :token, 4242)
      }
    }

    %Kalevala.Character{
      id: "test:dongfang-player",
      name: "测试者",
      room_id: "heimuya:house1",
      pid: nil,
      brain: :player,
      attributes: %{},
      meta: meta
    }
  end
end
