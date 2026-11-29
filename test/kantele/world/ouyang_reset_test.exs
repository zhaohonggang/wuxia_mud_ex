defmodule Kantele.World.OuyangResetTest do
  @moduledoc """
  GAP #967：LPC reset() 定时恢复 `inquiry_state` 库存。
  """

  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kalevala.Event
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.NpcShopEvent

  defp npc(meta) do
    %Kalevala.Character{
      id: "npc:ouyangfeng",
      name: "欧阳锋",
      room_id: "baituo:dating",
      meta: meta
    }
  end

  test "reset 把配置库存合并回 inquiry_state，并续排下一次" do
    meta = %NonPlayerMeta{
      inquiry_state: %{"music_book" => 0, "rent_helpers" => ["a"]},
      reset_interval: 1,
      reset_inquiry_state: %{"music_book" => 1}
    }

    conn = NpcShopEvent.reset(build_conn(npc(meta)), %Event{})
    updated = conn.private.update_character

    assert updated.meta.inquiry_state == %{"music_book" => 1, "rent_helpers" => ["a"]}
    assert_receive %Event{topic: "npc/reset"}, 1_500
  end

  test "未配置 reset_interval 的 NPC 不恢复、不排期" do
    meta = %NonPlayerMeta{
      inquiry_state: %{"music_book" => 0},
      reset_inquiry_state: %{"music_book" => 1}
    }

    conn = NpcShopEvent.reset(build_conn(npc(meta)), %Event{})

    assert conn.private.update_character == nil
    refute_receive %Event{topic: "npc/reset"}, 50
  end
end
