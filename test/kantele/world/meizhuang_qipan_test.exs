defmodule Kantele.World.MeizhuangQipanTest do
  @moduledoc """
  #875 黑白子「玄铁棋盘」ask_qipan（LPC heibai.c:300-336）。
  
  门序：family=梅庄 → 师父 id 匹配 → fenglei-panfa>=150 → chess>=100 →
  已持有（unique）→ NPC 有货（require_npc_item）→ 发放 + NPC 自补铁棋盘
  （`replenish_item`，LPC new + move + wield）。
  
  另含 create() 全服单件持有者遍历（LPC heibai.c:104-118，同 #893 机制）：
  玄铁棋盘无人持有 → 拿；已有持有者 → fallback 铁棋盘；handing = 棋子。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.GiveItem
  alias Kantele.World.Items
  alias Kantele.World.Loader

  @family_deny "你和本庄素无渊源，打听它干什么？"
  @master_deny "只有我的弟子才配使用这玄铁棋盘。"
  @panfa_deny "你还是下去将你的风雷盘法练练再来吧。"
  @chess_deny "你连奕棋都不会，用我这宝贝干嘛？"
  @greedy "现在玄铁棋盘不就在你身上吗，怎么老是跟我纠缠不休？"
  @success "很好，既然这样，我这玄铁棋盘你就暂时拿去用吧。"

  defp conn(opts \\ []) do
    stats = %Stats{
      combat_exp: 1_000_000,
      shen: 0,
      skills: %{
        "fenglei-panfa" => Keyword.get(opts, :panfa, 200),
        "chess" => Keyword.get(opts, :chess, 150)
      }
    }

    meta = %PlayerMeta{
      vitals: %Vitals{qi: 100},
      stats: stats,
      # master_id 在 meta.family（own_disciple? 读 family.master_id）
      family: %{
        name: Keyword.get(opts, :family, "梅庄"),
        master_id: Keyword.get(opts, :master_id, "meizhuang_heibai")
      }
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "meizhuang/qishi",
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp data do
    %{
      asker_id: "player:test",
      asker_name: "测试玩家",
      npc_id: "meizhuang_heibai",
      npc_name: "黑白子",
      npc_pid: self(),
      npc_room_id: "meizhuang/qishi",
      remaining: 1
    }
  end

  setup_all do
    world = Kantele.World.TestWorld.load()

    case Items.start_link(name: Items) do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> :ok
    end

    for id <- ["clone_lib:qipan", "meizhuang:qipan"] do
      item = Enum.find(world.items, &(&1.id == id)) || raise("#{id} not found")
      Items.put(id, item)
    end

    heibai = Enum.find(world.characters, &(&1.name == "黑白子")) || raise("黑白子 not found")

    %{
      config: heibai.meta.inquiries["玄铁棋盘"],
      meta: heibai.meta
    }
  end

  describe "UCL 配置" do
    test "give_item 门控配置逐项", %{config: config} do
      assert config["kind"] == "give_item"
      assert config["item"] == "clone_lib:qipan"
      assert config["family"] == "梅庄"
      assert config["master_id"] in [true, "true"]
      assert config["min_skill_levels"] == %{"fenglei_panfa" => 150, "chess" => 100}
      # loader 对 inquiries 子键做 `_`→`-` 归一
      assert config["min_skill_deny"]["fenglei-panfa"] == @panfa_deny
      assert config["min_skill_deny"]["chess"] == @chess_deny
      assert config["require_npc_item"] == "clone_lib:qipan"
      assert config["npc_missing_item_deny"] == "现在玄铁棋盘已经不在我这里了。"
      assert config["replenish_item"] == "meizhuang:qipan"
      assert config["success"] == @success
      assert config["already"] == @greedy
    end

    test "create 单件持有者遍历：singleton carry + fallback + handing", %{meta: meta} do
      assert %{id: "clone_lib:qipan", singleton: true, fallback: "meizhuang:qipan"} =
               Enum.find(meta.carry, &is_map/1)

      assert "clone_lib:cloth" in meta.carry
      assert meta.handing == "meizhuang:qizi"
    end
  end

  describe "ask_qipan 门序（真实驱动）" do
    test "非梅庄 → 素无渊源", %{config: config} do
      result = GiveItem.run(conn(family: "武当派"), config, data())
      assert output_text(result) =~ @family_deny
    end

    test "师父 id 不符 → 只有我的弟子", %{config: config} do
      result = GiveItem.run(conn(master_id: "other_master"), config, data())
      assert output_text(result) =~ @master_deny
    end

    test "风雷盘法不足 → 逐技能文案", %{config: config} do
      result = GiveItem.run(conn(panfa: 100), config, data())
      assert output_text(result) =~ @panfa_deny
    end

    test "棋艺不足 → 奕棋文案", %{config: config} do
      result = GiveItem.run(conn(chess: 50), config, data())
      assert output_text(result) =~ @chess_deny
    end

    test "全门达标 → 发放 + NPC 自补铁棋盘事件", %{config: config} do
      result = GiveItem.run(conn(), config, data())
      assert output_text(result) =~ @success

      updated = result.private.update_character || result.character
      assert Enum.any?(updated.inventory, &(&1.item_id == "clone_lib:qipan"))

      assert_receive %Kalevala.Event{topic: "npc/replenish", data: %{item_id: "meizhuang:qipan"}},
                     500
    end
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %Conn.Text{data: data} -> data
      %Conn.EventText{text: %Conn.Text{data: data}} -> data
      _ -> ""
    end)
    |> Enum.join()
  end
end
