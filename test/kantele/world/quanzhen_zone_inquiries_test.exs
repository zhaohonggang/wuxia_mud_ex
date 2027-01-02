defmodule Kantele.World.QuanzhenZoneInquiriesTest do
  @moduledoc """
  GAP #975：全真场景 NPC 占位问询（小贩药材 / 掌经掌理道德经）。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.HerbSeller
  alias Kantele.World.Loader

  @tag :quanzhen
  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  defp npc(world, name) do
    Enum.find(world.characters, &(&1.name == name)) || raise("missing #{name}")
  end

  defp player do
    %Kalevala.Character{
      id: "player:test",
      name: "测试玩家",
      pid: self(),
      room_id: "quanzhen:datang",
      meta: %PlayerMeta{vitals: Vitals.new(), stats: Stats.new(), marks: %{}}
    }
  end

  defp output(conn) do
    conn.output
    |> Enum.map(fn
      %Kalevala.Character.Conn.Text{data: data} -> IO.iodata_to_binary(data)
      _ -> ""
    end)
    |> Enum.join()
  end

  test "刘处玄只保留 clone_lib 一份完整定义（GAP #976）", %{world: world} do
    lius = Enum.filter(world.characters, &(&1.name == "刘处玄"))
    assert length(lius) == 1

    [liu] = lius
    assert liu.meta.teach
    assert liu.meta.apprentice
    assert Map.has_key?(liu.meta.inquiries, "连环掌")
    assert is_list(liu.meta.carry) and liu.meta.carry != []
  end

  test "小贩三个药材问询均为 herb_seller，掌经/掌理发对应道德经", %{world: world} do
    seller =
      Enum.find(world.characters, fn c ->
        c.name == "小贩" and is_map(c.meta.inquiries) and Map.has_key?(c.meta.inquiries, "何首乌")
      end) || raise("missing quanzhen seller")

    for key <- ["何首乌", "药材", "首乌"] do
      assert seller.meta.inquiries[key]["kind"] == "herb_seller"
    end

    zhangjing = npc(world, "掌经道长")
    zhangli = npc(world, "掌理道长")

    assert zhangjing.meta.inquiries["道德经"]["kind"] == "give_item"
    assert zhangjing.meta.inquiries["道德经"]["item"] == "quanzhen:daodejing_i"
    assert zhangjing.meta.inquiry_state["book_count"] == 1

    assert zhangli.meta.inquiries["道德经"]["kind"] == "give_item"
    assert zhangli.meta.inquiries["道德经"]["item"] == "quanzhen:daodejing_ii"
    assert zhangli.meta.inquiry_state["book_count"] == 1
  end

  test "HerbSeller 三分支：首次提问 → 标记 → 重复提问；库存耗尽" do
    config = %{
      "kind" => "herb_seller",
      "initial_count" => 3,
      "ask" => "我到极北森林中采药，还真遇到了一些好药材，要买得先交钱。",
      "repeat" => "我走南闯北，没见过你这么罗嗦的人。",
      "exhausted" => "实在对不住，现在我手里也没货了。"
    }

    conn = HerbSeller.run(build_conn(player()), config, %{asker_id: "player:test"})
    updated = conn.private.update_character

    assert output(conn) =~ "极北森林中采药"
    assert updated.meta.marks["tmark/药"] == 1

    conn2 = HerbSeller.run(build_conn(updated), config, %{asker_id: "player:test"})
    assert output(conn2) =~ "没见过你这么罗嗦"

    conn3 = HerbSeller.run(build_conn(player()), config, %{asker_id: "player:test", remaining: 0})

    assert output(conn3) =~ "手里也没货了"
  end
end
