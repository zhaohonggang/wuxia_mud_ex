defmodule Kantele.World.SingletonBookInquiryTest do
  @moduledoc """
  #1415 LPC `/clone/lonely/book/*` 的问询发放：
  - `kungfu/class/wudang/song.c::ask_book1` → 「武当药理」
  - `kungfu/class/hu/hufei.c::ask_quanjing` → 「胡家拳经」
  
  两者都是「门派/师父/侠义/经验/技能门 → 持有者遍历 → 单件发放」。
  ex 侧用 give_item + singleton owner 登记表达 LPC 的 `environment(ob)`。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.World.Item
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.GiveItem
  alias Kantele.World.Items
  alias Kantele.World.Loader
  alias Kantele.World.SingletonItems

  setup_all do
    case Items.start_link(id: Items, name: Items) do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> :ok
    end

    Items.put("clone_lib:wudang", %Item{
      id: "clone_lib:wudang",
      name: "「武当药理」",
      description: "一本陈旧的书册。"
    })

    Items.put("clone_lib:hujia1", %Item{
      id: "clone_lib:hujia1",
      name: "「胡家拳经」",
      description: "一本薄薄的书册。"
    })

    %{world: Kantele.World.TestWorld.load()}
  end

  setup do
    SingletonItems.init()
    on_exit(fn -> :ets.delete_all_objects(:kantele_singleton_items) end)
    :ok
  end

  defp inquiry(world, npc_name, key) do
    character =
      Enum.find(world.characters, &(&1.name == npc_name)) || raise("#{npc_name} not found")

    Map.fetch!(character.meta.inquiries, key)
  end

  defp conn(opts) do
    skills = Keyword.get(opts, :skills, %{})

    meta = %PlayerMeta{
      vitals: %Vitals{qi: 100, max_qi: 100},
      stats: %Stats{
        combat_exp: Keyword.get(opts, :combat_exp, 1_000_000),
        shen: Keyword.get(opts, :shen, 10_000),
        skills: skills
      },
      family: Keyword.get(opts, :family, %{name: "武当派", master_id: "wudang_song"})
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "wudang:sanqingdian",
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp data(opts) do
    base = %{
      asker_id: "player:test",
      asker_name: "测试玩家",
      npc_id: Keyword.get(opts, :npc_id, "wudang_song"),
      npc_name: Keyword.get(opts, :npc_name, "宋远桥"),
      npc_room_id: "wudang:sanqingdian",
      remaining: 1
    }

    case Keyword.fetch(opts, :owner) do
      {:ok, owner} -> Map.put(base, :owner, owner)
      :error -> base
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

  defp inventory_item_ids(conn) do
    character = conn.private.update_character || conn.character
    Enum.map(character.inventory, & &1.item_id)
  end

  test "UCL 中两条问询配置完整落地", %{world: world} do
    wudang = inquiry(world, "宋远桥", "武当药理")

    assert wudang["kind"] == "give_item"
    assert wudang["item"] == "clone_lib:wudang"
    assert wudang["singleton"] in [true, "true"]
    assert wudang["owner_check"] in [true, "true"]
    assert wudang["min_shen"] == 10_000
    assert wudang["min_skill_levels"] == %{"wudang_yaoli" => 50}

    hufei = inquiry(world, "胡斐", "胡家拳经")

    assert hufei["kind"] == "give_item"
    assert hufei["item"] == "clone_lib:hujia1"
    assert hufei["singleton"] in [true, "true"]
    assert hufei["master_id"] in [true, "true"]
    assert hufei["master_before_gates"] in [true, "true"]
    assert hufei["min_combat_exp"] == 10_000
    assert hufei["max_skill_levels"] == %{"hujia-quan" => 119}
  end

  test "武当药理：发书并登记 owner 快照", %{world: world} do
    config = inquiry(world, "宋远桥", "武当药理")

    result =
      GiveItem.run(
        conn(skills: %{"wudang-yaoli" => 50}),
        config,
        data(owner: %{kind: :npc, name: "宋远桥"})
      )

    assert "clone_lib:wudang" in inventory_item_ids(result)

    assert %{kind: :character, name: "测试玩家"} = SingletonItems.owner("clone_lib:wudang")
  end

  test "武当药理：单件被同门拿走后拒绝", %{world: world} do
    config = inquiry(world, "宋远桥", "武当药理")

    result =
      GiveItem.run(
        conn(skills: %{"wudang-yaoli" => 50}),
        config,
        data(owner: %{kind: :character, name: "张三", family: "武当派"})
      )

    assert output_text(result) =~ "那书现在暂时是你同门张三在看"
    refute SingletonItems.taken?("clone_lib:wudang")
  end

  test "胡家拳经：师父门先于侠义门", %{world: world} do
    config = inquiry(world, "胡斐", "胡家拳经")

    result =
      GiveItem.run(
        conn(
          combat_exp: 10_000,
          shen: 0,
          family: %{name: "关外胡家", master_id: "someone_else"},
          skills: %{"hujia-quan" => 0}
        ),
        config,
        data(npc_id: "hu_fei", npc_name: "胡斐")
      )

    assert output_text(result) =~ "你又不是我的弟子"
    refute output_text(result) =~ "你不是我侠义中人"
  end

  test "胡家拳经：本师弟子满足条件后发书并登记 owner", %{world: world} do
    config = inquiry(world, "胡斐", "胡家拳经")

    result =
      GiveItem.run(
        conn(
          combat_exp: 10_000,
          family: %{name: "关外胡家", master_id: "hu_fei"},
          skills: %{"hujia-quan" => 50}
        ),
        config,
        data(npc_id: "hu_fei", npc_name: "胡斐")
      )

    assert "clone_lib:hujia1" in inventory_item_ids(result)
    assert %{kind: :character, name: "测试玩家"} = SingletonItems.owner("clone_lib:hujia1")
  end
end
