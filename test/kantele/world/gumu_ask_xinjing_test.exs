defmodule Kantele.World.GumuAskXinjingTest do
  @moduledoc """
  GAP #1000 林朝英 `ask_xinjing` 定向测试。
  
  LPC 依据：`kungfu/class/gumu/lin.c:172-197`。三条拒绝走 `command("say ...")`
  房间广播且 `return 1` 无私发文案；成功为 nod → ANSI message_vision（$N=玩家）
  → 写 `can_learn/yunv-xinjing/wall` 标记。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kantele.Character.{PlayerMeta, Stats, Vitals}
  alias Kantele.World.{InquiryHandlers.GumuXinjing, Loader}

  setup_all do
    world = Kantele.World.TestWorld.load()
    lin = Enum.find(world.characters, &(&1.name == "林朝英")) || raise "林朝英 not found"

    %{
      config: lin.meta.inquiries["玉女心经"] || raise("玉女心经 inquiry not found"),
      world: world
    }
  end

  defp conn(opts \\ []) do
    stats = %Stats{skills: %{"yunv-xinjing" => Keyword.get(opts, :skill, 180)}}

    meta = %PlayerMeta{
      stats: stats,
      vitals: %Vitals{qi: 100},
      family: %{name: "古墓派", master_name: Keyword.get(opts, :master_name, "林朝英")},
      marks: Keyword.get(opts, :marks, %{})
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "gumu:lin",
        inventory: [],
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp data do
    %{
      asker_id: "player:test",
      asker_name: "测试玩家",
      npc_id: "gumu_lin",
      npc_name: "林朝英",
      npc_room_id: "gumu:lin"
    }
  end

  defp output_text(conn) do
    (conn.output || [])
    |> Enum.map(fn
      %Conn.Text{data: data} -> data
      %Conn.EventText{text: %Conn.Text{data: data}} -> data
      _ -> ""
    end)
    |> Enum.join()
  end

  defp channel_texts(conn) do
    conn.private.channel_changes
    |> Enum.map(fn
      {:publish, _channel, %Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  describe "UCL 数据落位" do
    test "字符串占位已换成 gumu_xinjing，三门/标记/文案齐备", %{config: config} do
      assert config["kind"] == "gumu_xinjing"
      assert config["master_name"] == "林朝英"
      assert config["mark"] == "can_learn/yunv-xinjing/wall"
      assert config["min_levels"] == %{"yunv-xinjing" => 180}
      assert config["master_name_deny"] == "玉女心经的口诀我只传授给我的弟子。"
      assert config["learned_deny"] == "玉女心经的口诀我不是已经传授给你了吗？"
      assert config["min_level_deny"] == "你玉女心经的修为还不够，现在不能传授给你口诀。"
      assert config["success_vision"] =~ "{HIC}"
      assert config["success_vision"] =~ "{name}"
      assert config["emote_text"] == "点了点头。"
    end
  end

  describe "三道门（LPC 原序，全部 NPC say、无私发）" do
    test "非林朝英弟子 → 只广播 say，不私发", %{config: config} do
      result = GumuXinjing.run(conn(master_name: "小龙女"), config, data())

      assert channel_texts(result) =~
               "林朝英说道：玉女心经的口诀我只传授给我的弟子。"

      assert output_text(result) == ""
      assert is_nil(result.private.update_character)
    end

    test "已持口诀标记 → 先于技能门拒绝", %{config: config} do
      result =
        GumuXinjing.run(
          conn(skill: 0, marks: %{"can_learn/yunv-xinjing/wall" => 1}),
          config,
          data()
        )

      assert channel_texts(result) =~
               "林朝英说道：玉女心经的口诀我不是已经传授给你了吗？"

      refute channel_texts(result) =~ "修为还不够"
      assert output_text(result) == ""
    end

    test "玉女心经不足 180 → 修为门", %{config: config} do
      result = GumuXinjing.run(conn(skill: 179), config, data())

      assert channel_texts(result) =~
               "林朝英说道：你玉女心经的修为还不够，现在不能传授给你口诀。"

      assert output_text(result) == ""
    end
  end

  describe "成功：nod → ANSI message_vision → 写标记" do
    test "广播顺序、色码、玩家视角与持久化标记", %{config: config} do
      result = GumuXinjing.run(conn(), config, data())
      texts = channel_texts(result)

      assert texts =~ "林朝英点了点头。"
      assert texts =~ "林朝英说道：“好吧，现在我就将玉女心经的口诀传授给你，你可记好了！”"
      assert texts =~ "{name}。"
      assert texts =~ ~r/\e\[/
      refute texts =~ "{HIC}"
      refute texts =~ "{HIY}"
      refute texts =~ "{NOR}"

      assert output_text(result) == ""
      assert result.private.update_character.meta.marks["can_learn/yunv-xinjing/wall"] == 1
    end
  end
end
