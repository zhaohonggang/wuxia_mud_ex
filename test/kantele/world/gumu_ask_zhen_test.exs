defmodule Kantele.World.GumuAskZhenTest do
  @moduledoc """
  GAP #999 古墓派 `ask_zhen` 定向测试。
  
  LPC 依据：
  - `kungfu/class/gumu/li.c:260-294` 李莫愁问冰魄银针（master_name / 冰魄神针 100 / 库存 3 / reset 4+random(2)）。
  - `kungfu/class/gumu/longnv.c:133-152,240-243` 小龙女问玉蜂针（古墓派 / 玉蜂针 100 / 库存 3 / reset 4+random(2)）。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kantele.Character.{NonPlayerMeta, NpcShopEvent, PlayerMeta, Stats, Vitals}
  alias Kantele.World.{InquiryHandlers.GiveItem, Items, Loader}

  import Kalevala.ConnTest

  setup_all do
    world = Kantele.World.TestWorld.load()

    li = Enum.find(world.characters, &(&1.name == "李莫愁")) || raise "李莫愁 not found"
    longnv = Enum.find(world.characters, &(&1.name == "小龙女")) || raise "小龙女 not found"

    case Items.start_link(name: Items) do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> :ok
    end

    for id <- ["gumu:bingpo_zhen", "gumu:yufeng_zhen"] do
      item = Enum.find(world.items, &(&1.id == id)) || raise "#{id} not found"
      Items.put(id, item)
    end

    %{
      li: li.meta.inquiries["冰魄银针"] || raise("冰魄银针 inquiry not found"),
      longnv: longnv.meta.inquiries["玉蜂针"] || raise("玉蜂针 inquiry not found"),
      li_meta: li.meta,
      longnv_meta: longnv.meta
    }
  end

  defp player_conn(opts \\ []) do
    npc = Keyword.get(opts, :npc, :li)

    skill =
      case npc do
        :li -> "bingpo_zhen"
        :longnv -> "yufeng_zhen"
      end

    stats = %Stats{
      combat_exp: 400_000,
      skills: %{skill => Keyword.get(opts, :skill, 100)}
    }

    meta = %PlayerMeta{
      vitals: %Vitals{qi: 100},
      stats: stats,
      family: %{
        name: Keyword.get(opts, :family, "古墓派"),
        master_name: Keyword.get(opts, :master_name, "李莫愁"),
        master_id: Keyword.get(opts, :master_id, "gumu_li")
      }
    }

    {npc_id, room_id} =
      case npc do
        :li -> {"gumu_li", "gumu:li"}
        :longnv -> {"gumu_longnv", "gumu:longnv"}
      end

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: room_id,
        inventory: [],
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{},
      assigns: %{npc_id: npc_id}
    }
  end

  defp data(opts \\ []) do
    npc = Keyword.get(opts, :npc, :li)

    {npc_id, npc_name, room_id} =
      case npc do
        :li -> {"gumu_li", "李莫愁", "gumu:li"}
        :longnv -> {"gumu_longnv", "小龙女", "gumu:longnv"}
      end

    %{
      asker_id: "player:test",
      asker_name: "测试玩家",
      npc_id: npc_id,
      npc_name: npc_name,
      npc_pid: self(),
      npc_room_id: room_id,
      remaining: Keyword.get(opts, :remaining, 3)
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

  defp channel_texts(conn) do
    conn.private.channel_changes
    |> Enum.map(fn
      {:publish, _channel, %Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  describe "UCL 数据落位（占位符已替换）" do
    test "李莫愁冰魄银针：master_name/技能/库存/reset/文案", %{li: config, li_meta: meta} do
      assert config["kind"] == "give_item"
      assert config["item"] == "gumu:bingpo_zhen"
      assert config["count"] == "bingpo_zhen"
      assert config["plain_denies"] in [true, "true"]
      assert config["master_name"] == "李莫愁"
      assert config["min_skill_levels"] == %{"bingpo_zhen" => 100}
      assert config["master_name_deny"] =~ "{respect}与我毫无瓜葛"
      assert config["min_skill_deny"] =~ "{respect}的冰魄神针手法火候还不到家"
      assert config["exhausted"] == "你来晚了，我手头的冰魄银针已经发完了。"

      assert meta.inquiry_state["bingpo_zhen"] == 3
      assert meta.reset_interval == 900
      assert is_integer(meta.reset_inquiry_state["bingpo_zhen"])
      assert meta.reset_inquiry_rolls == %{"bingpo_zhen" => {4, 2}}
    end

    test "小龙女玉蜂针：门派/技能/库存/reset/文案", %{longnv: config, longnv_meta: meta} do
      assert config["kind"] == "give_item"
      assert config["item"] == "gumu:yufeng_zhen"
      assert config["count"] == "yfzhen_count"
      assert config["plain_denies"] in [true, "true"]
      assert config["family"] == "古墓派"
      assert config["min_skill_levels"] == %{"yufeng_zhen" => 100}
      assert config["family_deny"] =~ "{respect}与本派毫无瓜葛"
      assert config["exhausted"] == "你来晚了，我手头的玉蜂针已经发完了。"

      assert meta.inquiry_state["yfzhen_count"] == 3
      assert meta.reset_interval == 900
      assert is_integer(meta.reset_inquiry_state["yfzhen_count"])
      assert meta.reset_inquiry_rolls == %{"yfzhen_count" => {4, 2}}
    end
  end

  describe "李莫愁 ask_zhen" do
    test "非李莫愁弟子 → RANK_D 敬称前缀 + 原文拒绝", %{li: config} do
      result = GiveItem.run(player_conn(master_name: "小龙女"), config, data())

      assert output_text(result) =~ "壮士与我毫无瓜葛，何以问起我的暗器？"
      refute output_text(result) =~ "{respect}"
    end

    test "冰魄神针不足 100 → 技能门文案带敬称", %{li: config} do
      result = GiveItem.run(player_conn(skill: 99), config, data())

      assert output_text(result) =~ "壮士的冰魄神针手法火候还不到家"
      refute output_text(result) =~ "你已经发完了"
    end

    test "库存耗尽 → 原文拒绝（不加敬称）", %{li: config} do
      result = GiveItem.run(player_conn(), config, data(remaining: 0))

      assert output_text(result) =~ "你来晚了，我手头的冰魄银针已经发完了。"
      refute output_text(result) =~ "壮士"
    end

    test "发放：原文成功 + ANSI message_vision + 库存扣减回执", %{li: config} do
      result = GiveItem.run(player_conn(), config, data())

      assert output_text(result) =~ "好吧，这根冰魄银针你先拿去用吧。"
      assert channel_texts(result) =~ "李莫愁拿出一根"
      assert channel_texts(result) =~ "冰魄银针"
      assert channel_texts(result) =~ "递给测试玩家。"
      assert channel_texts(result) =~ ~r/\e\[1;33m/
      assert channel_texts(result) =~ ~r/\e\[0m/
      refute channel_texts(result) =~ "{HIW}"

      assert_receive %Event{topic: "npc/inquiry_consume", data: %{count_key: "bingpo_zhen"}}, 100
    end
  end

  describe "小龙女 ask_zhen" do
    test "非古墓派 → RANK_D 敬称前缀 + 原文拒绝", %{longnv: config} do
      result =
        GiveItem.run(
          player_conn(npc: :longnv, family: "武当派", master_name: "小龙女"),
          config,
          data(npc: :longnv)
        )

      assert output_text(result) =~ "壮士与本派毫无瓜葛，何以问起本派暗器？"
    end

    test "玉蜂针不足 100 → 技能门文案带敬称", %{longnv: config} do
      result = GiveItem.run(player_conn(npc: :longnv, skill: 99), config, data(npc: :longnv))

      assert output_text(result) =~ "壮士的玉蜂针手法火候还不到家"
    end

    test "库存耗尽 → 原文拒绝", %{longnv: config} do
      result =
        GiveItem.run(
          player_conn(npc: :longnv),
          config,
          data(npc: :longnv, remaining: 0)
        )

      assert output_text(result) =~ "你来晚了，我手头的玉蜂针已经发完了。"
      refute output_text(result) =~ "壮士"
    end

    test "发放：原文成功 + ANSI message_vision + 库存扣减回执", %{longnv: config} do
      result = GiveItem.run(player_conn(npc: :longnv), config, data(npc: :longnv))

      assert output_text(result) =~ "好吧，这根玉蜂针你先拿去用吧。"
      assert channel_texts(result) =~ "小龙女拿出一根玉蜂针递给测试玩家。"
      assert channel_texts(result) =~ ~r/\e\[1;33m/
      assert channel_texts(result) =~ ~r/\e\[0m/

      assert_receive %Event{topic: "npc/inquiry_consume", data: %{count_key: "yfzhen_count"}}, 100
    end
  end

  describe "LPC reset() 每次重掷 4 + random(2)" do
    test "李莫愁补货落在 4..5，并保留其它 state 键" do
      meta = %NonPlayerMeta{
        inquiry_state: %{"bingpo_zhen" => 0, "other" => "keep"},
        reset_interval: 900,
        reset_inquiry_state: %{"bingpo_zhen" => 5},
        reset_inquiry_rolls: %{"bingpo_zhen" => {4, 2}}
      }

      npc = %Kalevala.Character{id: "npc:gumu_li", name: "李莫愁", meta: meta}
      conn = NpcShopEvent.reset(build_conn(npc), %Event{topic: "npc/reset", data: %{}})

      state = conn.private.update_character.meta.inquiry_state
      assert state["bingpo_zhen"] in [4, 5]
      assert state["other"] == "keep"
    end

    test "小龙女补货落在 4..5，多次 reset 均重掷" do
      meta = %NonPlayerMeta{
        inquiry_state: %{"yfzhen_count" => 0},
        reset_interval: 900,
        reset_inquiry_state: %{"yfzhen_count" => 4},
        reset_inquiry_rolls: %{"yfzhen_count" => {4, 2}}
      }

      npc = %Kalevala.Character{id: "npc:gumu_longnv", name: "小龙女", meta: meta}

      values =
        for _ <- 1..20 do
          conn = NpcShopEvent.reset(build_conn(npc), %Event{topic: "npc/reset", data: %{}})
          conn.private.update_character.meta.inquiry_state["yfzhen_count"]
        end

      assert Enum.all?(values, &(&1 in [4, 5]))
      assert Enum.uniq(values) != [4]
      assert Enum.uniq(values) != [5]
    end
  end
end
