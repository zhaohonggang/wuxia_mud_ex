defmodule Kantele.World.LoaderRoomQuarrysTest do
  @moduledoc """
  房间 `state.quarrys` 的装载期归一（LPC `set("quarrys", ([键 : 权重]))`）。

  UCL 里键含数字（`lang2`）时 elias 解析不了裸键，故数据写成对象数组
  `[ { key = "lang2" weight = 50000 } ]`；`parse_state_value/1` 把它还原成
  LPC `mapp()` 形态的 `%{"lang2" => 50000}`，供 wushe-qu 消费。
  """

  use ExUnit.Case, async: true

  alias Kantele.World.Loader
  alias Kantele.World.Zone

  defp room(state) do
    data = %{name: "草丛", description: "乱草丛", x: 0, y: 0, z: 0, state: state}
    {_key, room} = Loader.parse_room(%Zone{id: "baituo", name: "白驼山"}, "cao1", data, %{})
    room
  end

  test "对象数组 → %{键 => 权重}（LPC mapp 形态）" do
    room =
      room(%{
        quarrys: [
          %{key: "caihuashe", weight: 100_000},
          %{key: "dushe", weight: 50_000}
        ]
      })

    assert room.state["quarrys"] == %{"caihuashe" => 100_000, "dushe" => 50_000}
  end

  test "含数字的键（lang2）也能还原" do
    room = room(%{quarrys: [%{key: "lang2", weight: 200_000}, %{key: "lang", weight: 100_000}]})

    assert room.state["quarrys"] == %{"lang2" => 200_000, "lang" => 100_000}
  end

  test "普通 map 形态的 state 值原样保留" do
    room = room(%{visitor: 365})

    assert room.state == %{"visitor" => 365}
  end

  test "非 {key, weight} 形状的 list 不误转" do
    room = room(%{some_list: [%{foo: 1}, %{bar: 2}]})

    assert room.state["some_list"] == [%{foo: 1}, %{bar: 2}]
  end

  test "无 state → %{}" do
    assert room(nil).state == %{}
  end
end
