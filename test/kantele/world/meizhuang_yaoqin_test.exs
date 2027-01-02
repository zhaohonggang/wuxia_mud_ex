defmodule Kantele.World.MeizhuangYaoqinTest do
  @moduledoc """
  #876 黄钟公「白玉瑶琴/绿玉洞箫」（LPC huang.c:339-421）。
  
  qin 门序：family=梅庄 → 师父 id 匹配 → qixian-wuxingjian>=150 → tanqin-jifa>=150 →
  已持有（unique）→ NPC 有货（require_npc_item）→ 发放 + NPC 自补檀木琴
  （replenish_item，LPC new + move + wield）。
  
  xiao 门序：family=梅庄 → 师父 id 匹配 → owner_check 持有者遍历（:asker/:character/:outsider）→
  发放（silent_success，LPC 返回 1 无私发文本，无 replenish）。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.GiveItem
  alias Kantele.World.Items
  alias Kantele.World.Loader

  @qin_family_deny "你和本庄素无渊源，打听它干什么？"
  @qin_master_deny "只有我的弟子才配使用这白玉瑶琴。"
  @qin_qixian_deny "你还是下去将你的七弦无形剑练练再来吧。"
  @qin_tanqin_deny "你连琴都弹不好，干嘛还要用我这白玉瑶琴？"
  @qin_already "现在白玉瑶琴不就在你身上吗，为何无故来消遣老夫？"
  @qin_npc_missing "现在白玉瑶琴已经不在我这里了。"
  @qin_success "很好，既然这样，我这白玉瑶琴你就暂时拿去用吧。"

  @xiao_family_deny "你和本庄素无渊源，打听它干什么？"
  @xiao_master_deny "只有我的弟子才配使用这绿玉洞箫。"
  @xiao_owner_self "现在这绿玉洞箫不正是你拿着吗，为何无故来消遣老夫？"
  @xiao_owner_sect "绿玉洞箫现在暂时是你同门{name}在用，你要用就去找他吧。"
  @xiao_owner_outsider "我的绿玉洞箫现在落在了{name}手中，你去把它找回来吧！"

  defp conn(opts \\ []) do
    stats = %Stats{
      combat_exp: 1_000_000,
      shen: 0,
      skills: %{
        "qixian-wuxingjian" => Keyword.get(opts, :qixian, 200),
        "tanqin-jifa" => Keyword.get(opts, :tanqin, 200)
      }
    }

    meta = %PlayerMeta{
      vitals: %Vitals{qi: 100},
      stats: stats,
      family: %{
        name: Keyword.get(opts, :family, "梅庄"),
        master_id: Keyword.get(opts, :master_id, "meizhuang_huang")
      }
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "meizhuang/xiaowu",
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp qin_data do
    %{
      asker_id: "player:test",
      asker_name: "测试玩家",
      npc_id: "meizhuang_huang",
      npc_name: "黄钟公",
      npc_pid: self(),
      npc_room_id: "meizhuang/xiaowu",
      remaining: 1
    }
  end

  defp xiao_data(owner \\ nil) do
    %{
      asker_id: "player:test",
      asker_name: "测试玩家",
      npc_id: "meizhuang_huang",
      npc_name: "黄钟公",
      npc_pid: self(),
      npc_room_id: "meizhuang/xiaowu",
      remaining: 1,
      owner: owner
    }
  end

  setup_all do
    world = Kantele.World.TestWorld.load()

    case Items.start_link(name: Items) do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> :ok
    end

    for id <- ["clone_lib:yaoqin", "clone_lib:dongxiao", "meizhuang:qin"] do
      item = Enum.find(world.items, &(&1.id == id)) || raise("#{id} not found")
      Items.put(id, item)
    end

    huang = Enum.find(world.characters, &(&1.name == "黄钟公")) || raise("黄钟公 not found")

    %{
      qin_config: huang.meta.inquiries["白玉瑶琴"],
      xiao_config: huang.meta.inquiries["绿玉洞箫"],
      meta: huang.meta
    }
  end

  describe "UCL 配置" do
    test "qin give_item 门控配置逐项", %{qin_config: config} do
      assert config["kind"] == "give_item"
      assert config["item"] == "clone_lib:yaoqin"
      assert config["family"] == "梅庄"
      assert config["master_id"] in [true, "true"]
      assert config["min_skill_levels"] == %{"qixian_wuxingjian" => 150, "tanqin_jifa" => 150}
      # loader 对 inquiries 子键做 `_`→`-` 归一
      assert config["min_skill_deny"]["qixian-wuxingjian"] == @qin_qixian_deny
      assert config["min_skill_deny"]["tanqin-jifa"] == @qin_tanqin_deny
      assert config["unique"] in [true, "true"]
      assert config["already"] == @qin_already
      assert config["require_npc_item"] == "clone_lib:yaoqin"
      assert config["npc_missing_item_deny"] == @qin_npc_missing
      assert config["replenish_item"] == "meizhuang:qin"
      assert config["success"] == @qin_success
    end

    test "xiao give_item 门控配置逐项", %{xiao_config: config} do
      assert config["kind"] == "give_item"
      assert config["item"] == "clone_lib:dongxiao"
      assert config["family"] == "梅庄"
      assert config["master_id"] in [true, "true"]
      assert config["unique"] in [true, "true"]
      assert config["owner_check"] in [true, "true"]
      assert config["owner_item_label"] == "绿玉洞箫"
      assert config["owner_self_deny"] == @xiao_owner_self
      assert config["owner_sect_deny"] == @xiao_owner_sect
      assert config["owner_outsider_deny"] == @xiao_owner_outsider
      assert config["silent_success"] in [true, "true"]
    end

    test "create 单件持有者遍历：yaoqin singleton carry + qin fallback", %{meta: meta} do
      assert %{id: "clone_lib:yaoqin", singleton: true, fallback: "meizhuang:qin"} =
               Enum.find(meta.carry, &is_map/1)

      assert "quanzhen:greenrobe" in meta.carry
    end
  end

  describe "ask_qin 门序（真实驱动）" do
    test "非梅庄 → 素无渊源", %{qin_config: config} do
      result = GiveItem.run(conn(family: "武当派"), config, qin_data())
      assert output_text(result) =~ @qin_family_deny
    end

    test "师父 id 不符 → 只有我的弟子", %{qin_config: config} do
      result = GiveItem.run(conn(master_id: "other_master"), config, qin_data())
      assert output_text(result) =~ @qin_master_deny
    end

    test "七弦无形剑不足 → 逐技能文案", %{qin_config: config} do
      result = GiveItem.run(conn(qixian: 100), config, qin_data())
      assert output_text(result) =~ @qin_qixian_deny
    end

    test "琴技不足 → 文案", %{qin_config: config} do
      result = GiveItem.run(conn(tanqin: 50), config, qin_data())
      assert output_text(result) =~ @qin_tanqin_deny
    end

    test "全门达标 → 发放 + NPC 自补檀木琴事件", %{qin_config: config} do
      result = GiveItem.run(conn(), config, qin_data())
      assert output_text(result) =~ @qin_success

      updated = result.private.update_character || result.character
      assert Enum.any?(updated.inventory, &(&1.item_id == "clone_lib:yaoqin"))

      assert_receive %Kalevala.Event{topic: "npc/replenish", data: %{item_id: "meizhuang:qin"}},
                     500
    end
  end

  describe "ask_xiao 门序（真实驱动）" do
    test "非梅庄 → 素无渊源", %{xiao_config: config} do
      result = GiveItem.run(conn(family: "武当派"), config, xiao_data())
      assert output_text(result) =~ @xiao_family_deny
    end

    test "师父 id 不符 → 只有我的弟子", %{xiao_config: config} do
      result = GiveItem.run(conn(master_id: "other_master"), config, xiao_data())
      assert output_text(result) =~ @xiao_master_deny
    end

    test "提问者已持有 → owner_self_deny", %{xiao_config: config} do
      result = GiveItem.run(conn(), config, xiao_data(%{kind: :asker, name: "测试玩家", family: nil}))
      assert output_text(result) =~ @xiao_owner_self
    end

    test "同门持有 → owner_sect_deny", %{xiao_config: config} do
      result =
        GiveItem.run(conn(), config, xiao_data(%{kind: :character, name: "同门师兄", family: "梅庄"}))

      assert output_text(result) =~ String.replace(@xiao_owner_sect, "{name}", "同门师兄")
    end

    test "异派持有 → owner_outsider_deny", %{xiao_config: config} do
      result =
        GiveItem.run(conn(), config, xiao_data(%{kind: :character, name: "外人", family: "武当派"}))

      assert output_text(result) =~ String.replace(@xiao_owner_outsider, "{name}", "外人")
    end

    test "无人持有 → 发放（silent_success，无私发文本）", %{xiao_config: config} do
      result = GiveItem.run(conn(), config, xiao_data(%{kind: :npc, name: "黄钟公", family: nil}))
      # silent_success：不私发 success 文案
      assert output_text(result) == ""

      updated = result.private.update_character || result.character
      assert Enum.any?(updated.inventory, &(&1.item_id == "clone_lib:dongxiao"))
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
