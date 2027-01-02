defmodule Kantele.World.GaibangHongYuzhuTest do
  @moduledoc """
  GAP #991 洪七公 `ask_me` 玉竹杖持有者状态机定向测试。
  
  LPC 依据：`kungfu/class/gaibang/hong.c:889-938`。
  四道前置门：门派 → 师父 → 打狗棒法 150 → 侠义 80000；
  随后五分支：本人持有 / 非角色持有 / 丐帮同门 / 外人 / 发放。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.GiveItem
  alias Kantele.World.Items
  alias Kantele.World.Loader

  setup_all do
    world = Kantele.World.TestWorld.load()
    hong = Enum.find(world.characters, &(&1.name == "洪七公")) || raise "洪七公 not found"

    case Items.start_link(name: Items) do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> :ok
    end

    item = Enum.find(world.items, &(&1.id == "clone_lib:yuzhu")) || raise "yuzhu not found"
    Items.put("clone_lib:yuzhu", item)

    %{
      config: hong.meta.inquiries["玉竹杖"] || raise("玉竹杖 inquiry not found")
    }
  end

  defp conn(opts \\ []) do
    stats = %Stats{
      combat_exp: 500_000,
      shen: Keyword.get(opts, :shen, 100_000),
      skills: %{"dagou-bang" => Keyword.get(opts, :skill, 150)}
    }

    meta = %PlayerMeta{
      vitals: %Vitals{qi: 100},
      stats: stats,
      family: %{
        name: Keyword.get(opts, :family, "丐帮"),
        master_id: Keyword.get(opts, :master_id, "gaibang_hong")
      }
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "gaibang:hong",
        inventory: [],
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp data(owner \\ nil) do
    base = %{
      asker_id: "player:test",
      asker_name: "测试玩家",
      npc_id: "gaibang_hong",
      npc_name: "洪七公",
      npc_pid: self(),
      npc_room_id: "gaibang:hong",
      remaining: 1
    }

    if is_nil(owner), do: base, else: Map.put(base, :owner, owner)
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

  defp channel_texts(conn) do
    conn.private.channel_changes
    |> Enum.map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  describe "UCL 数据落位" do
    test "玉竹杖占位符已替换为 give_item，四门与五分支逐字落位", %{config: config} do
      assert config["kind"] == "give_item"
      assert config["item"] == "clone_lib:yuzhu"
      assert config["family"] == "丐帮"
      assert config["master_id"] in [true, "true"]
      assert config["master_before_gates"] in [true, "true"]
      assert config["skill_before_shen"] in [true, "true"]
      assert config["plain_denies"] in [true, "true"]
      assert config["min_skill_levels"] == %{"dagou_bang" => 150}
      assert config["min_shen"] == 80_000
      assert config["owner_check"] in [true, "true"]
      assert config["owner_self_deny"] =~ "不就是你拿着吗"
      assert config["owner_lost_deny"] == "玉竹杖现在不在我这里。"
      assert config["owner_sect_deny"] =~ "你同门{name}在用"
      assert config["owner_outsider_deny"] =~ "你去把它找回来吧"
      assert config["success"] == "这根玉竹杖你就暂时拿去用吧，可别给我丐帮丢脸。"
    end
  end

  describe "四道前置门（LPC 原序）" do
    test "非丐帮 → 你问这个干嘛", %{config: config} do
      result = GiveItem.run(conn(family: "武当派"), config, data())
      assert output_text(result) =~ "你问这个干嘛？呆一边去。"
      refute output_text(result) =~ "大侠"
    end

    test "非洪七公弟子 → 就凭你也想用玉竹杖", %{config: config} do
      result = GiveItem.run(conn(master_id: "bai_shijing"), config, data())
      assert output_text(result) =~ "嘿，就凭你也想用玉竹杖？"
    end

    test "棒法不足 → 棒法门先于侠义门", %{config: config} do
      result = GiveItem.run(conn(skill: 149, shen: 0), config, data())
      assert output_text(result) =~ "就你这样的棒法也想用玉竹杖？"
      refute output_text(result) =~ "侠义"
    end

    test "侠义不足 → 侠义门", %{config: config} do
      result = GiveItem.run(conn(shen: 79_999), config, data())
      assert output_text(result) =~ "你侠义之事做得不够，我岂能将丐帮信物交与你？"
    end
  end

  describe "五分支持有者状态机" do
    test "自己持有 → 不就是你拿着吗", %{config: config} do
      result = GiveItem.run(conn(), config, data(%{kind: :asker, name: "测试玩家"}))
      assert output_text(result) =~ "玉竹杖不就是你拿着吗，怎么还反倒问起我来了？"
    end

    test "非角色持有 → 现在不在我这里", %{config: config} do
      result = GiveItem.run(conn(), config, data(%{kind: :object, name: "玉竹杖"}))
      assert output_text(result) =~ "玉竹杖现在不在我这里。"
    end

    test "丐帮同门持有 → 你同门X在用", %{config: config} do
      owner = %{kind: :character, name: "鲁有脚", family: "丐帮", master_id: nil}
      result = GiveItem.run(conn(), config, data(owner))
      assert output_text(result) =~ "玉竹杖现在暂时是你同门鲁有脚在用，你要用就去找他吧。"
    end

    test "外人持有 → 落在了X手中", %{config: config} do
      owner = %{kind: :character, name: "欧阳克", family: "白驼山", master_id: nil}
      result = GiveItem.run(conn(), config, data(owner))
      assert output_text(result) =~ "本帮的玉竹杖现在落在了欧阳克手中，你去把它找回来吧。"
    end

    test "发放：物品在洪七公身上 → 原文成功 + give 广播", %{config: config} do
      result = GiveItem.run(conn(), config, data(%{kind: :npc, name: "洪七公"}))

      assert output_text(result) =~ "这根玉竹杖你就暂时拿去用吧，可别给我丐帮丢脸。"
      # LPC `message_vision("$N拿出玉竹杖给$n。", this_object(), me)`：`$N` 是
      # 洪七公、`$n` 是提问者，两者都在发布侧就地替换（#977 修正：此前 `{npc}`
      # 被留给 VisionView 渲染成玩家自己）。
      assert channel_texts(result) =~ "洪七公拿出玉竹杖给测试玩家。"
    end
  end
end
