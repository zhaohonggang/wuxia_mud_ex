defmodule Kantele.NPC.HaigonggongTest do
  @moduledoc """
  A-5-i 定向测试：海公公 `ask_for_zigong()` 四门 + `decide` 二连。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.NPC.Haigonggong
  alias Kantele.World.Loader
  alias Kantele.World.NpcActions.Decide

  @room "beijing:dongchang"

  defp asker(opts \\ []) do
    %Kalevala.Character{
      id: "player-a5i-zigong",
      name: "测试玩家",
      pid: self(),
      room_id: @room,
      meta: %PlayerMeta{
        stats: %Stats{
          con: 20,
          str: Keyword.get(opts, :str, 20),
          combat_exp: Keyword.get(opts, :combat_exp, 1000)
        },
        vitals: %Vitals{qi: 100, max_qi: 100, jing: 100, max_jing: 100},
        combat: %Combat{},
        env: Keyword.get(opts, :env, %{}),
        temp: Keyword.get(opts, :temp, %{})
      }
    }
  end

  defp npc, do: %Kalevala.Character{name: "海公公", room_id: @room}

  defp conn(opts \\ []) do
    %Conn{
      character: asker(opts),
      private: %Conn.Private{
        room: %Kantele.World.Room{id: @room},
        channel_changes: []
      },
      output: []
    }
  end

  defp vision_texts(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, _, event, _, _} when is_map(event) -> event.data.type == "vision"
      _ -> false
    end)
    |> Enum.map(fn {:publish, _, event, _, _} -> event.data.text end)
  end

  describe "UCL 接线与 ask_for_zigong" do
    test "海公公挂 Haigonggong" do
      chars = Kantele.World.TestWorld.load().characters |> Enum.filter(&(&1.name == "海公公"))
      assert chars != []
      assert Enum.any?(chars, &(&1.meta.ask_handler == "Kantele.NPC.Haigonggong"))
    end

    test "无性 / 女性 / 高龄 / 强壮四道门按 LPC 原序拒绝" do
      assert {:error, "你我同是阉人，何必开如此无聊的玩笑？\n"} =
               Haigonggong.execute(asker(env: %{"gender" => "无性"}), npc(), "zigong")

      assert {:error, "我虽已废，但一样可以给你这个小美人带来快乐，要不要试试？\n"} =
               Haigonggong.execute(asker(env: %{"gender" => "女性"}), npc(), "自宫")

      assert {:error, "你要进宫怎么不早点来？活了大半辈子才自宫这我倒是第一次听说。\n"} =
               Haigonggong.execute(asker(env: %{age_modify: 20}), npc(), "zigong")

      assert {:error, "这位好汉过于粗壮，自宫有碍观瞻，不妥，不妥。\n"} =
               Haigonggong.execute(asker(str: 40), npc(), "自宫")
    end

    test "通过四门：落 pending/zigong 并回 decide 提示" do
      player = asker(env: %{"gender" => "男性"})

      assert {:ok, msg, character} = Haigonggong.execute(player, npc(), "zigong")
      assert PlayerMeta.get_temp(character.meta, "pending/zigong") == 1
      assert String.contains?(msg, "自宫之后，不可后悔")
      assert String.contains?(msg, "(decide)")
    end
  end

  describe "decide 二连" do
    test "无 pending/zigong → :not_handled" do
      assert :not_handled =
               Decide.run(conn(), %{verb: "decide", room_id: @room, npc: npc(), trailing: ""})
    end

    test "命中 pending/zigong → 净身广播、落性别/门派、加经验、昏厥" do
      conn = conn(temp: %{"pending/zigong" => 1}, combat_exp: 1000)

      conn2 =
        case Decide.run(conn, %{verb: "decide", room_id: @room, npc: npc(), trailing: ""}) do
          :not_handled -> flunk("decide 未命中 pending/zigong")
          updated -> updated
        end

      character = conn2.private.update_character || conn2.character

      assert character.meta.temp["pending/zigong"] == nil
      assert character.meta.env["gender"] == "无性"
      assert character.meta.env["class"] == "eunach"
      assert character.meta.stats.combat_exp == 2000
      assert character.meta.vitals.qi == 0

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "净身"))
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "顿时惨叫一声昏了过去"))
    end
  end
end
