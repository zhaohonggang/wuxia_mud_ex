defmodule Kantele.Character.LookViewStaticQuestTest do
  @moduledoc """
  LPC `cmds/std/look.c:248` 静态任务「！」标记定向测试。
  """

  use ExUnit.Case, async: true

  alias Kantele.Character.{Combat, LookView, PlayerMeta, Stats, Vitals}
  alias Kantele.Quest

  defp viewer(opts \\ []) do
    %Kalevala.Character{
      id: "player:1",
      name: "张三",
      pid: self(),
      room_id: "test:room",
      meta: %PlayerMeta{
        vitals: Vitals.new(),
        stats: Stats.new(),
        combat: Combat.new(),
        quests: Keyword.get(opts, :quests, Quest.new())
      }
    }
  end

  defp npc(id, name) do
    %Kalevala.Character{
      id: id,
      name: name,
      pid: self(),
      room_id: "test:room",
      meta: %Kantele.Character.NonPlayerMeta{}
    }
  end

  defp text(value), do: value |> IO.iodata_to_binary()

  test "有可接静态任务的 NPC 名前带全角！" do
    rendered =
      LookView.render("_character", %{character: npc("liuxi:butong", "周不通"), viewer: viewer()})

    assert text(rendered) =~ "- ！{character"
  end

  test "任务日志满或在办前置任务时不显示标记" do
    {:ok, quests} = Quest.set_todo(Quest.new(), %{file: "_0_tutorial1.c"})

    rendered =
      LookView.render("_character", %{
        character: npc("liuxi:butong", "周不通"),
        viewer: viewer(quests: quests)
      })

    refute text(rendered) =~ "- ！"
  end

  test "只可交付不可发布的 NPC 不显示标记" do
    rendered =
      LookView.render("_character", %{character: npc("wuguan:guojing", "郭靖"), viewer: viewer()})

    refute text(rendered) =~ "- ！"
  end

  test "玩家角色不显示任务标记" do
    rendered = LookView.render("_character", %{character: viewer(), viewer: viewer()})

    refute text(rendered) =~ "- ！"
  end

  test "look.extra.text 把 viewer 传到角色行" do
    rendered =
      LookView.render("look.extra.text", %{
        room: %{exits: []},
        characters: [npc("liuxi:butong", "周不通")],
        item_instances: [],
        viewer: viewer()
      })

    assert text(rendered) =~ "- ！{character"
  end
end
