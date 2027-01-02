defmodule Kantele.World.RoomActionsBackPassageTest do
  @moduledoc """
  房间密道捷径 `back`（ma_chufang / qingyanggong）：
  进房触发（`RoomItemInit.on_enter/3`）+ `back` 动词（`RoomActions.BackPassage`）。
  """

  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.{Combat, PlayerMeta, Stats, Vitals}
  alias Kantele.World.RoomActions.BackPassage
  alias Kantele.World.RoomItemInit

  defp player(room_id, family_name, temp \\ %{}) do
    family = if family_name, do: %{name: family_name}, else: nil

    %Kalevala.Character{
      id: "player:1",
      name: "张三",
      pid: self(),
      room_id: room_id,
      inventory: [],
      meta: %PlayerMeta{
        vitals: %Vitals{jing: 300, qi: 500, max_jing: 300, max_qi: 500},
        stats: %Stats{str: 20, dex: 20, con: 20, int: 20, skills: %{}, mapped: %{}},
        combat: Combat.new(),
        family: family,
        temp: temp
      }
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn %Kalevala.Character.Conn.Text{data: data} -> data end)
    |> Enum.join()
  end

  defp temp_of(conn) do
    c = conn.private.update_character || conn.character
    c.meta.temp || %{}
  end

  describe "on_enter（进房触发密信）" do
    test "五毒教弟子进柴房：得密信 + 置 want_back_wudu" do
      conn =
        RoomItemInit.on_enter(build_conn(player("city:ma_chufang", "五毒教")), "city:ma_chufang")

      assert output_text(conn) =~ "五毒教的独门密信"
      assert output_text(conn) =~ "直通(back)"
      assert temp_of(conn)["want_back_wudu"] == 1
    end

    test "非五毒教弟子进柴房：无密信、无 temp" do
      conn =
        RoomItemInit.on_enter(build_conn(player("city:ma_chufang", "武当派")), "city:ma_chufang")

      assert output_text(conn) == ""
      refute Map.has_key?(temp_of(conn), "want_back_wudu")
    end

    test "峨嵋派弟子进青羊宫：得密信 + 置 want_leave" do
      conn =
        RoomItemInit.on_enter(
          build_conn(player("chengdu:qingyanggong", "峨嵋派")),
          "chengdu:qingyanggong"
        )

      assert output_text(conn) =~ "峨嵋派弟子留在此处的密信"
      assert temp_of(conn)["want_leave"] == 1
    end

    test "非峨嵋派弟子进青羊宫：无密信" do
      conn =
        RoomItemInit.on_enter(
          build_conn(player("chengdu:qingyanggong", "少林派")),
          "chengdu:qingyanggong"
        )

      assert output_text(conn) == ""
      refute Map.has_key?(temp_of(conn), "want_leave")
    end
  end

  describe "back 动词（BackPassage.run）" do
    test "柴房：want_back_wudu 置位则传送 wudu:midao5" do
      conn =
        build_conn(player("city:ma_chufang", "五毒教", %{"want_back_wudu" => 1}))
        |> BackPassage.run(%{room_id: "city:ma_chufang", verb: "do_back", trailing: ""})

      assert conn.private.update_character.room_id == "wudu:midao5"
      assert output_text(conn) =~ "钻进了柴房水缸下的密道"
    end

    test "柴房：want_back_wudu 未置则原地不动" do
      conn =
        build_conn(player("city:ma_chufang", "五毒教"))
        |> BackPassage.run(%{room_id: "city:ma_chufang", verb: "do_back", trailing: ""})

      assert conn.private.update_character == nil
      assert conn.character.room_id == "city:ma_chufang"
    end

    test "青羊宫：want_leave 置位则传送 emei:midao5" do
      conn =
        build_conn(player("chengdu:qingyanggong", "峨嵋派", %{"want_leave" => 1}))
        |> BackPassage.run(%{room_id: "chengdu:qingyanggong", verb: "do_back", trailing: ""})

      assert conn.private.update_character.room_id == "emei:midao5"
      assert output_text(conn) =~ "钻进了青羊观树林内的密道"
    end

    test "未注册房间返回 :not_handled" do
      conn = build_conn(player("city:ma_chufang", "五毒教", %{"want_back_wudu" => 1}))

      assert BackPassage.run(conn, %{room_id: "city:nowhere", verb: "do_back", trailing: ""}) ==
               :not_handled
    end
  end
end
