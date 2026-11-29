defmodule Kantele.World.JiumozhiBookAcceptTest do
  @moduledoc """
  #914 鸠摩智 `accept_object`（LPC jiumozhi.c:176-212）：
  六脉神剑谱 skybook 计数 → 满 10 授火焰刀；已会/非剑谱拒收。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character
  alias Kalevala.Character.Conn
  alias Kalevala.World.Item.Instance
  alias Kantele.Character.GiveEvent
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.JiumozhiBookAccept, as: Accept

  @book "clone_lib:liumai_shenjian"

  defp instance do
    %Instance{
      id: "jmz-inst-#{:erlang.unique_integer([:monotonic])}",
      item_id: @book,
      created_at: DateTime.utc_now()
    }
  end

  defp player_conn(opts \\ []) do
    stats =
      %Stats{
        skills: Keyword.get(opts, :skills, %{}),
        performs: MapSet.new(),
        gongxian: 0
      }

    %Conn{
      character: %Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "tianlongsi:munitang",
        inventory: Keyword.get(opts, :inventory, []),
        meta: %PlayerMeta{
          stats: stats,
          vitals: Vitals.new(),
          family: Keyword.get(opts, :family, %{}),
          env: Keyword.get(opts, :env, %{})
        }
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp publishes(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, "rooms:" <> _, _, _, _} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _channel, msg, _options, _fun} -> msg.data.text end)
  end

  defp data(instance, opts \\ []) do
    %{
      item_id: @book,
      instance_id: instance.id,
      from_id: "player:test",
      npc_name: "鸠摩智",
      room_id: "tianlongsi:munitang"
    }
    |> Map.merge(Map.new(opts))
  end

  describe "UCL 配置" do
    test "鸠摩智 accept 规则含 jiumozhi_book" do
      world = Kantele.World.Loader.load()
      zone = Enum.find(world.zones, &(&1.id == "clone_lib"))

      zhi =
        zone.characters
        |> values()
        |> Enum.find(&(&1.id == "clone_lib:tianlongsi_jiumozhi"))

      assert zhi, "缺少 tianlongsi_jiumozhi 定义"

      assert [%{kind: "jiumozhi_book", id: @book} | _] = zhi.meta.accept
      assert Enum.any?(zhi.meta.accept, &(&1.kind == "any" and &1.accept == false))
    end
  end

  defp values(%{} = map), do: Map.values(map)
  defp values(list) when is_list(list), do: list
  defp values(_), do: []

  defp updated(conn), do: Map.get(conn.private, :update_character) || conn.character

  describe "NPC 侧 handle/6" do
    test "把请求转发给赠与人进程" do
      inst = instance()

      npc_conn = %Conn{
        character: %Character{
          id: "tianlongsi_jiumozhi",
          name: "鸠摩智",
          room_id: "tianlongsi:munitang",
          inventory: [],
          meta: %{}
        },
        private: %Conn.Private{channel_changes: []},
        output: [],
        session: %{}
      }

      Accept.handle(
        npc_conn,
        npc_conn.character,
        inst,
        %{reply_to: self(), from_id: "player:test"},
        "测试玩家",
        %{}
      )

      assert_receive %Kalevala.Event{topic: "jiumozhi/book_accepted", data: %{instance_id: id}}
      assert id == inst.id
    end
  end

  describe "玩家侧 jiumozhi_book_accepted/2" do
    test "已会火焰刀 → 拒收，物品保留" do
      inst = instance()
      conn = player_conn(skills: %{"huoyan-dao" => 10}, inventory: [inst])

      conn = GiveEvent.jiumozhi_book_accepted(conn, %{data: data(inst)})

      assert updated(conn).inventory == [inst]
      assert Enum.any?(publishes(conn), &String.contains?(&1, "我已经没什么可教给你了"))
    end

    test "非雪山、计数低 → 谢谢施主，物品销毁" do
      inst = instance()
      conn = player_conn(inventory: [inst], env: %{})

      conn = GiveEvent.jiumozhi_book_accepted(conn, %{data: data(inst)})

      assert updated(conn).inventory == []
      texts = publishes(conn)
      assert Enum.any?(texts, &String.contains?(&1, "谢谢施主送来的六脉剑谱"))
      counter = Map.get(updated(conn).meta.env, "skybook/tianlong/jiumozhi")
      assert counter in 1..6
    end

    test "雪山派后辈 → 先 +8 并说「原来是我雪山的后辈！」" do
      inst = instance()
      conn = player_conn(inventory: [inst], family: %{name: "雪山派"}, env: %{})

      conn = GiveEvent.jiumozhi_book_accepted(conn, %{data: data(inst)})

      assert updated(conn).inventory == []
      assert Enum.any?(publishes(conn), &String.contains?(&1, "原来是我雪山的后辈"))
      counter = Map.get(updated(conn).meta.env, "skybook/tianlong/jiumozhi")
      assert counter in 9..14
    end

    test "计数已达 10 → 授火焰刀 10 级，物品销毁" do
      inst = instance()
      conn = player_conn(inventory: [inst], env: %{"skybook/tianlong/jiumozhi" => 9})

      conn = GiveEvent.jiumozhi_book_accepted(conn, %{data: data(inst)})

      assert updated(conn).inventory == []
      assert Stats.skill(updated(conn).meta.stats, "huoyan-dao") == 10
      assert Enum.any?(publishes(conn), &String.contains?(&1, "哈哈大笑"))
    end
  end
end
