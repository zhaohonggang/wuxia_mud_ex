defmodule Kantele.World.NpcActions.HostileLookTest do
  @moduledoc """
  GAP #1002 李莫愁 `do_look` 定向测试。
  
  LPC 依据：`kungfu/class/gumu/li.c:98-114`。命中 `id(target)` 后，
  非女性玩家收到房间广播 HIR 喝斥并被 `kill_ob`；女性玩家只 `return 1`。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Event
  alias Kantele.Character.{NonPlayerMeta, PlayerMeta}
  alias Kantele.World.{Loader, NpcActionDispatcher, NpcActionHandlers}
  alias Kantele.World.NpcActions.HostileLook

  @room_id "gumu:liangong3"

  setup_all do
    world = Kantele.World.TestWorld.load()
    li = Enum.find(world.characters, &(&1.name == "李莫愁")) || raise "李莫愁 not found"

    %{
      config: li.meta.look_reaction || raise("李莫愁 look_reaction not loaded"),
      meta: li.meta
    }
  end

  describe "UCL / 注册表落地" do
    test "loader 解析 look_reaction，且 Meta.trim 保留给房间侧 NPC 快照", %{config: config, meta: meta} do
      assert config["kind"] == "hostile_look"
      assert config["ids"] == ["gumu_li", "li mochou", "li", "mochou"]
      assert config["gender"] == "女性"
      assert config["missing_deny"] == "你要看什么？"
      assert config["message"] =~ "我最恨你们这些薄情的臭男人，去死吧！"
      assert meta.init.add_actions == ["look"]
      assert Kalevala.Meta.Trim.trim(meta).look_reaction == config
    end

    test "只在 gumu:liangong3 注册 look 动词" do
      assert {:ok, {HostileLook, :run}} = NpcActionHandlers.lookup(@room_id, "look")
      assert {:unimplemented, "look"} = NpcActionHandlers.lookup("gumu:li", "look")
    end
  end

  describe "run/2" do
    test "男性玩家 look li mochou → 广播 HIR 喝斥后 kill_ob，无私发", %{config: config} do
      npc = npc(config)
      conn = conn(gender: "男性", npc: npc)

      assert result = HostileLook.run(conn, params(npc))
      refute result == :not_handled
      assert result.output == []

      texts = channel_texts(result)
      assert length(texts) == 1
      assert hd(texts) =~ "\e[1;31m"
      assert hd(texts) =~ "李莫愁大怒，喝道：我最恨你们这些薄情的臭男人，去死吧！"
      assert hd(texts) =~ "\n\e[0m"

      assert_receive %Event{
        topic: "combat/start",
        data: %{
          enemy: %{id: "gumu_li"},
          initiator_id: "gumu_li",
          type: "kill"
        }
      }

      assert_receive %Event{
        topic: "combat/start",
        data: %{
          enemy: %{id: "player:test"},
          initiator_id: "gumu_li",
          type: "kill"
        }
      }
    end

    test "缺 gender 视为非女性，与 LPC (string)query(\"gender\") != \"女性\" 一致", %{config: config} do
      npc = npc(config)
      conn = conn(npc: npc)

      assert result = HostileLook.run(conn, params(npc))
      assert length(channel_texts(result)) == 1
      assert_receive %Event{topic: "combat/start", data: %{type: "kill"}}
      assert_receive %Event{topic: "combat/start", data: %{type: "kill"}}
    end

    test "女性玩家命中 id → 无私发、无广播、无攻击", %{config: config} do
      npc = npc(config)
      conn = conn(gender: "女性", npc: npc)

      assert result = HostileLook.run(conn, params(npc))
      assert result.output == []
      assert channel_texts(result) == []
      refute_receive %Event{topic: "combat/start"}
    end

    test "所有配置 id 与别名均命中", %{config: config} do
      for target <- ["gumu_li", "li mochou", "li", "MOCHOU"] do
        npc = npc(config)
        conn = conn(gender: "女性", npc: npc)

        assert HostileLook.run(conn, params(npc, target)) != :not_handled
      end
    end

    test "非 id 目标 → :not_handled，放行全局 look（notify_fail 返回 0）", %{config: config} do
      npc = npc(config)
      conn = conn(gender: "男性", npc: npc)

      for target <- ["", "wall", "bingpo zhen", "李莫愁"] do
        assert :not_handled = HostileLook.run(conn, params(npc, target))
      end

      assert conn.output == []
      assert channel_texts(conn) == []
      refute_receive %Event{topic: "combat/start"}
    end
  end

  describe "NpcActionDispatcher 集成" do
    test "gumu:liangong3 的 look li 被拦截；look wall 放行", %{config: config} do
      npc = npc(config)
      conn = conn(gender: "男性", npc: npc)

      assert {:handled, result} =
               NpcActionDispatcher.dispatch(
                 conn,
                 "look li",
                 &NpcActionHandlers.lookup/2,
                 fn _conn -> [npc] end
               )

      assert length(channel_texts(result)) == 1

      assert :not_handled =
               NpcActionDispatcher.dispatch(
                 conn,
                 "look wall",
                 &NpcActionHandlers.lookup/2,
                 fn _conn -> [npc] end
               )
    end
  end

  defp params(npc, trailing \\ "li mochou") do
    %{verb: "look", trailing: trailing, room_id: @room_id, npc: npc}
  end

  defp npc(config) do
    %Kalevala.Character{
      id: "gumu_li",
      pid: self(),
      name: "李莫愁",
      room_id: @room_id,
      meta: %NonPlayerMeta{
        aliases: ["gumu_li", "li mochou", "li", "mochou"],
        init: %{add_actions: ["look"], greet_delay: 0, heartbeat: 0},
        look_reaction: config
      }
    }
  end

  defp conn(opts) do
    env = if gender = Keyword.get(opts, :gender), do: %{gender: gender}, else: %{}

    %Kalevala.Character.Conn{
      character: %Kalevala.Character{
        id: "player:test",
        pid: self(),
        name: "测试玩家",
        room_id: @room_id,
        inventory: [],
        meta: %PlayerMeta{env: env}
      },
      private: %Kalevala.Character.Conn.Private{
        channel_changes: []
      },
      output: [],
      session: %{},
      assigns: %{}
    }
  end

  defp channel_texts(conn) do
    conn.private.channel_changes
    |> Enum.map(fn
      {:publish, _topic, event, _opts, _err} -> event.data.text
      _ -> ""
    end)
  end
end
