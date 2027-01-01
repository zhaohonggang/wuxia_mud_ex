defmodule Kantele.World.NpcActions.TiandihuiJoinTest do
  @moduledoc """
  `d/kungfu/class/yunlong/tiandihui.h::do_join`（天地会入会，8 房间）:

  - LPC 第 1 行即 `return notify_fail("天地会正在清理叛徒，不对外招人。\n");`
  - 入会被禁用，玩家输入 join 得到该文案，不广播
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.NpcActionHandlers
  alias Kantele.World.NpcActions.TiandihuiJoin

  @rooms [
    "beijing:qingmu_dating",
    "beijing:qingmu_dayuan",
    "beijing:qingmu_fang1",
    "beijing:qingmu_fang2",
    "beijing:qingmu_fang3",
    "city:beimen",
    "city:duchang",
    "wuguan:guofu_gate"
  ]

  # ---- 注册表 --------------------------------------------------------------

  describe "注册表" do
    test "8 个天地会房间的 join 都指向 TiandihuiJoin" do
      for room <- @rooms do
        assert NpcActionHandlers.lookup(room, "join") ==
                 {:ok, {TiandihuiJoin, :run}}
      end
    end

    test "非天地会房间 → :unimplemented" do
      assert NpcActionHandlers.lookup("city:guangchang", "join") ==
               {:unimplemented, "join"}
    end
  end

  # ---- do_join -------------------------------------------------------------

  describe "do_join" do
    test "join → 天地会正在清理叛徒，不对外招人（每个房间）" do
      for room <- @rooms do
        result = run("join", "tiandihui", conn(room: room))

        assert output(result) == "天地会正在清理叛徒，不对外招人。\n"
        assert published(result) == []
      end
    end

    test "join 无参 → 同样得到不招募文案（LPC 提前返回，不校验 arg）" do
      result = run("join", nil, conn(room: "beijing:qingmu_dating"))

      assert output(result) == "天地会正在清理叛徒，不对外招人。\n"
    end
  end

  # ---- helpers -------------------------------------------------------------

  defp run(verb, trailing, conn \\ nil) do
    conn = conn || conn()

    conn = %{conn | output: [], private: %{conn.private | channel_changes: []}}

    case TiandihuiJoin.run(conn, %{
           verb: verb,
           trailing: trailing,
           room_id: conn.character.room_id
         }) do
      {:handled, conn2} -> conn2
      other -> other
    end
  end

  defp conn(opts \\ []) do
    room = Keyword.get(opts, :room, "beijing:qingmu_dating")

    %Conn{
      character: %Kalevala.Character{
        id: "player:tiandihui_join_test",
        name: "测试者",
        room_id: room,
        meta: %PlayerMeta{
          stats: %Stats{},
          vitals: %Vitals{qi: 100, max_qi: 100},
          combat: %Kantele.Character.Combat{}
        },
        inventory: []
      },
      private: %Private{channel_changes: []},
      output: []
    }
  end

  defp output(conn), do: Enum.map_join(conn.output, & &1.data)

  defp published(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end
end
