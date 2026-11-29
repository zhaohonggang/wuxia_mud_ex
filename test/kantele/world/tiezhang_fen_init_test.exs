defmodule Kantele.World.TiezhangFenInitTest do
  @moduledoc """
  UG-05 GAP #924 定向测试：司徒焚 `init()` 守卫警告 / 开战链
  （LPC `kungfu/class/tiezhang/fen.c:133-174`）。

  覆盖 LPC 的三档：
    1. `warned < 3` → 两句警告 + `add_temp("warned", 1)`；
    2. `warned >= 3 && stay < 3` → 静默 `add_temp("stay", 1)`；
    3. 两档都满 → 喝骂 + `call_out("hiting_ob", 1, ob)`；
       `hiting_ob` 双向开战并接 LPC 原样存在的 `moving_ob` call_out。
  另外覆盖本帮 / 已有 move_party 标记 / 非司徒焚 NPC 不触发。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kantele.Character.{Combat, PlayerMeta, Stats, Vitals}
  alias Kantele.World.Loader
  alias Kantele.World.NpcActions.NpcAttack
  alias Kantele.World.NpcInit

  @warned_key "warned"
  @stay_key "stay"
  @pending_key "tiezhang_fen/hiting_pending"
  @fen_mark "绝情谷--铁掌帮"

  setup_all do
    %{world: Loader.load()}
  end

  defp fen(world) do
    zone = Enum.find(world.zones, &(&1.id == "clone_lib"))
    npc = Map.get(zone.characters || %{}, :tiezhang_fen)
    assert npc, "clone_lib:tiezhang_fen 应加载"
    %{npc | pid: self()}
  end

  defp player(opts \\ []) do
    family = Keyword.get(opts, :family, "绝情谷")

    meta = %PlayerMeta{
      vitals: %Vitals{qi: 100, max_qi: 100},
      stats: %Stats{},
      combat: %Combat{},
      env: %{},
      temp: Keyword.get(opts, :temp, %{}),
      marks: Keyword.get(opts, :marks, %{}),
      family: if(family, do: %{family_name: family}, else: nil)
    }

    %{
      id: "player:test",
      name: "测试玩家",
      room_id: "tiezhang:guangchang",
      pid: Keyword.get(opts, :pid, self()),
      meta: meta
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

  test "首次越界：两句警告 + warned 加一", ctx do
    assert {:vision, text} = NpcInit.init(fen(ctx.world), player())
    assert text =~ "站住！你不是铁掌帮弟子，不能在此久留！"
    assert text =~ "你还是速速离开此地吧，不然我可要对你不客气了！！"

    assert_receive %Event{
                     topic: "trap/effect",
                     data: %{effects: effects}
                   }

    assert effects == [{:set_temp, @warned_key, 1}]
  end

  test "第三次警告后：静默累计 stay", ctx do
    assert NpcInit.init(
             fen(ctx.world),
             player(temp: %{@warned_key => 3, @stay_key => 2})
           ) == :skip

    assert_receive %Event{
                     topic: "trap/effect",
                     data: %{effects: [{:set_temp, @stay_key, 3}]}
                   }
  end

  test "两档都满：喝骂 + call_out(hiting_ob, 1)", ctx do
    npc = fen(ctx.world)
    p = player(temp: %{@warned_key => 3, @stay_key => 3})

    assert {:vision, text} = NpcInit.init(npc, p)
    assert text =~ "你活得不耐烦了，竟敢到铁掌帮来撒野！"

    assert_receive %Event{
                     topic: "trap/effect",
                     data: %{effects: [{:set_temp, @pending_key, true}]}
                   }

    # CallOut.schedule 用 Process.send_after，按 LPC 1 拍 = 1 秒投递。
    assert_receive %Event{
                     topic: "npc/call-out",
                     data: %{
                       module: NpcInit,
                       function: :hiting_ob,
                       args: [%{id: "player:test", name: "测试玩家"}]
                     }
                   },
                   1_500
  end

  test "hiting_ob：双向开战、清 pending、接 moving_ob 尾拍", ctx do
    npc = fen(ctx.world)
    p = player(temp: %{@pending_key => true})
    player_ref = NpcAttack.ref(p)
    npc_id = npc.id
    conn = npc_conn(npc)

    assert NpcInit.hiting_ob(conn, player_ref) == conn

    assert_receive %Event{
                     topic: "combat/start",
                     data: %{enemy: %{id: ^npc_id}, initiator_id: ^npc_id, type: "kill"}
                   }

    assert_receive %Event{
                     topic: "combat/start",
                     data: %{enemy: ^player_ref, initiator_id: ^npc_id, type: "kill"}
                   }

    assert_receive %Event{
                     topic: "trap/effect",
                     data: %{effects: [{:delete_temp, @pending_key}]}
                   }

    assert_receive %Event{
                     topic: "npc/call-out",
                     data: %{module: NpcInit, function: :moving_ob}
                   },
                   1_500
  end

  test "本帮玩家 / 已有绝情谷标记 / 非司徒焚 NPC 均不触发", ctx do
    assert NpcInit.init(fen(ctx.world), player(family: "铁掌帮")) == :skip
    refute_receive %Event{topic: "trap/effect"}

    assert NpcInit.init(
             fen(ctx.world),
             player(marks: %{@fen_mark => 1})
           ) == :skip
    refute_receive %Event{topic: "trap/effect"}

    other = %{name: "别的NPC", meta: %{aliases: ["fen"]}}
    assert NpcInit.init(other, player()) == :skip
    refute_receive %Event{topic: "trap/effect"}
  end

  test "moving_ob 是 LPC fen.c 的无定义尾拍，ex 保持空操作", ctx do
    conn = npc_conn(fen(ctx.world))
    assert NpcInit.moving_ob(conn, %{id: "player:test"}) == conn
  end
end
