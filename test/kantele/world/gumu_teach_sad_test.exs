defmodule Kantele.World.GumuTeachSadTest do
  @moduledoc """
  GAP #1001 杨过 `teach_sad` 定向测试。
  
  LPC 依据：`kungfu/class/gumu/yang.c:138-217`。十道门全部是
  `command("say ...")` 房间广播、`return 1` 无私发；成功依次
  `message_vision` → `set_skill("sad-strike", 10)` → `tell_object` →
  `command("tan")` → `command("say 下去练习吧...")`。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kantele.Character.{PlayerMeta, Stats, Vitals}
  alias Kantele.World.{InquiryHandlers.GumuTeachSad, Loader}

  setup_all do
    world = Kantele.World.TestWorld.load()
    yang = Enum.find(world.characters, &(&1.name == "杨过")) || raise "杨过 not found"

    %{
      config: yang.meta.inquiries["黯然销魂掌"] || raise("黯然销魂掌 inquiry not found"),
      world: world
    }
  end

  defp conn(opts \\ []) do
    stats = %Stats{
      str: Keyword.get(opts, :str, 34),
      int: Keyword.get(opts, :int, 34),
      skills: %{
        "sad-strike" => Keyword.get(opts, :sad_skill, 0),
        "force" => Keyword.get(opts, :force, 320),
        "unarmed" => Keyword.get(opts, :unarmed, 200),
        "martial-cognize" => Keyword.get(opts, :martial_cognize, 200)
      }
    }

    env = %{
      "gender" => Keyword.get(opts, :gender, "男性"),
      "static/sadly" => Keyword.get(opts, :sadly, 3)
    }

    meta = %PlayerMeta{
      stats: stats,
      vitals: %Vitals{qi: 100, max_neili: Keyword.get(opts, :max_neili, 3000)},
      env: env,
      character: Keyword.get(opts, :character, "光明磊落")
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "gumu:yang",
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
      npc_id: "gumu_yang",
      npc_name: "杨过",
      npc_room_id: "gumu:yang"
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

  defp assert_say_deny(conn, deny) do
    assert channel_texts(conn) =~ "杨过说道：#{deny}"
    assert output_text(conn) == ""
    refute conn.private.update_character != nil
  end

  describe "UCL 数据落位" do
    test "字符串占位已换成 gumu_teach_sad，十门与成功文案齐备", %{config: config} do
      assert config["kind"] == "gumu_teach_sad"
      assert config["skill"] == "sad-strike"
      assert config["set_level"] == 10
      assert config["npc_name"] == "杨过"
      assert config["min_sadly"] == 3
      assert config["min_int"] == 34
      assert config["min_str"] == 34
      assert config["min_max_neili"] == 3000

      assert config["min_levels"] == %{
               "force" => 320,
               "unarmed" => 200,
               "martial-cognize" => 200
             }

      assert config["character_denies"] == ["阴险奸诈", "心狠手辣"]
      assert config["success_vision"] =~ "{name}"
      assert config["success_vision"] =~ "{npc}"
      assert config["success_text"] =~ "{HIG}"
      assert config["emote_text"] == "有满腹心事，不知谁能听他诉说..."
    end
  end

  describe "十道门（LPC 原序，全部 NPC say、无私发）" do
    test "1 已会 sad-strike → 先于性别门", %{config: config} do
      result = GumuTeachSad.run(conn(sad_skill: 1, gender: "女性"), config, data())
      assert_say_deny(result, "你不是已经会了吗？")
      refute channel_texts(result) =~ "只适合男性"
    end

    test "2 非男性 → 性别门先于 sadly", %{config: config} do
      result = GumuTeachSad.run(conn(gender: "女性", sadly: 0), config, data())
      assert_say_deny(result, "我这门武功只适合男性修炼，你还是算了吧！")
      refute channel_texts(result) =~ "思念妻子"
    end

    test "3 static/sadly < 3 → 思念门先于人格门", %{config: config} do
      result = GumuTeachSad.run(conn(sadly: 2, character: "心狠手辣"), config, data())
      assert_say_deny(result, "你体会不到那种思念妻子的情怀，无法领会我的黯然销魂掌！")
      refute channel_texts(result) =~ "一心想着去害人"
    end

    test "4 阴险奸诈/心狠手辣 → 人格门先于悟性门", %{config: config} do
      result = GumuTeachSad.run(conn(character: "阴险奸诈", int: 0), config, data())
      assert_say_deny(result, "你一心想着去害人，无法领悟黯然销魂的境界！")

      result = GumuTeachSad.run(conn(character: "心狠手辣", int: 0), config, data())
      assert_say_deny(result, "你一心想着去害人，无法领悟黯然销魂的境界！")
    end

    test "5 int < 34 → 悟性门", %{config: config} do
      result = GumuTeachSad.run(conn(int: 33, str: 0), config, data())
      assert_say_deny(result, "你先天悟性不足，无法领悟黯然销魂掌。")
    end

    test "6 str < 34 → 臂力门", %{config: config} do
      result = GumuTeachSad.run(conn(str: 33, max_neili: 0), config, data())
      assert_say_deny(result, "你先天臂力不足，无法修炼黯然销魂掌。")
    end

    test "7 max_neili < 3000 → 内力门", %{config: config} do
      result = GumuTeachSad.run(conn(max_neili: 2999, force: 0), config, data())
      assert_say_deny(result, "你的内力修为不足，无法练黯然销魂掌。")
    end

    test "8 force < 320 → 内功门", %{config: config} do
      result = GumuTeachSad.run(conn(force: 319, unarmed: 0), config, data())
      assert_say_deny(result, "你内功修为不足，无法修炼黯然销魂掌。")
    end

    test "9 unarmed < 200 → 基本拳脚门", %{config: config} do
      result = GumuTeachSad.run(conn(unarmed: 199, martial_cognize: 0), config, data())
      assert_say_deny(result, "你的基本拳脚不够娴熟，无法练黯然销魂掌。")
    end

    test "10 martial-cognize < 200 → 武学修养门", %{config: config} do
      result = GumuTeachSad.run(conn(martial_cognize: 199), config, data())
      assert_say_deny(result, "你武学修养不足，无法领悟炼黯然销魂掌。")
    end
  end

  describe "成功：vision → set_skill → tell_object → tan → say" do
    test "十门全过后落技能、广播 ANSI 文案并保留逐接收者占位", %{config: config} do
      result = GumuTeachSad.run(conn(), config, data())
      texts = channel_texts(result)

      assert texts =~ "{name}"
      assert texts =~ "看了看{npc}"
      assert texts =~ "，道：好！你我也算是颇有渊源，我就传你黯然销魂掌！"
      assert texts =~ ~r/\e\[1;37m/
      assert texts =~ ~r/\e\[0m/
      refute texts =~ "{HIW}"
      refute texts =~ "{NOR}"
      refute texts =~ "{nl}"

      assert output_text(result) =~ "你学会了「黯然销魂掌」。"
      assert output_text(result) =~ ~r/\e\[32m/
      refute output_text(result) =~ "{HIG}"

      assert texts =~ "杨过有满腹心事，不知谁能听他诉说..."
      assert texts =~ "杨过说道：下去练习吧，记得要好好对待你的妻子！"

      assert result.private.update_character.meta.stats.skills["sad-strike"] == 10
    end
  end
end
