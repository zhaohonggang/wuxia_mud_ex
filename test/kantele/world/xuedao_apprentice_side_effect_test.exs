defmodule Kantele.World.XuedaoApprenticeSideEffectTest do
  @moduledoc """
  #1577 血刀门/大轮寺 attempt_apprentice 拒绝副作用定向测试。
  
  覆盖 LPC 原文：
  - `xuedao/laozu.c:159-164`、`shanyong.c:101-106`、`baoxiang.c:95-101`、
    `shengdi.c:93-99`：非 bonze 先 `set_temp("pending/join_bonze", 1)` 再拒绝；
  - `baoxiang.c:103-108`、`shengdi.c:101-106`：`shen > 0` 时 say 后
    `this_object()->kill_ob(ob)`；
  - `xueshan/fawang.c:179-185`：非 bonze 只拒绝，不置 pending。
  
  同时验证 `npc_shop_event` 回执携带 `master_pid`，FamilyEvent 能据此投递
  `combat/start`（NPC 主动开战）。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Event
  alias Kantele.Character.FamilyEvent
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.SectMaster
  alias Kantele.World.Loader

  setup_all do
    world = Kantele.World.TestWorld.load()

    find = fn name ->
      Enum.find(world.characters, &(&1.name == name)) ||
        raise("找不到 NPC: #{name}")
    end

    %{
      baoxiang: find.("宝象").meta.apprentice,
      shengdi: find.("胜谛").meta.apprentice,
      laozu: find.("血刀老祖").meta.apprentice,
      shanyong: find.("善勇").meta.apprentice,
      fawang: find.("金轮法王").meta.apprentice
    }
  end

  defp player(opts \\ []) do
    family = Keyword.get(opts, :family)
    shen = Keyword.get(opts, :shen, -10_000)
    exp = Keyword.get(opts, :exp, 0)
    skills = Keyword.get(opts, :skills, %{"lamaism" => 50, "force" => 80})

    %Kalevala.Character{
      id: "player:test",
      name: "测试玩家",
      pid: self(),
      room_id: "xuedao:shandong2",
      meta: %PlayerMeta{
        vitals: %Vitals{max_neili: 1_000},
        stats: %Stats{skills: skills, shen: shen, combat_exp: exp, int: 30, per: 30},
        env: %{gender: "男性"},
        family: family,
        temp: %{}
      }
    }
  end

  defp recruit_data(apprentice, overrides \\ %{}) do
    %{
      ok: true,
      family: "血刀门",
      master_id: "xuedao:baoxiang",
      master_pid: self(),
      master_name: "宝象",
      student_name: "测试玩家",
      teach: %{family: "血刀门"},
      apprentice: apprentice
    }
    |> Map.merge(Map.new(overrides))
  end

  defp vision_text(conn) do
    conn.private.channel_changes
    |> Enum.map(fn
      {:publish, _channel, %Event{data: %{text: text}}, _opts, _error_fun} -> text
      _ -> ""
    end)
    |> Enum.join("")
  end

  describe "UCL 字段" do
    test "宝象/胜谛：class 拒绝置 pending，shen 上限主动开战", %{baoxiang: b, shengdi: s} do
      for gate <- [b, s] do
        assert gate.require_class == "bonze"
        assert gate.class_deny_pending == "pending/join_bonze"
        assert gate.class_deny == "你不是出家人，我们血刀门是不会收留的。如果你要出家，请找善勇师弟。"
        assert gate.max_shen_kill == true
        assert gate.max_shen_deny == "我正想找你们侠义道的晦气。"
      end
    end

    test "血刀老祖/善勇：class 拒绝置 pending；金轮法王不置", %{
      laozu: laozu,
      shanyong: shanyong,
      fawang: fawang
    } do
      assert laozu.class_deny_pending == "pending/join_bonze"
      assert laozu.class_deny =~ "去找善勇"
      assert laozu.max_shen_kill != true
      assert laozu.gate_order == "lpc_xuedao_exp_first"
      assert laozu.min_exp_deny =~ "实战经验也忒差"
      assert laozu.max_shen_deny =~ "连杀人都不会"

      assert shanyong.class_deny_pending == "pending/join_bonze"
      assert shanyong.class_deny =~ "kneel"
      assert shanyong.max_shen_kill != true

      assert fawang.class_deny =~ "清规戒律"
      assert fawang.class_deny_pending == nil
      assert fawang.max_shen_kill != true
      assert fawang.gate_order == "lpc_xuedao_exp_first"
      assert fawang.min_exp_deny =~ "实战经验不足"
      assert fawang.max_shen_deny =~ "成不了什么气候"
    end
  end

  describe "SectMaster.recruit_gate? 副作用结果" do
    test "非 bonze 优先返回 pending（即使 shen 已超上限）", %{baoxiang: gate} do
      assert {:error_with_temp, reason, "pending/join_bonze", 1} =
               SectMaster.recruit_gate?(nil, player(shen: 100), gate)

      assert reason =~ "你不是出家人"
    end

    test "bonze + shen > 0 返回 kill 结果", %{baoxiang: gate} do
      assert {:error_with_kill, reason} =
               SectMaster.recruit_gate?(nil, player(family: %{class: "bonze"}, shen: 100), gate)

      assert reason == "我正想找你们侠义道的晦气。\n"
    end

    test "bonze + shen <= 0 + 技能达标 → :ok", %{baoxiang: gate} do
      assert :ok =
               SectMaster.recruit_gate?(
                 nil,
                 player(family: %{class: "bonze"}, shen: 0),
                 gate
               )
    end

    test "血刀老祖：exp 门先于 shen 门（LPC laozu.c:167-177）", %{laozu: gate} do
      assert {:error, reason} =
               SectMaster.recruit_gate?(
                 nil,
                 player(
                   family: %{class: "bonze"},
                   shen: 0,
                   exp: 0,
                   skills: %{"lamaism" => 200, "mizong-neigong" => 200, "blade" => 200}
                 ),
                 gate
               )

      assert reason == "你的实战经验也忒差了，回去好好给我练功去！\n"
    end

    test "金轮法王：exp 门先于 shen 门（LPC fawang.c:187-197）", %{fawang: gate} do
      assert {:error, reason} =
               SectMaster.recruit_gate?(
                 nil,
                 player(
                   family: %{class: "bonze"},
                   shen: 0,
                   exp: 0,
                   skills: %{"mizong-neigong" => 200, "lamaism" => 200}
                 ),
                 gate
               )

      assert reason == "你的实战经验不足，还是回去再练练先。\n"
    end
  end

  describe "FamilyEvent 落地副作用" do
    test "非 bonze 拒绝时写入 meta.temp[pending/join_bonze]", %{baoxiang: gate} do
      result =
        FamilyEvent.result(
          build_conn(player()),
          %Event{topic: "family/result", data: recruit_data(gate)}
        )

      updated = result.private.update_character || result.character
      assert PlayerMeta.get_temp(updated.meta, "pending/join_bonze") == 1
      assert updated.meta.family == nil
    end

    test "shen > 0 时广播 LPC 台词并投递 combat/start", %{baoxiang: gate} do
      result =
        FamilyEvent.result(
          build_conn(player(family: %{class: "bonze"}, shen: 100)),
          %Event{topic: "family/result", data: recruit_data(gate)}
        )

      assert vision_text(result) =~ "我正想找你们侠义道的晦气。"

      assert_receive %Event{
                       topic: "combat/start",
                       data: %{enemy: %{id: "xuedao:baoxiang"}, type: "kill"}
                     },
                     1_000

      updated = result.private.update_character || result.character
      assert PlayerMeta.get_temp(updated.meta, "pending/join_bonze") == nil
      # 已有 bonze 身份保持不变；kill 分支不写门派、不置 pending。
      assert updated.meta.family == %{class: "bonze"}
    end
  end
end
