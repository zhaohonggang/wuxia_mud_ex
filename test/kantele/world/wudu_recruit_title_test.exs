defmodule Kantele.World.WuduRecruitTitleTest do
  @moduledoc """
  GAP #981：五毒教收徒成功后 `ob->set("title", ...)` 落玩家 meta.title。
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
    %{world: world}
  end

  defp npc(world, name) do
    Enum.find(world.characters, &(&1.name == name)) || raise("missing #{name}")
  end

  defp player(opts \\ []) do
    %Kalevala.Character{
      id: "player:test",
      name: "测试玩家",
      pid: self(),
      room_id: "wudu:neijin",
      meta: %PlayerMeta{
        vitals: Vitals.new(),
        stats: %Stats{
          combat_exp: Keyword.get(opts, :exp, 200_000),
          shen: Keyword.get(opts, :shen, 0),
          skills: Keyword.get(opts, :skills, %{})
        },
        combat: Kantele.Character.Combat.new()
      }
    }
  end

  defp channel_texts(conn) do
    conn.private.channel_changes
    |> Enum.map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  test "五毒教收徒成功写入 meta.title", %{world: world} do
    daoshi = npc(world, "游方道人")
    cfg = daoshi.meta.apprentice

    event = %Event{
      topic: "family/result",
      data: %{
        ok: true,
        family: "五毒教",
        master_id: daoshi.id,
        master_name: daoshi.name,
        apprentice: cfg
      }
    }

    conn = FamilyEvent.result(build_conn(player()), event)
    updated = conn.private.update_character

    assert updated.meta.family.name == "五毒教"
    assert updated.meta.title == "五毒教教众"
  end

  test "齐云敖收徒成功广播 nod 动作（GAP #980）", %{world: world} do
    qiyunao = npc(world, "齐云敖")
    cfg = qiyunao.meta.apprentice

    event = %Event{
      topic: "family/result",
      data: %{
        ok: true,
        family: "五毒教",
        master_id: qiyunao.id,
        master_name: qiyunao.name,
        apprentice: cfg
      }
    }

    student =
      player(shen: -30_000, exp: 200_000, skills: %{"wudu-xinfa" => 80, "wudu-qishu" => 80})

    conn = FamilyEvent.result(build_conn(student), event)

    assert conn.private.update_character.meta.title == "五毒教护法"
    assert channel_texts(conn) =~ "齐云敖点了点头。"
  end

  test "何铁手/齐云敖/沙千里/游方道人 title 配置正确", %{world: world} do
    assert npc(world, "何铁手").meta.apprentice.recruit_title == "五毒教长老"
    assert npc(world, "齐云敖").meta.apprentice.recruit_title == "五毒教护法"
    assert npc(world, "沙千里").meta.apprentice.recruit_title == "五毒教教众"
    assert npc(world, "游方道人").meta.apprentice.recruit_title == "五毒教教众"
  end
end
