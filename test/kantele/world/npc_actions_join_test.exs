defmodule Kantele.World.NpcActions.JoinTest do
  @moduledoc """
  乌老大 `join` 动作定向测试（LPC `d/pk/npc/wu.c:330-353`）。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.Pkd
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.NpcActions.Join

  @room_id "pk:entry"

  defp conn(exp) do
    %Conn{
      character: %Kalevala.Character{
        id: "player-1",
        name: "玩家",
        pid: self(),
        room_id: @room_id,
        meta: %PlayerMeta{stats: %Stats{combat_exp: exp}}
      },
      private: %Conn.Private{
        room: %Kantele.World.Room{id: @room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp params,
    do: %{verb: "join", trailing: "", room_id: @room_id, npc: %Kalevala.Character{name: "乌老大"}}

  setup do
    Pkd.ensure!()

    :ets.insert(
      :kantele_pkd,
      {:kantele_pkd, Pkd.read_state() |> Map.put(:state, :none) |> Map.put(:competitors, %{})}
    )

    :ok
  end

  defp out_text(conn), do: conn.output |> Enum.map(& &1.data) |> Enum.join()

  defp vision_texts(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, _, event, _, _} when is_map(event) -> event.data.type == "vision"
      _ -> false
    end)
    |> Enum.map(fn {:publish, _, event, _, _} -> event.data.text end)
  end

  defp set_state(state) do
    :ets.insert(:kantele_pkd, {:kantele_pkd, Pkd.read_state() |> Map.put(:state, state)})
  end

  test "room_id 非 pk:entry → :not_handled" do
    assert :not_handled = Join.run(conn(800_000), params() |> Map.put(:room_id, "city:kedian"))
  end

  test "比赛进行中 / 报名期分别拒绝" do
    set_state(:starting)
    assert out_text(Join.run(conn(800_000), params())) =~ "现在里面正比赛呢"

    set_state(:ready)
    assert out_text(Join.run(conn(800_000), params())) =~ "要想正式比赛就进去"
  end

  test "经验不足：join_competition 拒绝文案私发" do
    conn2 = Join.run(conn(799_999), params())
    assert out_text(conn2) =~ "你这点本事就别进去啦。"
    assert Pkd.query_all_competitor() == []
  end

  test "自由进入：广播入场并向角色进程发 pkd/enter" do
    conn2 = Join.run(conn(800_000), params())

    assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "我进去溜达溜达"))
    assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "一溜小跑进了屠人场"))
    assert Map.has_key?(Pkd.read_state().competitors, "player-1")
    assert_receive %Kalevala.Event{topic: "pkd/enter"}
  end
end
