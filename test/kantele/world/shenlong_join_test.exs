defmodule Kantele.World.ShenlongJoinTest do
  @moduledoc """
  神龙教 #N13-#N14 洪安通 / 苏荃 join 定向测试。

  LPC 依据：
    - `kungfu/class/shenlong/hong.c:155` `add_action("do_join", "join")` +
      `attempt_apprentice` → "对不起，我神龙教不对外收徒。" + return 0
    - `kungfu/class/shenlong/su.c:97` `add_action("do_join", "join")` +
      `attempt_apprentice` → 同上

  覆盖：shenlong:dating（洪安通）/shenlong:jushi（苏荃）注册、别的房间放行、
  别的 NPC 放行、join 房间广播拒绝文案、conn 被返回（不放行全局命令）。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.NpcActionHandlers
  alias Kantele.World.NpcActions.ShenlongJoin
  alias Kantele.World.Room

  @dating "shenlong:dating"
  @jushi "shenlong:jushi"
  @refuse_msg "对不起，我神龙教不对外收徒。"

  defp npc(name, aliases, room_id, opts \\ []) do
    %Kalevala.Character{
      id: Keyword.get(opts, :id, "npc:shenlong_join_test"),
      name: name,
      room_id: room_id,
      meta: %NonPlayerMeta{
        aliases: aliases,
        teach: %{family: "神龙教"}
      },
      pid: nil
    }
  end

  defp hong(opts \\ []), do: npc("洪安通", ["洪安通", "hong antong", "hong"], @dating, opts)
  defp su(opts \\ []), do: npc("苏荃", ["苏荃", "su quan", "su"], @jushi, opts)

  defp player(opts \\ []) do
    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player:shenlong_join_test"),
      name: Keyword.get(opts, :name, "李四"),
      pid: self(),
      room_id: Keyword.get(opts, :room_id, @dating),
      meta: %PlayerMeta{
        stats:
          Keyword.get(
            opts,
            :stats,
            %Stats{shen: -50_000, combat_exp: 500_000, skills: %{}}
          ),
        vitals: %Vitals{
          qi: 150,
          max_qi: 150,
          jing: 150,
          max_jing: 150,
          neili: 150,
          max_neili: 150
        },
        temp: Keyword.get(opts, :temp, %{})
      }
    }
  end

  defp handler_conn(opts \\ []) do
    %Conn{
      character: player(opts),
      private: %Conn.Private{
        room: %Room{id: Keyword.get(opts, :room_id, @dating)},
        channel_changes: []
      },
      output: []
    }
  end

  defp params(opts \\ []) do
    %{
      verb: "join",
      trailing: Keyword.get(opts, :trailing, ""),
      room_id: Keyword.get(opts, :room_id, @dating),
      npc: Keyword.get(opts, :npc, hong())
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %Conn.Text{data: data} -> data
      _ -> ""
    end)
    |> Enum.join("")
  end

  defp vision_text(conn) do
    conn.private.channel_changes
    |> Enum.map(fn
      {:publish, _channel, %Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.join("")
  end

  describe "注册与 UCL 数据" do
    test "shenlong:dating 的 join 已注册到 ShenlongJoin（洪安通）" do
      assert {:ok, {ShenlongJoin, :run}} = NpcActionHandlers.lookup(@dating, "join")
    end

    test "shenlong:jushi 的 join 已注册到 ShenlongJoin（苏荃）" do
      assert {:ok, {ShenlongJoin, :run}} = NpcActionHandlers.lookup(@jushi, "join")
    end

    test "其它房间未注册 join，不抢同名动词" do
      assert {:unimplemented, "join"} = NpcActionHandlers.lookup("city:kedian", "join")
    end
  end

  describe "join handler（LPC do_join / attempt_apprentice）" do
    test "洪安通 join → 房间广播拒绝文案，返回 conn（不放行全局命令）" do
      result = ShenlongJoin.run(handler_conn(), params(npc: hong()))

      assert is_map(result)
      assert vision_text(result) =~ "洪安通说道：#{@refuse_msg}"
      refute output_text(result) =~ "对不起"
    end

    test "苏荃 join → 房间广播拒绝文案，返回 conn（不放行全局命令）" do
      conn = handler_conn(room_id: @jushi)
      result = ShenlongJoin.run(conn, params(npc: su(), room_id: @jushi))

      assert is_map(result)
      assert vision_text(result) =~ "苏荃说道：#{@refuse_msg}"
      refute output_text(result) =~ "对不起"
    end

    test "别的房间 → :not_handled" do
      assert :not_handled =
               ShenlongJoin.run(handler_conn(), params(room_id: "city:kedian", npc: hong()))
    end

    test "别的 NPC → :not_handled" do
      assert :not_handled =
               ShenlongJoin.run(
                 handler_conn(),
                 params(npc: npc("章老三", ["zhang laosan", "zhang"], @dating))
               )
    end
  end
end
