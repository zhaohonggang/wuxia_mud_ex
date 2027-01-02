defmodule Kantele.World.OuyangPostRecruitTest do
  @moduledoc """
  GAP #964：欧阳克收徒成功后，若未会引路神蛇则 say + whisper 口诀并写
  `special/shenshe = 1`；已会则不重复。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Event
  alias Kantele.Character.FamilyEvent
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.Loader

  setup_all do
    world = Kantele.World.TestWorld.load()
    ke = Enum.find(world.characters, &(&1.name == "欧阳克")) || raise "欧阳克 not found"
    %{ke: ke, apprentice: ke.meta.apprentice}
  end

  defp player(env \\ %{"born_family" => "欧阳世家"}) do
    %Kalevala.Character{
      id: "player:test",
      name: "测试玩家",
      pid: self(),
      room_id: "baituo:dating",
      meta: %PlayerMeta{
        vitals: Vitals.new(),
        stats: %Stats{combat_exp: 300_000},
        combat: Kantele.Character.Combat.new(),
        env: env
      }
    }
  end

  defp recruit_data(ke, apprentice) do
    %Event{
      topic: "family/result",
      data: %{
        ok: true,
        family: "欧阳世家",
        master_id: ke.id,
        master_name: ke.name,
        apprentice: apprentice
      }
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %Kalevala.Character.Conn.Text{data: data} -> IO.iodata_to_binary(data)
      _ -> ""
    end)
    |> Enum.join()
  end

  defp channel_texts(conn) do
    conn.private.channel_changes
    |> Enum.map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  test "首次收徒：say + whisper 口诀 + 写 special/shenshe", %{ke: ke, apprentice: cfg} do
    conn = FamilyEvent.result(build_conn(player()), recruit_data(ke, cfg))

    updated = conn.private.update_character
    assert updated.meta.env["special/shenshe"] == 1
    assert updated.meta.family.name == "欧阳世家"

    assert output_text(conn) =~ "口诀是：@#$%^&*"
    assert output_text(conn) =~ "欧阳克在你耳边低声说道："
    assert channel_texts(conn) =~ "欧阳克说道：你还不会使用引路神蛇吧？"
  end

  test "已会神蛇：不重复 say/whisper，标记保持", %{ke: ke, apprentice: cfg} do
    env = %{"born_family" => "欧阳世家", "special/shenshe" => 1}
    conn = FamilyEvent.result(build_conn(player(env)), recruit_data(ke, cfg))

    updated = conn.private.update_character
    assert updated.meta.env["special/shenshe"] == 1

    refute output_text(conn) =~ "口诀是：@#$%^&*"
    refute channel_texts(conn) =~ "你还不会使用引路神蛇吧"
  end
end
