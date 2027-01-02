defmodule Kantele.World.WuduResetTest do
  @moduledoc """
  GAP #985：齐云敖 `jinshe_count` 的 reset() 恢复。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Event
  alias Kantele.Character.NpcShopEvent
  alias Kantele.World.Loader

  test "齐云敖 reset 配置存在，reset 后 jinshe_count 恢复为 1" do
    world = Kantele.World.TestWorld.load()
    qiyunao = Enum.find(world.characters, &(&1.name == "齐云敖")) || raise("missing 齐云敖")

    assert qiyunao.meta.reset_interval == 900
    assert qiyunao.meta.reset_inquiry_state["jinshe_count"] == 1

    depleted = %{
      qiyunao
      | meta: %{qiyunao.meta | inquiry_state: %{"jinshe_count" => 0}}
    }

    conn = NpcShopEvent.reset(build_conn(depleted), %Event{topic: "npc/reset", data: %{}})
    assert conn.private.update_character.meta.inquiry_state["jinshe_count"] == 1
  end
end
