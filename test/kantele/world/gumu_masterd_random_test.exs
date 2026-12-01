defmodule Kantele.World.GumuMasterdRandomTest do
  @moduledoc """
  #1004 古墓派 21 条 `teach_pfm` 的 `masterd.c random(4)/random(5)` 文案与动态敬称。

  LPC `adm/daemons/masterd.c:77-105,214-261,300-334`：
  - 非同门 → `RANK_D->query_respect(who) + "与我" + family + "素无渊源，不知此话从何说起。"`；
  - 已学会 → `random(4)` 四句；
  - 未配 `msg1` → 演示文案 `random(4)`；
  - 成功私聊 → `random(5)` 五句。

  UCL 曾把 `maxed`/`learned` 钉成固定一句，本批去掉这两键让既有引擎缺省分支按 LPC 随机；
  `family_deny` 用 `{respect}` 占位，在拒绝路径经 `SectMasterGrant` 替换。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character
  alias Kalevala.Character.Conn
  alias Kantele.Character.{PlayerMeta, Stats, Vitals}
  alias Kantele.SectMaster
  alias Kantele.World.InquiryHandlers.SectMasterGrant
  alias Kantele.World.Loader
  alias Kantele.World.NpcActions.Helpers

  setup_all do
    world = Loader.load()

    npcs =
      ["李莫愁", "林朝英", "小龙女", "杨过"]
      |> Enum.map(fn name ->
        Enum.find(world.characters, &(&1.name == name and &1.meta.zone_id == "clone_lib")) ||
          raise("#{name} not found")
      end)

    %{
      grants:
        npcs
        |> Enum.flat_map(fn npc ->
          npc.meta.inquiries
          |> Map.values()
          |> Enum.filter(&is_map/1)
          |> Enum.filter(&(&1["kind"] == "sect_master_grant"))
        end)
    }
  end

  defp conn(opts \\ []) do
    stats = %Stats{
      skills: Keyword.get(opts, :skills, %{"yunzhou-fufa" => 60}),
      gongxian: Keyword.get(opts, :gongxian, 50),
      shen: Keyword.get(opts, :shen, -80_000),
      performs: Keyword.get(opts, :performs, MapSet.new())
    }

    meta = %PlayerMeta{
      vitals: %Vitals{max_neili: 6000},
      stats: stats,
      family: %{name: Keyword.get(opts, :family, "古墓派")},
      env: %{gender: "男性", age: 20}
    }

    %Conn{
      character: %Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "gumu:liangong3",
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp data do
    %{
      asker_id: "player:test",
      asker_name: "测试玩家",
      npc_id: "gumu_li",
      npc_family: "古墓派",
      npc_name: "李莫愁",
      perform_name: "风魔舞"
    }
  end

  defp private_texts(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Conn.Text{data: text} -> [text]
      _ -> []
    end)
  end

  test "21 条 grant 不再钉死 maxed/learned，恢复 masterd 随机分支", %{grants: grants} do
    assert length(grants) == 21
    assert Enum.all?(grants, &(&1["gate_order"] == "lpc_masterd"))
    assert Enum.all?(grants, &(not Map.has_key?(&1, "maxed")))
    assert Enum.all?(grants, &(not Map.has_key?(&1, "learned")))
    assert Enum.all?(grants, &(not Map.has_key?(&1, "msg_one")))
  end

  test "17 条非 free grant 的同门拒绝恢复 LPC 动态敬称逐字文案", %{grants: grants} do
    non_free =
      Enum.reject(grants, &(&1["no_family_check"] == "true" or &1["no_family_check"] == true))

    free =
      Enum.filter(grants, &(&1["no_family_check"] == "true" or &1["no_family_check"] == true))

    assert length(non_free) == 17
    assert length(free) == 4

    for cfg <- non_free do
      assert cfg["family_deny"] == "{respect}与我古墓派素无渊源，不知此话从何说起。"
    end
  end

  test "已学会时 SectMaster 按 masterd.c random(4) 四句随机，不再固定一句" do
    cfg = %{
      "gate_order" => "lpc_masterd",
      "perform_id" => "yunzhou-fufa/feng",
      "skill" => "yunzhou-fufa"
    }

    player = %{
      family: "古墓派",
      shen: -80_000,
      gongxian: 50,
      skills: %{"yunzhou-fufa" => 60},
      performs: MapSet.new(["yunzhou-fufa/feng"])
    }

    variants = Enum.map(SectMaster.masterd_maxed_variants(), &(&1 <> "\n"))

    msgs =
      for _ <- 1..40 do
        {:error, msg} = SectMaster.inquiry_grant(player, %{family: "古墓派"}, cfg)
        msg
      end

    assert length(variants) == 4
    assert Enum.all?(msgs, &(&1 in variants))
    assert length(Enum.uniq(msgs)) > 1
  end

  test "非同门拒绝把 {respect} 替换为 RANK_D 等价敬称" do
    world = Loader.load()
    li = Enum.find(world.characters, &(&1.name == "李莫愁"))
    cfg = li.meta.inquiries["风魔舞"]
    outsider = conn(family: "全真派")
    respect = Helpers.respect(outsider.character)

    result = SectMasterGrant.run(outsider, cfg, data())

    assert private_texts(result) |> Enum.join() =~
             "#{respect}与我古墓派素无渊源，不知此话从何说起。"
  end

  test "成功文案按 masterd.c random(5) 五句随机" do
    world = Loader.load()
    li = Enum.find(world.characters, &(&1.name == "李莫愁"))
    cfg = li.meta.inquiries["风魔舞"]
    variants = SectMaster.masterd_success_variants()

    texts =
      for _ <- 1..40 do
        result = SectMasterGrant.run(conn(), cfg, data())
        [text] = private_texts(result)
        text
      end

    assert length(variants) == 5
    assert Enum.all?(texts, &(String.trim(&1) in variants))
    assert length(Enum.uniq(texts)) > 1
  end
end
