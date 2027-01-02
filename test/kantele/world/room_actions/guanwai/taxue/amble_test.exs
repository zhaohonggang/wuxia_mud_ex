defmodule Kantele.World.RoomActions.Guanwai.Taxue.AmbleTest do
  @moduledoc """
  R10 `d/guanwai/taxue.c::do_amble`（verb `amble`，踏雪院踏雪无痕）定向测试。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Guanwai.Taxue.Amble
  alias Kantele.World.RoomActions.Helpers

  @room_id "guanwai:taxue"

  @busy "你现在忙着呢。\n"
  @fighting "你正忙着打架呢。\n"
  @not_winter "你在院子里面慢慢的溜达了一圈，满惬意，就是太无聊了。\n"
  @low_neili "你看了看满院的积雪，提了一口真气，忽然觉得内力有些不济。\n"
  @start "你深吸一口气，脚点积雪，轻飘飘的迈开步去。\n"

  @vision_low "$N晃晃悠悠的走了两步，“噗”的一下脚深深的陷入了雪中，一脸懊丧之色。\n"
  @vision_mid "$N勉勉强强的绕着院子走了一圈，留了一地深浅不一的脚印，惹得众人大笑。\n"

  @vision_high [
    "$N哈哈一笑，双足连环踏雪而走，身形飘洒之极！\n",
    "$N脸色木然，只是不住的凝神前行，背后几乎没有留下半点脚印。\n",
    "$N迈开大步，一步步的走了出去，不一会儿便走了一圈，自顾坐下冥神思索。\n"
  ]

  describe "注册表与季节" do
    test "do_amble 指向 Amble" do
      assert RoomActionHandlers.lookup(@room_id, "do_amble") == {:ok, {Amble, :run}}
    end

    test "is_valid?：10/11/12/1/2 月为冬月" do
      for m <- [10, 11, 12, 1, 2], do: assert(Amble.is_valid?(m))
      for m <- 3..9, do: refute(Amble.is_valid?(m))
    end

    test "其它房间 → :not_handled" do
      assert :not_handled = Amble.amble(conn(), params("city:kedian"), 1)
    end
  end

  describe "守门" do
    test "busy → 你现在忙着呢" do
      c = conn(combat: %Combat{busy: 2})
      assert output_text(Amble.amble(c, params(@room_id), 1)) == @busy
    end

    test "fighting → 你正忙着打架呢" do
      c = conn(combat: %Combat{enemies: [%{id: "npc:foe"}]})
      assert output_text(Amble.amble(c, params(@room_id), 1)) == @fighting
    end

    test "非冬月 → 溜达一圈文案，内力不扣、busy 2..4" do
      result = Amble.amble(conn(), params(@room_id), 6)

      assert output_text(result) == @not_winter
      assert applied(result).meta.vitals.neili == 200
      assert applied(result).meta.combat.busy in 2..4
    end

    test "冬月但 neili < 100 → 内力不济文案" do
      result = Amble.amble(conn(neili: 80), params(@room_id), 1)

      assert output_text(result) == @low_neili
      assert applied(result).meta.vitals.neili == 80
      assert applied(result).meta.combat.busy in 2..4
    end
  end

  describe "踏雪执行" do
    test "sixiang-bufa < 50 → 扣内力 50..99 + 陷雪 vision" do
      result = Amble.amble(conn(level: 30), params(@room_id), 12)

      assert output_text(result) == @start
      assert vision_text(result) == String.replace(@vision_low, "$N", "{npc}")
      assert applied(result).meta.vitals.neili in 101..150
      assert Stats.skill(applied(result).meta.stats, "sixiang-bufa") == 30
    end

    test "sixiang-bufa 50..99 → 留脚印 vision" do
      result = Amble.amble(conn(level: 70), params(@room_id), 10)

      assert output_text(result) == @start
      assert vision_text(result) == String.replace(@vision_mid, "$N", "{npc}")
      assert applied(result).meta.vitals.neili in 101..150
    end

    test "sixiang-bufa >= 100 → 三选一 vision + dodge/sixiang-bufa 提升" do
      result = Amble.amble(conn(level: 120), params(@room_id), 2)

      assert output_text(result) == @start

      assert Enum.member?(
               Enum.map(@vision_high, &String.replace(&1, "$N", "{npc}")),
               vision_text(result)
             )

      assert applied(result).meta.vitals.neili in 101..150
      assert Stats.skill(applied(result).meta.stats, "dodge") > 0
      assert Stats.skill(applied(result).meta.stats, "sixiang-bufa") > 120
    end
  end

  # ---- helpers ----

  defp conn(opts \\ []) do
    level = Keyword.get(opts, :level, 0)
    neili = Keyword.get(opts, :neili, 200)
    combat = Keyword.get(opts, :combat, %Combat{})

    character = %Kalevala.Character{
      id: "player:taxue_amble_test",
      name: "测试者",
      pid: self(),
      room_id: @room_id,
      meta: %PlayerMeta{
        stats: %Stats{
          combat_exp: 100_000_000,
          skills: %{"sixiang-bufa" => level}
        },
        vitals: %Vitals{
          qi: 150,
          max_qi: 150,
          jing: 120,
          max_jing: 120,
          neili: neili,
          max_neili: 500
        },
        combat: combat
      },
      inventory: []
    }

    %Conn{
      character: character,
      private: %Private{channel_changes: []},
      output: []
    }
  end

  defp params(room_id), do: %{verb: "amble", trailing: "", room_id: room_id}

  defp applied(conn), do: Helpers.current(conn)

  defp output_text(conn), do: Enum.map_join(conn.output, & &1.data)

  defp vision_text(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _chan, message, _opts, _err} -> message.data.text end)
    |> Enum.join("")
  end
end
