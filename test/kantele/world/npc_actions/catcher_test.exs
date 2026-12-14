defmodule Kantele.World.NpcActions.CatcherTest do
  @moduledoc """
  捕快张召重行为模块定向测试（Task #4 T5）。

  覆盖 start_catch 目标登记/心跳、fight_ob 忙乱、catch_ob 落狱事件、
  scan 脱离/归案/续拍，以及 catcher/capture、condition/clear 事件路由。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kantele.Admin.Prison
  alias Kantele.Character.Combat
  alias Kantele.Character.ConditionEvent
  alias Kantele.Character.Events
  alias Kantele.Character.NonPlayerEvents
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.NpcActions.Catcher

  @npc_room "city:kedian"
  @target_room "city:kedian"

  setup do
    Prison.ensure!()
    Prison.release("张召重")
    on_exit(fn -> Prison.release("张召重") end)
    :ok
  end

  # ---- helpers ----

  defp catcher_conn(opts \\ []) do
    meta = %NonPlayerMeta{
      zone_id: "liuxi",
      env: Keyword.get(opts, :env, %{}),
      stats: %Stats{combat_exp: 1_800_000, skills: %{"unarmed" => 200}},
      vitals: %Vitals{
        qi: 5000,
        max_qi: 5000,
        base_qi: 5000,
        jing: 2500,
        max_jing: 2500,
        base_jing: 2500,
        neili: 5500,
        max_neili: 5500,
        base_neili: 5500
      },
      combat: Keyword.get(opts, :combat, Combat.new())
    }

    %Conn{
      character: %Kalevala.Character{
        id: "catcher:zhang",
        name: "张召重",
        room_id: @npc_room,
        pid: self(),
        meta: meta
      },
      private: %Conn.Private{
        room: %Kantele.World.Room{id: @npc_room},
        channel_changes: []
      },
      output: []
    }
  end

  defp target_character(opts \\ []) do
    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player:tester"),
      name: Keyword.get(opts, :name, "张召重"),
      room_id: Keyword.get(opts, :room_id, @target_room),
      pid: Keyword.get(opts, :pid, self()),
      meta: %PlayerMeta{
        env: Keyword.get(opts, :env, %{}),
        stats: Stats.new(),
        combat: Combat.new(),
        vitals: Vitals.new()
      }
    }
  end

  defp current_character(conn), do: conn.private.update_character || conn.character

  defp vision_texts(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, _, event, _, _} when is_map(event) -> event.data.type == "vision"
      _ -> false
    end)
    |> Enum.map(fn {:publish, _, event, _, _} -> event.data.text end)
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  # ---- start_catch/2 ----

  describe "start_catch/2" do
    test "登记 catch_ob 并起 2 秒 scan 心跳" do
      conn = catcher_conn()
      target = target_character()

      {:ok, conn} = Catcher.start_catch(conn, target)
      npc = current_character(conn)

      assert npc.meta.env[:catch_ob] == %{
               id: target.id,
               pid: self(),
               name: target.name,
               room_id: @target_room
             }

      assert is_reference(npc.meta.env[:catch_scan_ref])
      assert_receive %Event{topic: "catcher/scan"}, 2500
    end

    test "开场白与 chat 文案按 LPC 顺序广播" do
      conn = catcher_conn()
      {:ok, conn} = Catcher.start_catch(conn, target_character())
      texts = vision_texts(conn)

      assert Enum.any?(texts, &String.contains?(&1, "走了过来，看到"))
      assert Enum.any?(texts, &String.contains?(&1, "海捕文书"))
    end
  end

  # ---- fight_ob/2 ----

  describe "fight_ob/2" do
    test "非目标攻击捕快：目标进程收到 busy 2 事件" do
      conn =
        catcher_conn(
          env: %{
            catch_ob: %{id: "player:real", pid: self(), name: "真凶", room_id: @npc_room}
          }
        )

      target = target_character(id: "player:bystander", name: "旁观者")
      _conn = Catcher.fight_ob(conn, target)

      assert_received %Event{
        topic: "combat/attacker-cost",
        data: %{busy: 2}
      }
    end
  end

  # ---- catch_ob/2 ----

  describe "catch_ob/2" do
    test "发 catcher/capture 到目标进程，清 need_catch，销毁捕快" do
      conn =
        catcher_conn(
          env: %{
            catch_ob: %{id: "player:tester", pid: self()},
            catch_scan_ref: make_ref()
          }
        )

      target = target_character(env: %{"combat/need_catch" => true})

      {:ok, conn, target_after} = Catcher.catch_ob(conn, target)

      assert_received %Event{
        topic: "catcher/capture",
        data: %{room_id: "changan:prison", minutes: 30, by: "张召重"}
      }

      refute Map.has_key?(target_after.meta.env, "combat/need_catch")
      refute Map.has_key?(target_after.meta.env[:combat] || %{}, :need_catch)
      assert current_character(conn).meta.combat.dead == true
      refute_received %Event{topic: "catcher/scan"}
    end
  end

  # ---- scan/2 + scan_event/2 ----

  describe "scan/2 与 scan_event/2" do
    test "目标脱离房间 → :escaped，停心跳并销毁" do
      conn = catcher_conn(env: %{catch_scan_ref: make_ref()})
      target = target_character(room_id: "city:other")

      {:ok, :escaped, conn} = Catcher.scan(conn, target)
      assert current_character(conn).meta.combat.dead == true
      refute_received %Event{topic: "catcher/scan"}
    end

    test "目标存活同房 → scan_event 续投下一拍" do
      ref = %{id: "player:tester", pid: self(), name: "张召重", room_id: @npc_room}
      conn = catcher_conn(env: %{catch_ob: ref})
      _conn = Catcher.scan_event(conn, %Event{topic: "catcher/scan", data: %{}})

      assert_receive %Event{topic: "catcher/scan"}, 2500
    end

    test "catch_ob 丢失 → 广播离去并销毁（LPC scan 第一分支）" do
      conn = catcher_conn()
      result = Catcher.scan_event(conn, %Event{topic: "catcher/scan", data: %{}})

      assert current_character(result).meta.combat.dead == true
      assert Enum.any?(vision_texts(result), &String.contains?(&1, "转身离去"))
    end
  end

  # ---- 事件路由 ----

  describe "事件路由" do
    test "catcher/capture 落狱：记刑期、清 killer、落 vitals" do
      player =
        target_character(
          name: "张召重",
          env: %{"combat/need_catch" => true},
          vitals: Vitals.new()
        )

      conn =
        build_conn(player)
        |> Conn.put_session("conditions", %{"killer" => %{"level" => 1}, "drunk" => %{}})

      result =
        Events.call(conn, %Event{
          topic: "catcher/capture",
          data: %{by: "张召重", room_id: "changan:prison", minutes: 30}
        })

      assert Prison.in_prison?("张召重")
      detail = Prison.detail("张召重")
      assert detail.reason == "catch"
      assert detail.minutes == 30
      assert detail.room == "changan:prison"

      assert Conn.get_session(result, "conditions") == %{"drunk" => %{}}
      refute Conn.get_session(result, "cond_applyer")["killer"]

      character = result.private.update_character || result.character
      assert character.room_id == "changan:prison"
      assert character.meta.env["startroom"] == "changan:prison"
      refute Map.has_key?(character.meta.env, "combat/need_catch")
      assert character.meta.vitals.qi == 0
      assert character.meta.vitals.jing == 0
      assert character.meta.vitals.max_qi == 1
      assert character.meta.vitals.neili == 0
    end

    test "condition/clear 在玩家与 NPC 两侧都路由到具名清除" do
      conn =
        build_conn(target_character())
        |> Conn.put_session("conditions", %{"killer" => %{}, "poison" => %{}})

      event = %Event{topic: "condition/clear", data: %{name: "killer"}}

      player_result = Events.call(conn, event)
      npc_result = NonPlayerEvents.call(conn, event)

      assert Conn.get_session(player_result, "conditions") == %{"poison" => %{}}
      assert Conn.get_session(npc_result, "conditions") == %{"poison" => %{}}
    end

    test "catcher/no_fight 渲染目标提示并自移广场" do
      conn = build_conn(target_character())

      result =
        Events.call(conn, %Event{
          topic: "catcher/no_fight",
          data: %{npc_name: "张召重", room_id: "city:guangchang"}
        })

      text = output_text(result)
      assert text =~ "你看到张召重"
      assert text =~ "不是鱼死，就是网破"
      assert (result.private.update_character || result.character).room_id == "city:guangchang"
    end

    test "catcher/scan 路由到 NPC 侧 scan_event" do
      ref = %{id: "player:tester", pid: self(), name: "张召重", room_id: @npc_room}
      conn = catcher_conn(env: %{catch_ob: ref})

      result = NonPlayerEvents.call(conn, %Event{topic: "catcher/scan", data: %{}})

      assert is_reference(current_character(result).meta.env[:catch_scan_ref])
    end
  end

  # ---- 辅助校验 ----

  test "ConditionEvent.clear_named/2 只清指定条件" do
    conn =
      build_conn(target_character())
      |> Conn.put_session("conditions", %{"killer" => %{}, "drunk" => %{}})

    result = ConditionEvent.clear_named(conn, "killer")
    assert Conn.get_session(result, "conditions") == %{"drunk" => %{}}
  end
end
