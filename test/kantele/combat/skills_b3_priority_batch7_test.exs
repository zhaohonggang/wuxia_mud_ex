defmodule Kantele.Combat.SkillsB3PriorityBatch7Test do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Skills.Performs.JinbiaoJue.Huan

  defp target() do
    vitals = %{Vitals.new() | qi: 900, max_qi: 1000, jing: 1000, max_jing: 1000}

    %Kalevala.Character{
      id: "mob-1",
      name: "对手",
      pid: self(),
      room_id: "city:test",
      meta: %PlayerMeta{vitals: vitals, stats: Stats.new(), combat: Combat.new()}
    }
  end

  defp published_text(conn) do
    conn.private.channel_changes
    |> Enum.flat_map(fn
      {:publish, _channel, %Kalevala.Event{topic: Kalevala.Event.Message, data: data}, _, _} ->
        [data.text]

      _ ->
        []
    end)
    |> Enum.join("")
  end

  test "金莲幻生命中后输出暗器名与 eff_status_msg 状态行" do
    character = target()

    conn =
      Huan.resolve_incoming(
        build_conn(character),
        character,
        %{id: "player-1", pid: self(), name: "张三"},
        %{
          hit?: true,
          skill: 150,
          weapon_name: "飞璜石",
          base_unit: "块",
          rng: fn _ -> 1 end
        }
      )

    text = published_text(conn)

    assert text =~ "被张三那块飞璜石射中身体"
    assert text =~ "看起来可能受了点轻伤"
    assert conn.private.update_character.meta.vitals.qi == 900
  end
end
