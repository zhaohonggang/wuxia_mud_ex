defmodule Kantele.World.XiakedaoGiveLingTest do
  @moduledoc """
  #800/#1145 侠客岛张三「赏善罚恶令」give_ling 多状态门控（真实配置驱动）。
  
  LPC zhangsan2.c:78-121 逐条 return 门序：
  
      shen < -100000          → heng + say + kill_ob（敌对）
      force < 200             → "阁下内功不济…"
      weiwang < 100000        → "阁下非江湖成名人士…"
      martial-cognize < 200   → "阁下武学修养实在有限…"
      present(shangfa ling)   → "阁下也太贪心了吧！"
      query("lingpai") < 1    → "我手头上的赏善罚恶令已经全送出去了。"
      → nod + say + move 令牌
  
  引擎新增：`skill_gate_order`（"@weiwang" 插入点，表达 weiwang 夹在两个技能门
  之间的交错序）+ `min_skill_deny` 逐技能 map。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.GiveItem
  alias Kantele.World.Items
  alias Kantele.World.Loader

  @force_deny "阁下内功不济，这腊八粥你还是喝不得！"
  @weiwang_deny "阁下非江湖成名人士，还是请回吧！"
  @martial_deny "阁下武学修养实在有限，这腊八粥你还是不喝为好！"
  @greedy "阁下也太贪心了吧！"
  @exhausted "我手头上的赏善罚恶令已经全送出去了。"
  @success "拿去吧，记得上侠客岛喝腊八粥！"
  @hostile_say "尔等邪魔歪道，我正欲相除，你却反找上门来了！"

  defp conn(opts \\ []) do
    stats = %Stats{
      shen: Keyword.get(opts, :shen, 0),
      weiwang: Keyword.get(opts, :weiwang, 200_000),
      combat_exp: 1_000_000,
      skills: %{
        "force" => Keyword.get(opts, :force, 300),
        "martial-cognize" => Keyword.get(opts, :martial, 300)
      }
    }

    meta = %PlayerMeta{vitals: %Vitals{qi: 100}, stats: stats}

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "xiakedao:haigang",
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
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

  setup_all do
    world = Kantele.World.TestWorld.load()

    case Items.start_link(name: Items) do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> :ok
    end

    item =
      Enum.find(world.items, &(&1.id == "clone_lib:shangfaling")) ||
        raise("shangfaling not found")

    Items.put("clone_lib:shangfaling", item)

    zhangsan =
      Enum.find(world.characters, fn c ->
        c.name == "张三" and
          is_map(c.meta.inquiries) and Map.has_key?(c.meta.inquiries || %{}, "赏善罚恶令")
      end) || raise("张三 not found")

    %{
      config: zhangsan.meta.inquiries["赏善罚恶令"],
      state: Map.get(zhangsan.meta, :inquiry_state)
    }
  end

  defp data(remaining \\ 3) do
    %{
      asker_id: "player:test",
      asker_name: "测试玩家",
      npc_id: "xiakedao_zhangsan2",
      npc_name: "张三",
      npc_pid: self(),
      npc_room_id: "xiakedao:haigang",
      remaining: remaining
    }
  end

  describe "UCL 配置" do
    test "交错门序 + 逐技能文案 + 库存配置", %{config: config, state: state} do
      assert config["kind"] == "give_item"
      assert config["item"] == "clone_lib:shangfaling"
      assert config["unique"] in [true, "true"]
      assert config["hostile_shen"] == -100_000
      assert config["min_weiwang"] == 100_000
      assert config["min_skill_levels"] == %{"force" => 200, "martial_cognize" => 200}
      assert config["skill_gate_order"] == ["force", "@weiwang", "martial_cognize"]

      # loader 对 inquiries 子键做 `_`→`-` 归一
      assert config["min_skill_deny"]["force"] == @force_deny
      assert config["min_skill_deny"]["martial-cognize"] == @martial_deny

      assert config["count"] == "lingpai"
      assert config["exhausted"] == @exhausted
      assert config["success"] == @success
      assert config["already"] == @greedy

      # LPC reset() set("lingpai", 3)
      assert state == %{"lingpai" => 3}
    end
  end

  describe "give_ling 门序（真实驱动）" do
    test "shen < -100000：敌对分支（hostile_say，不发令牌）", %{config: config} do
      result = GiveItem.run(conn(shen: -200_000), config, data())

      # hostile 走房间广播（channel_changes），不写玩家 output
      broadcast_text =
        result.private.channel_changes
        |> Enum.map(fn
          {:publish, _ch, %Kalevala.Event{data: %{text: t}}, _opts, _fun} -> t
          {:publish, _ch, %Kalevala.Event{data: %{data: t}}, _opts, _fun} when is_binary(t) -> t
          _ -> ""
        end)
        |> Enum.join()

      assert broadcast_text =~ @hostile_say
      refute output_text(result) =~ @success
      assert result.character.inventory == []
    end

    test "force 不足 + weiwang 不足：先报内功（force 在 weiwang 前）", %{config: config} do
      result = GiveItem.run(conn(force: 150, weiwang: 50_000), config, data())
      text = output_text(result)

      assert text =~ @force_deny
      refute text =~ @weiwang_deny
    end

    test "force 达标 + weiwang 不足 + martial 不足：先报威望（weiwang 在 martial 前）",
         %{config: config} do
      result = GiveItem.run(conn(force: 300, weiwang: 50_000, martial: 150), config, data())
      text = output_text(result)

      assert text =~ @weiwang_deny
      refute text =~ @martial_deny
    end

    test "force/weiwang 达标 + martial 不足：报武学修养文案", %{config: config} do
      result = GiveItem.run(conn(force: 300, weiwang: 200_000, martial: 150), config, data())
      assert output_text(result) =~ @martial_deny
    end

    test "库存为 0：报已送完文案", %{config: config} do
      result = GiveItem.run(conn(), config, data(0))
      assert output_text(result) =~ @exhausted
    end

    test "全部门达标 + 有库存：发放令牌", %{config: config} do
      result = GiveItem.run(conn(), config, data(3))
      text = output_text(result)

      assert text =~ @success
      # give_items 走 put_character → private.update_character 快照
      updated = result.private.update_character || result.character
      assert length(updated.inventory) >= 1
      assert Enum.any?(updated.inventory, &(&1.item_id == "clone_lib:shangfaling"))
    end
  end
end
