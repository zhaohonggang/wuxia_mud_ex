defmodule Kantele.Character.GiveEventCharacterTest do
  @moduledoc """
  GAP #962：`give` 的角色对象收受端与回执。

  - `accept_character/2`（NPC 进程）：按 `accept` 规则把角色对象分发给
    `Kantele.World.OuyangkeAccept`；无规则时回「不肯要」。
  - `result_character_object/2`（玩家进程）：结算银两 / `shen` / `can_learn`
    计数，从 `meta.carrying` 移除，`count > 10` 时解锁灵蛇拳。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character
  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kantele.Character.Carry
  alias Kantele.Character.GiveEvent
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  setup do
    Carry.reset()
    :ok
  end

  describe "accept_character/2（NPC 侧）" do
    test "无角色类 accept 规则 → 回 ok:false" do
      npc = npc(%{accept: nil})
      conn = npc_conn(npc)

      GiveEvent.accept_character(conn, %{
        data: %{carried: carried(), from_name: "张三", reply_to: self()}
      })

      assert_receive %Event{topic: "give_character_object/result", data: %{ok: false}}
    end

    test "有 ouyangke_woman 规则 → 转交 OuyangkeAccept 处理" do
      npc = npc(%{accept: [%{kind: "ouyangke_woman", accept: true}]})
      conn = npc_conn(npc)

      GiveEvent.accept_character(conn, %{
        data: %{carried: carried(), from_name: "张三", reply_to: self()}
      })

      assert_receive %Event{topic: "give_character_object/result", data: %{ok: true}}
    end
  end

  describe "result_character_object/2（赠与者侧）" do
    test "结算银两 / shen / can_learn，并从 carrying 移除" do
      character =
        player()
        |> Carry.add(carried_entry())
        |> Map.put(:meta, %{
          player().meta
          | stats: %{player().meta.stats | shen: 1000},
            marks: %{}
        })

      conn = player_conn(character)

      conn =
        GiveEvent.result_character_object(conn, %{
          data: %{
            ok: true,
            carried_id: "npc:woman",
            carried_name: "韦春芳",
            coins: 8000,
            shen_delta: -60,
            can_learn_add: 3
          }
        })

      character = current(conn)

      assert Carry.carrying(character) == []
      refute Carry.carried?("npc:woman")
      assert character.meta.coins == 8000
      assert character.meta.stats.shen == 940
      assert Map.get(character.meta.marks, "can_learn/lingshe-quan/count") == 3
      assert text(conn) =~ "已经被带走了"
    end

    test "can_learn 计数超过 10 → 解锁灵蛇拳并提示" do
      character =
        player()
        |> Map.put(:meta, %{
          player().meta
          | marks: %{"can_learn/lingshe-quan/count" => 9}
        })

      conn = player_conn(character)

      conn =
        GiveEvent.result_character_object(conn, %{
          data: %{
            ok: true,
            carried_id: "npc:woman",
            carried_name: "韦春芳",
            coins: 2000,
            shen_delta: 0,
            can_learn_add: 5
          }
        })

      character = current(conn)

      assert Map.get(character.meta.marks, "can_learn/lingshe-quan/count") == 14
      assert Map.get(character.meta.marks, "can_learn/lingshe-quan/ke") == 1
      assert text(conn) =~ "既然你帮了我这么多次"
    end

    test "未超 10 不解锁" do
      character =
        player()
        |> Map.put(:meta, %{
          player().meta
          | marks: %{"can_learn/lingshe-quan/count" => 2}
        })

      conn =
        player_conn(character)
        |> GiveEvent.result_character_object(%{
          data: %{
            ok: true,
            carried_id: "npc:woman",
            carried_name: "韦春芳",
            coins: 2000,
            shen_delta: 0,
            can_learn_add: 3
          }
        })

      refute Map.has_key?(current(conn).meta.marks, "can_learn/lingshe-quan/ke")
      refute text(conn) =~ "既然你帮了我这么多次"
    end

    test "拒收回执 → 只播拒绝理由，不动 carrying" do
      character = player() |> Carry.add(carried_entry())
      conn = player_conn(character)

      conn =
        GiveEvent.result_character_object(conn, %{
          data: %{ok: false, reason: "我欧阳克不需要这件东西。"}
        })

      assert [%{id: "npc:woman"}] = Carry.carrying(current(conn))
      assert text(conn) =~ "我欧阳克不需要这件东西"
    end
  end

  # ---- fixtures ----

  defp carried do
    %{
      id: "npc:woman",
      name: "韦春芳",
      pid: self(),
      gender: "女性",
      age: 20,
      per: 30,
      userp: false,
      born_family: "没有",
      family_name: nil,
      sex: %{},
      weight: 1_000_000,
      status: nil
    }
  end

  defp carried_entry do
    %{id: "npc:woman", name: "韦春芳", pid: self(), gender: "女性", age: 20, per: 30}
  end

  defp npc(overrides) do
    %Character{
      id: "ouyang_ouyangke",
      name: "欧阳克",
      pid: :c.pid(0, 3, 0),
      room_id: "baituo:dating",
      inventory: [],
      meta: %NonPlayerMeta{
        vitals: Vitals.new(),
        gender: "男性",
        age: 27,
        accept: Map.get(overrides, :accept),
        combat_config: %Kantele.Character.NPCConfig{spawn_room_id: "baituo:dating"}
      }
    }
  end

  defp npc_conn(npc) do
    %Conn{
      character: npc,
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp player do
    %Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: "baituo:dating",
      inventory: [],
      meta: %PlayerMeta{
        vitals: Vitals.new(),
        stats: %Stats{per: 20, shen: 0},
        coins: 0
      }
    }
  end

  defp player_conn(character) do
    %Conn{
      character: character,
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp current(conn), do: conn.private.update_character || conn.character

  defp text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Conn.Text{data: d} -> [IO.iodata_to_binary(d)]
      _ -> []
    end)
    |> Enum.join("")
  end
end
