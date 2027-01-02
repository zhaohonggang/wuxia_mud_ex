defmodule Kantele.World.HuashanRecruitDelayTest do
  @moduledoc """
  #744 华山岳不群/岳夫人 `attempt_apprentice` 收徒名额与延迟收徒定向测试。
  
  LPC 依据：`kungfu/class/huashan/yue-buqun.c:46,157-164`、
  `yue-wife.c:34,93-100,143-146`：
  
      set("apprentice_available", 3);
      void attempt_apprentice(object ob) {
        if( query("apprentice_available") ) {
          if( find_call_out("do_recruit") != -1 ) command("say 慢著，一个一个来。");
          else call_out("do_recruit", 2, ob);
        } else command("say 老夫今天已经收了三个弟子，不想再收徒了。");
      }
  
  注：LPC `recruit_apprentice` 的 `add("apprentice_availavble", -1)` 拼写错误
  （原文如此），计数从不递减，故名额分支实际不可达；本实现按原文读
  `apprentice_available` 并保留拒绝文案。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Event
  alias Kantele.Character.FamilyEvent
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.Loader

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  defp npc(world, alias_key) do
    Enum.find(world.characters, fn c ->
      Enum.any?(c.meta.aliases || [], &(&1 == alias_key))
    end)
  end

  defp apprentice_of(world, alias_key) do
    npc(world, alias_key).meta.apprentice
  end

  defp build_player(temp \\ %{}) do
    %Kalevala.Character{
      id: "player:test",
      name: "测试玩家",
      pid: self(),
      room_id: "huashan:zhengqi",
      meta: %PlayerMeta{
        vitals: %Kantele.Character.Vitals{max_neili: 2000},
        stats: %Stats{
          skills: %{"huashan-xinfa" => 150, "huashan-jian" => 150},
          shen: 30_000,
          combat_exp: 500_000
        },
        env: %{gender: "男性"},
        temp: temp
      }
    }
  end

  defp recruit_data(apprentice) do
    %{
      ok: true,
      family: "华山派",
      master_id: "npc:huashan_yue_buqun",
      master_name: "岳不群",
      student_name: "测试玩家",
      teach: %{family: "华山派"},
      apprentice: apprentice
    }
  end

  defp vision_text(conn) do
    (conn.private.channel_changes || [])
    |> Enum.map(fn
      {:publish, _channel, %Event{data: %{text: text}}, _opts, _error_fun} -> text
      _ -> ""
    end)
    |> Enum.join("")
  end

  describe "UCL 数据落位" do
    test "岳不群/岳夫人名额与延迟配置", %{world: world} do
      for key <- ["huashan_yue_buqun", "huashan_yue_wife"] do
        ap = apprentice_of(world, key)
        assert ap.apprentice_available == 3
        assert ap.recruit_delay_ms == 2000
        assert is_binary(ap.busy_say)
      end

      assert apprentice_of(world, "huashan_yue_buqun").quota_deny =~ "三个弟子"
      assert apprentice_of(world, "huashan_yue_wife").quota_deny =~ "今天好累"
    end
  end

  describe "延迟收徒行为" do
    test "未置 pending → 不立即回话，2 秒后投递 family/recruit-delayed", %{world: world} do
      ap = apprentice_of(world, "huashan_yue_buqun")
      conn = build_conn(build_player())

      result = FamilyEvent.result(conn, %Event{topic: "family/result", data: recruit_data(ap)})

      # LPC call_out 期间 NPC 不说话
      assert vision_text(result) == ""
      # temp 标记已落位
      updated = result.private.update_character || result.character
      assert PlayerMeta.get_temp(updated.meta, "pending/recruit_delay") == 1

      assert_receive %Event{topic: "family/recruit-delayed", data: data}, 3_000
      assert data.recruit_delayed == true
    end

    test "已置 pending → 慢著，一个一个来", %{world: world} do
      ap = apprentice_of(world, "huashan_yue_buqun")
      conn = build_conn(build_player(%{"pending/recruit_delay" => 1}))

      result = FamilyEvent.result(conn, %Event{topic: "family/result", data: recruit_data(ap)})

      assert vision_text(result) =~ "慢著，一个一个来"
    end

    test "名额为 0 → 逐字拒绝文案", %{world: world} do
      ap = Map.put(apprentice_of(world, "huashan_yue_wife"), :apprentice_available, 0)
      conn = build_conn(build_player())

      result = FamilyEvent.result(conn, %Event{topic: "family/result", data: recruit_data(ap)})

      assert vision_text(result) =~ "今天好累"
    end

    test "延迟到期回执 → 正常走门控并收徒", %{world: world} do
      ap = apprentice_of(world, "huashan_yue_buqun")
      conn = build_conn(build_player(%{"pending/recruit_delay" => 1}))
      data = Map.put(recruit_data(ap), :recruit_delayed, true)

      result =
        FamilyEvent.recruit_delayed(conn, %Event{topic: "family/recruit-delayed", data: data})

      enrolled = result.private.update_character || result.character
      assert enrolled.meta.family.name == "华山派"
      assert PlayerMeta.get_temp(enrolled.meta, "pending/recruit_delay") == nil
    end
  end
end
