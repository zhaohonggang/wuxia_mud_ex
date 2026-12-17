defmodule Kantele.Character.PkdEventTest do
  @moduledoc """
  PK_D daemon → 角色进程事件定向测试（LPC override/init/reward 的 EX 等价）。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest
  import Kalevala.Character.Conn, only: [get_session: 2]

  alias Kalevala.Event
  alias Kantele.Character.Events
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.PkdEvent
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  defp player(opts \\ []) do
    meta = %PlayerMeta{
      vitals: Vitals.new(),
      stats: %Stats{
        int: 20,
        combat_exp: Keyword.get(opts, :exp, 100_000),
        potential: Keyword.get(opts, :potential, 0),
        learned_points: 0
      },
      combat: Kantele.Character.Combat.new(),
      attack_killer: Keyword.get(opts, :killer, []),
      attack_want_kills: Keyword.get(opts, :want, []),
      marks: %{}
    }

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "p1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "pk:entry"),
      meta: meta
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp updated(conn), do: conn.private.update_character || conn.character

  describe "enter/2（init_player）" do
    test "备份 killer/want/conditions，清条件，写 state/pk 并传送" do
      character = player(killer: ["旧仇人"], want: ["旧目标"])
      session = %{"conditions" => %{"poison" => %{}}, "cond_applyer" => %{"poison" => "p0"}}

      conn =
        PkdEvent.enter(build_conn(character, session), %Event{
          topic: "pkd/enter",
          data: %{room_id: "pk:turen1", room_name: "屠人场1", mark_pk?: true}
        })

      char = updated(conn)
      assert PlayerMeta.get_temp(char.meta, "pkd/backup/killer") == ["旧仇人"]
      assert PlayerMeta.get_temp(char.meta, "pkd/backup/want") == ["旧目标"]
      assert PlayerMeta.get_temp(char.meta, "pkd/backup/conditions") == %{"poison" => %{}}
      assert char.meta.marks["state/pk"] == 1
      assert char.room_id == "pk:turen1"
      assert get_session(conn, "conditions") == nil
      assert output_text(conn) =~ "到了屠人场1"
    end
  end

  describe "restore/2（restore_status）" do
    test "恢复整张 condition 表并删除备份 temp" do
      meta =
        player().meta
        |> PlayerMeta.put_temp("pkd/backup/killer", ["旧仇人"])
        |> PlayerMeta.put_temp("pkd/backup/conditions", %{"poison" => %{}})
        |> PlayerMeta.put_temp("pkd/backup/cond_applyer", %{"poison" => "p0"})
        |> PlayerMeta.put_temp("pkd/in_competition", true)

      conn =
        PkdEvent.restore(
          build_conn(%{player() | meta: meta}),
          %Event{topic: "pkd/restore", data: %{room_id: "pk:entry"}}
        )

      char = updated(conn)
      assert PlayerMeta.get_temp(char.meta, "pkd/backup/killer") == nil
      assert PlayerMeta.get_temp(char.meta, "pkd/in_competition") == nil
      assert get_session(conn, "conditions") == %{"poison" => %{}}
    end
  end

  describe "reward/2（give_bouns）" do
    test "发放经验/潜能并累计 state/pk_win" do
      conn =
        PkdEvent.reward(
          build_conn(player(exp: 100_000, potential: 0)),
          %Event{topic: "pkd/reward", data: %{room_id: "pk:entry"}}
        )

      char = updated(conn)
      assert char.meta.stats.combat_exp > 100_000
      assert char.meta.stats.potential >= 1000
      assert char.meta.marks["state/pk_win"] == 1
      assert output_text(conn) =~ "通过这次大赛，你获得了"
    end
  end

  describe "事件路由" do
    test "pkd/notice 注册在玩家 scope，可由 Events.call 解析" do
      conn =
        Events.call(build_conn(player()), %Event{topic: "pkd/notice", data: %{text: "乌老大喊话测试\n"}})

      assert output_text(conn) =~ "乌老大喊话测试"
    end
  end
end
