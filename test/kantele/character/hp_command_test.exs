defmodule Kantele.Character.HpCommandTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.HpCommand

  defp player() do
    %Kalevala.Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: "test:room",
      meta: %Kantele.Character.PlayerMeta{
        vitals: Kantele.Character.Vitals.new(),
        stats: Kantele.Character.Stats.new(),
        combat: Kantele.Character.Combat.new()
      }
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} ->
        [IO.iodata_to_binary(data)]

      %Kalevala.Character.Conn.EventText{text: %Kalevala.Character.Conn.Text{data: data}} ->
        [IO.iodata_to_binary(data)]

      _ ->
        []
    end)
    |> Enum.join("")
  end

  describe "路由解析" do
    test "hp 解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("hp")
      assert parsed.function == :run
    end

    test "中文别名 气" do
      {:ok, parsed} = Kantele.Character.Commands.parse("气")
      assert parsed.function == :run
    end
  end

  describe "显示状态" do
    test "展示精气气血内力" do
      conn = HpCommand.run(build_conn(player()), %{})
      text = output_text(conn)

      assert text =~ "精气"
      assert text =~ "气血"
      assert text =~ "内力"
      assert text =~ "150/150"
    end

    test "无死亡/杀戮保护 → 两行均「無保護」" do
      text = output_text(HpCommand.run(build_conn(player()), %{}))

      assert text =~ "【死亡保护】 無保護"
      assert text =~ "【杀戮保护】 無保護"
    end

    test "有死亡保护丹（skybook/guard/death >= 1）→ 死亡保护「保護中」" do
      p = put_in(player().meta.env, %{"skybook/guard/death" => 2})
      text = output_text(HpCommand.run(build_conn(p), %{}))

      assert text =~ "【死亡保护】 保護中"
      assert text =~ "【杀戮保护】 無保護"
    end

    test "有 die_guard 条件 → 杀戮保护「保護中」" do
      session = %{"conditions" => %{"die_guard" => %{"duration" => 6000}}}
      text = output_text(HpCommand.run(build_conn(player(), session), %{}))

      assert text =~ "【死亡保护】 無保護"
      assert text =~ "【杀戮保护】 保護中"
    end
  end
end
