defmodule Kantele.World.Story.PlayerEffectTest do
  @moduledoc """
  剧情副作用投递通道（S-02）。

  剧情驱动器是独立 GenServer，玩家在各自进程；`meta` 只能由所属进程改。
  本模块只做「找在线玩家 + 投递 `character/effects`」，落地由
  `Kantele.Character.EffectEvent`（委托 `TrapEvent`）执行。

  这组测试盯两件事：
  1. 投递语义（在线 → `:sent` 且事件内容原样；离线 → `:offline` 且不投递）；
  2. 空效果不投递（避免无意义事件唤醒玩家进程）。
  """
  use ExUnit.Case, async: false

  alias Kalevala.Event
  alias Kantele.World.Story.PlayerEffect

  defp finder(players) when is_list(players) do
    fn id -> Enum.find(players, fn p -> p.id == id end) end
  end

  test "在线玩家：投递 character/effects 且效果原样保留" do
    player = %{id: "player:1", name: "张三", pid: self(), room_id: "hangzhou:huifang"}

    effects = [
      {:set_mark, "story/sanfenjian", 1},
      {:set_skill, "sanfen-jianshu", 50},
      {:text, "你从霍青桐那里学习到了三分剑术。\n"}
    ]

    assert :sent = PlayerEffect.dispatch("player:1", effects, finder([player]))

    assert_received %Event{topic: "character/effects", data: %{effects: ^effects}}
  end

  test "离线玩家：返回 :offline 且不投递（LPC `if (!ob) return 1;`）" do
    assert :offline = PlayerEffect.dispatch("player:404", [{:set_mark, "x", 1}], finder([]))
    refute_received %Event{topic: "character/effects"}
  end

  test "空效果列表：不投递" do
    player = %{id: "player:1", name: "张三", pid: self(), room_id: "hangzhou:huifang"}

    assert :offline = PlayerEffect.dispatch("player:1", [], finder([player]))
    refute_received %Event{topic: "character/effects"}
  end

  test "非法入参安全降级为 :offline" do
    assert :offline = PlayerEffect.dispatch(nil, [{:faint}], finder([]))
    assert :offline = PlayerEffect.dispatch("player:1", :not_a_list, finder([]))
  end

  test "默认查找器在 Presence 未启动时不崩（纯测试进程）" do
    # 不注入 finder，走 Presence.characters() 的降级路径
    assert :offline = PlayerEffect.dispatch("player:nobody", [{:faint}])
  end
end
