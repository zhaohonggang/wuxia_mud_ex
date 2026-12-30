defmodule Kantele.Protocol.GMCPTest do
  @moduledoc """
  `Kantele.Protocol.GMCP` 纯逻辑测试（GMCP 协议消息组装）。

  迁入自 test/kantele/batch8_test.exs。
  """

  use ExUnit.Case, async: true

  alias Kantele.Protocol.GMCP

  describe "send_message (sendGMCP)" do
    test "模块点分 + json" do
      assert GMCP.send_message(%{"mud_name" => "Kantele"}, ["Core", "Hello"]) ==
               ~s(Core.Hello {"mud_name":"Kantele"})
    end

    test "无 data / 无模块返回 nil" do
      assert GMCP.send_message(%{}, []) == nil
      assert GMCP.send_message(:not_a_map, ["Core"]) == nil
    end
  end

  describe "char_vitals (Char.Vitals.Get)" do
    test "正常组装并 0 兜底" do
      v = %{qi: 100, max_qi: 200, jing: 30, max_jing: 50, potential: 200, learned_points: 50}
      d = GMCP.char_vitals(v)
      assert d["hp"] == 100
      assert d["max_hp"] == 200
      assert d["jing"] == 30
      assert d["pot"] == 150
      assert d["exp"] == 0
    end
  end

  describe "room_info (Room.Info.Get)" do
    test "name/exits/area/hash" do
      r = %{name: "\e[31m树林\e[0m", exits: ["east", "west"], file: "data/shanlin.c"}
      d = GMCP.room_info(r)
      assert d["name"] == "树林"
      assert d["exits"] == ["east", "west"]
      assert d["area"] == "shanlin.c"
      hash = :crypto.hash(:sha, r[:file] || "") |> Base.encode16(case: :lower)
      assert d["hash"] == hash
    end
  end

  describe "log (滚动日志)" do
    test "保留最近 50 条" do
      log = Enum.to_list(1..50)
      assert GMCP.log(log, "new") |> length() == 50
      assert List.last(GMCP.log(log, "new")) == "new"
    end
  end
end
