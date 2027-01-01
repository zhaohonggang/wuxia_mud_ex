defmodule Kantele.World.Wudu.Huxue2.TrainTest do
  @moduledoc """
  R15 `wudu:huxue2` verb `rain` (do_train) 定向测试。

  LPC 依据：`d/wudu/huxue2.c` init() 中 `add_action("do_train", "rain")`。
  LPC 原版中 `do_train` 函数未定义，ex 侧按动词注册落地 handler。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Wudu.Huxue2.Train

  @room_id "wudu:huxue2"

  defp conn(opts \\ []) do
    %Conn{
      character: %Kalevala.Character{
        id: Keyword.get(opts, :id, "player:huxue2_tester"),
        name: Keyword.get(opts, :name, "张三"),
        pid: self(),
        room_id: @room_id
      },
      private: %Conn.Private{
        room: %{characters: Keyword.get(opts, :characters, [])},
        channel_changes: []
      },
      output: [],
      events: []
    }
  end

  defp params(opts \\ []) do
    %{
      verb: Keyword.get(opts, :verb, "rain"),
      trailing: Keyword.get(opts, :trailing, ""),
      room_id: Keyword.get(opts, :room_id, @room_id)
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn %Conn.Text{data: data} -> data; _ -> "" end)
    |> Enum.join("")
  end

  # ---- 注册 ----

  describe "注册" do
    test "wudu:huxue2 的 rain 动词已注册到 Train" do
      assert {:ok, {Train, :run}} = RoomActionHandlers.lookup(@room_id, "do_train")
    end

    test "其它房间未注册 rain，不抢全局命令" do
      assert {:unimplemented, "do_train"} = RoomActionHandlers.lookup("city:kedian", "do_train")
    end
  end

  # ---- 执行 ----

  describe "run/2" do
    test "rain 动词 → 私发练功文案" do
      c = conn()
      result = Train.run(c, params())

      assert output_text(result) =~ "练功"
    end

    test "rain 动词 → 返回 conn（非 :not_handled）" do
      c = conn()
      result = Train.run(c, params())

      assert is_map(result)
      refute result === :not_handled
    end
  end

  # ---- 安全降级 ----

  describe "安全降级" do
    test "别的房间 → :not_handled" do
      assert :not_handled =
               Train.run(conn(), params(room_id: "city:kedian"))
    end

    test "别的动词 → :not_handled" do
      assert :not_handled = Train.run(conn(), params(verb: "search"))
    end
  end
end
