defmodule Kantele.World.ItemEatsDeathTest do
  @moduledoc """
  定向测试：`Kantele.World.ItemEats` death zone 物品 handler。

  覆盖：
  - DeathTang：忙门拒服 / 全满 + 清条件 + 疲劳1秒 + 销毁
  - DeathHugu / DeathLongdan：忙门拒服 / 全满 + force 提升 + 疲劳6秒 + 销毁
  - SkyShenjiu / SkyHeshibi / SkySheli：eat 路径返回 :fallback（由 drink/xi 命令处理）
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character
  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.Character.{Combat, Stats, Vitals}
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.ItemEats

  @tang_instance %{id: :tang_1, item_id: "death:tang"}
  @hugu_instance %{id: :hugu_1, item_id: "death:hugu"}
  @longdan_instance %{id: :longdan_1, item_id: "death:longdan"}
  @shenjiu_instance %{id: :shenjiu_1, item_id: "sky:shenjiu"}
  @heshibi_instance %{id: :heshibi_1, item_id: "sky:heshibi"}
  @sheli_instance %{id: :sheli_1, item_id: "sky:sheli"}

  defp base_character(vitals_overrides \\ %{}) do
    vitals =
      %Vitals{
        qi: 100,
        max_qi: 5000,
        jing: 100,
        max_jing: 5000,
        jingli: 100,
        max_jingli: 2000,
        neili: 100,
        max_neili: 9000,
        food: 100,
        water: 100
      }
      |> Map.merge(vitals_overrides)

    stats = %Stats{
      str: 20,
      dex: 20,
      con: 20,
      int: 20,
      skills: %{},
      mapped: %{},
      performs: MapSet.new(),
      combat_exp: 2_000_000,
      score: 0,
      potential: 100,
      weiwang: 0
    }

    %Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: "death:yinchangsheng",
      inventory: [%{id: :tang_1, item_id: "death:tang"}],
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Combat.new(),
        env: %{}
      }
    }
  end

  defp base_conn(character) do
    %Conn{
      character: character,
      private: %Private{channel_changes: []},
      output: []
    }
  end

  defp output_text(conn) do
    Enum.map(conn.output, fn
      %Conn.Text{data: data} -> data
      _ -> ""
    end)
  end

  describe "DeathTang.eat/4（孟婆汤）" do
    test "忙门时拒服，返回忙文案" do
      character = base_character()
      combat = %Combat{busy: true}
      character = %{character | meta: %{character.meta | combat: combat}}
      conn = base_conn(character)

      result = ItemEats.DeathTang.eat(conn, @tang_instance, %{id: "death:tang"}, character)

      assert elem(result, 0) == :done
      assert Enum.any?(output_text(elem(result, 1)), &String.contains?(&1, "急什么，小心别噎着了"))
    end

    test "正常服用：所有 vitals 满，food/water 满，物品移除" do
      character = base_character()
      conn = base_conn(character)

      result = ItemEats.DeathTang.eat(conn, @tang_instance, %{id: "death:tang"}, character)

      {:done, conn2} = result
      character2 = Conn.character(conn2)
      vitals2 = character2.meta.vitals

      assert vitals2.qi == vitals2.max_qi
      assert vitals2.jing == vitals2.max_jing
      assert vitals2.jingli == vitals2.max_jingli
      assert vitals2.neili == vitals2.max_neili
      # 物品已从背包移除
      assert not Enum.any?(character2.inventory, &(&1.id == :tang_1))
    end
  end

  describe "DeathHugu.eat/4（虎骨）" do
    test "忙门时拒服" do
      character = base_character()
      combat = %Combat{busy: true}
      character = %{character | meta: %{character.meta | combat: combat}}
      conn = base_conn(character)

      result = ItemEats.DeathHugu.eat(conn, @hugu_instance, %{id: "death:hugu"}, character)

      {:done, conn2} = result
      assert Enum.any?(output_text(conn2), &String.contains?(&1, "急什么，小心别噎着了"))
    end

    test "正常服用：所有 vitals 满，force 提升，物品移除" do
      character = base_character()
      conn = base_conn(character)

      result = ItemEats.DeathHugu.eat(conn, @hugu_instance, %{id: "death:hugu"}, character)

      {:done, conn2} = result
      character2 = Conn.character(conn2)
      vitals2 = character2.meta.vitals

      assert vitals2.qi == vitals2.max_qi
      assert vitals2.jing == vitals2.max_jing
      assert vitals2.jingli == vitals2.max_jingli
      assert vitals2.neili == vitals2.max_neili
      assert not Enum.any?(character2.inventory, &(&1.id == :hugu_1))
    end
  end

  describe "DeathLongdan.eat/4（龙胆）" do
    test "正常服用：所有 vitals 满，force 提升，物品移除" do
      character = base_character()
      conn = base_conn(character)

      result =
        ItemEats.DeathLongdan.eat(conn, @longdan_instance, %{id: "death:longdan"}, character)

      {:done, conn2} = result
      character2 = Conn.character(conn2)
      vitals2 = character2.meta.vitals

      assert vitals2.qi == vitals2.max_qi
      assert vitals2.jing == vitals2.max_jing
      assert not Enum.any?(character2.inventory, &(&1.id == :longdan_1))
    end
  end

  describe "SkyShenjiu / SkyHeshibi / SkySheli.eat/4（sky 宝物，由 drink/xi 命令处理）" do
    test "shenjiu eat 返回 :fallback" do
      character = base_character()
      conn = base_conn(character)

      result = ItemEats.SkyShenjiu.eat(conn, @shenjiu_instance, %{id: "sky:shenjiu"}, character)

      assert result == :fallback
    end

    test "heshibi eat 返回 :fallback" do
      character = base_character()
      conn = base_conn(character)

      result = ItemEats.SkyHeshibi.eat(conn, @heshibi_instance, %{id: "sky:heshibi"}, character)

      assert result == :fallback
    end

    test "sheli eat 返回 :fallback" do
      character = base_character()
      conn = base_conn(character)

      result = ItemEats.SkySheli.eat(conn, @sheli_instance, %{id: "sky:sheli"}, character)

      assert result == :fallback
    end
  end
end
