defmodule Kantele.World.InquiryHandlers.GiveItemTaohuaCanLearnTest do
  @moduledoc """
  GAP #908 LPC huang.c ask_book1/ask_book2：family == "桃花岛" OR can_learn/huang/count。

  验证 `give_item.ex` 的 `can_learn_mark` 配置键：已持有该 mark 的玩家
  不受 `family = "桃花岛"` 门限制，等价于 LPC 的 `||` 关系。

  测试 `run/3` 通过 `gate_denial/3` → `family_denial/2` → `family_denied?/2`。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.GiveItem

  defp conn(opts \\ []) do
    family = Keyword.get(opts, :family, %{name: "丐帮", master_id: "gaibang:hong"})
    marks = Keyword.get(opts, :marks, %{})


    meta = %PlayerMeta{
      vitals: %Vitals{qi: 100},
      stats: %Stats{combat_exp: 2000000, shen: 0, skills: %{}},
      family: family,
      marks: marks
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "taohua:huang",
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
      %Kalevala.Character.Conn.Text{data: data} -> data
      %Kalevala.Character.Conn.EventText{text: %Kalevala.Character.Conn.Text{data: data}} -> data
      _ -> ""
    end)
    |> Enum.join()
  end

  defp base_config do
    %{
      "kind" => "give_item",
      "item" => "clone_lib:hetu",
      "match" => "hetu",
      "family" => "桃花岛",
      "family_deny" => "给我滚开！",
      "can_learn_mark" => "can_learn/huang/count",
      "vision_name" => "黄药师"
    }
  end

  defp base_data do
    %{
      asker_id: "player:test",
      npc_id: "taohua:huang",
      npc_name: "黄药师"
    }
  end

  describe "can_learn_mark OR 门控（huang 河图/洛书）" do
    test "非桃花岛门派 + 持有 can_learn/huang/count mark：family 门放行，不返回 family_deny" do
      conn0 = conn(marks: %{"can_learn/huang/count" => 1})
      config = base_config()
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      refute output_text(result) =~ "给我滚开！"
    end

    test "非桃花岛门派 + 未持有 can_learn/huang/count mark：family 门拒绝，返回 family_deny" do
      conn0 = conn(marks: %{})
      config = base_config()
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      assert output_text(result) =~ "给我滚开！"
    end

    test "桃花岛门派 + 未持有 mark：family 门放行，不返回 family_deny" do
      conn0 = conn(family: %{name: "桃花岛", master_id: "taohua:huang"}, marks: %{})
      config = base_config()
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      refute output_text(result) =~ "给我滚开！"
    end

    test "未配置 can_learn_mark 时：非桃花岛门派仍按原逻辑拒绝" do
      conn0 = conn(marks: %{})
      config = Map.delete(base_config(), "can_learn_mark")
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      assert output_text(result) =~ "给我滚开！"
    end
  end
end
