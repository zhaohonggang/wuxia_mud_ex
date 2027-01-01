defmodule Kantele.World.RoomActions.Beijing.AofuShufang.TurnTest do
  @moduledoc """
  R6 `d/beijing/aofu_shufang.c::do_xian`（verb `xian`）+ `do_turn`（verb `turn`）。

  - `xian hua`：置 `marks/画1` 前提下置 `marks/画2`，输出掀画卷文案；否则 `:not_handled`。
  - `turn bashou`：置 `marks/画2` 前提下开 down 出口；否则 `:not_handled`。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Beijing.AofuShufang.Turn

  @self_room "beijing:aofu_shufang"
  @mark1 "marks/画1"
  @mark2 "marks/画2"

  # ---- 注册表 ----

  describe "注册表" do
    test "do_turn 指向 Turn" do
      assert RoomActionHandlers.lookup(@self_room, "do_turn") ==
               {:ok, {Turn, :run}}
    end

    test "do_xian 指向 Turn（R6 新增）" do
      assert RoomActionHandlers.lookup(@self_room, "do_xian") ==
               {:ok, {Turn, :run}}
    end
  end

  # ---- do_xian：xian hua ----

  describe "do_xian" do
    test "错词（非 hua）→ :not_handled，不动作" do
      assert :not_handled =
               Turn.run(conn(temp: %{} |> Map.put(@mark1, 1)), params("xian", "men"))
    end

    test "无 marks/画1 → :not_handled，不动作" do
      assert :not_handled = Turn.run(conn(temp: %{}), params("xian", "hua"))
    end

    test "xian hua → 置 marks/画2 + 输出文案" do
      c = conn(temp: %{} |> Map.put(@mark1, 1))
      result = Turn.run(c, params("xian", "hua"))

      assert applied(result).meta.temp[@mark2] == 1
      assert output_text(result) == "你掀开画卷，发现后面竟隐藏着一个把手，似乎可以转动。\n"
    end
  end

  # ---- do_turn：turn bashou ----

  describe "do_turn" do
    test "错词（非 bashou）→ :not_handled" do
      assert :not_handled =
               Turn.run(conn(temp: %{} |> Map.put(@mark2, 1)), params("turn", "men"))
    end

    test "无 marks/画2 → :not_handled，不动作" do
      assert :not_handled = Turn.run(conn(temp: %{}), params("turn", "bashou"))
    end

    test "marks/画2 且 door 非 bashou → :not_handled（不抢全局 turn）" do
      assert :not_handled =
               Turn.run(conn(temp: %{} |> Map.put(@mark2, 1)), params("turn", "door"))
    end
  end

  # ---- helpers ----

  defp conn(opts \\ []) do
    character = %Kalevala.Character{
      id: "test-player:aofu_shufang",
      name: "测试者",
      pid: nil,
      room_id: @self_room,
      attributes: %{},
      meta: %PlayerMeta{temp: Keyword.get(opts, :temp, %{})},
      inventory: []
    }

    %Conn{
      character: character,
      private: %Private{channel_changes: []},
      output: []
    }
  end

  defp params(verb, arg), do: %{trailing: arg, room_id: @self_room, verb: verb}

  defp applied(conn), do: conn.private.update_character || conn.character

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %{data: data} when is_binary(data) -> data
      %Conn.Text{data: data} -> data
      other -> inspect(other)
    end)
    |> Enum.join()
  end
end
