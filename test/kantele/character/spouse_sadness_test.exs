defmodule Kantele.Character.SpouseSadnessTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kalevala.Character
  alias Kalevala.Event
  alias Kantele.Character.Combat
  alias Kantele.Character.EngageEvent
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.SpouseSadness
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  defp player(opts \\ []) do
    vitals = %Vitals{
      jing: 2000,
      jingli: 2000,
      neili: 9000,
      max_neili: 10000,
      max_jingli: 2000,
      qi: 5000,
      max_qi: 5000
    }

    stats = %Stats{
      str: 20,
      dex: 20,
      con: 20,
      int: 20,
      skills: %{},
      combat_exp: Keyword.get(opts, :combat_exp, 970_000)
    }

    %Character{
      id: Keyword.get(opts, :id, "player:victim"),
      name: Keyword.get(opts, :name, "小龙女"),
      pid: self(),
      room_id: "test:room",
      inventory: [],
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Combat.new(),
        env: Keyword.get(opts, :env, %{:"couple/id" => "player:spouse", :gender => "女性"}),
        spouse: Keyword.get(opts, :spouse, nil)
      }
    }
  end

  defp killer(opts \\ []) do
    %{
      id: Keyword.get(opts, :id, "player:killer"),
      pid: self(),
      name: Keyword.get(opts, :name, "慕容复"),
      room_id: "test:room"
    }
  end

  defp spouse(opts \\ []) do
    %{
      id: Keyword.get(opts, :id, "player:spouse"),
      pid: self(),
      name: Keyword.get(opts, :name, "杨过"),
      room_id: "test:room"
    }
  end

  defp notify(victim, killer, spouse \\ spouse()) do
    SpouseSadness.notify_death(victim, killer, fn id ->
      if id == spouse.id, do: spouse, else: nil
    end)
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  describe "notify_death/3 LPC 门序" do
    test "女性、经验达标、配偶在线且凶手不是配偶 → 投递事件" do
      assert :notified == notify(player(), killer(name: "李莫愁"))

      assert_receive %Event{
        topic: "engage/spouse-death",
        data: %{killer_name: "李莫愁"}
      }
    end

    test "couple/id 从 S3 meta.spouse 兜底" do
      victim = player(env: %{:gender => "女性"}, spouse: %{id: "player:spouse", name: "杨过"})

      assert :notified == notify(victim, killer())
      assert_receive %Event{topic: "engage/spouse-death"}
    end

    test "字符串 env key 同样可读" do
      victim = player(env: %{"couple/id" => "player:spouse", "gender" => "女性"})

      assert :notified == notify(victim, killer())
      assert_receive %Event{topic: "engage/spouse-death"}
    end

    test "男性 / 经验不足 / 配偶离线 / 配偶即凶手 / NPC 凶手 / NPC 死者全部跳过" do
      refute :notified ==
               notify(player(env: %{:"couple/id" => "player:spouse", :gender => "男性"}), killer())

      refute :notified == notify(player(combat_exp: 969_999), killer())
      refute :notified == notify(player(), killer(), spouse(id: "player:offline"))
      refute :notified == notify(player(), killer(id: "player:spouse"))

      npc = %{id: "npc:li", pid: self(), name: "李莫愁", room_id: "test:room"}
      refute :notified == notify(player(), npc)

      npc_victim = %Character{id: "npc:yang", name: "杨过", pid: self(), room_id: "test:room"}
      refute :notified == notify(npc_victim, killer())

      refute_receive %Event{topic: "engage/spouse-death"}
    end
  end

  describe "engage/spouse-death 配偶侧落地" do
    test "static/sadly +1 并私发逐字哀伤文案" do
      conn = build_conn(player(id: "player:spouse", env: %{:foo => 1}))

      conn = EngageEvent.spouse_death(conn, %{data: %{killer_name: "李莫愁"}})

      assert output_text(conn) =~
               "你的妻子死在了李莫愁的手下，你感到了一阵深深的哀伤。"

      updated = conn.private.update_character
      assert updated.meta.env[:"static/sadly"] == 1
      assert updated.meta.env[:foo] == 1
    end

    test "已有字符串 static/sadly 时原地自增" do
      conn = build_conn(player(id: "player:spouse", env: %{"static/sadly" => 2}))

      conn = EngageEvent.spouse_death(conn, %{data: %{killer_name: "欧阳锋"}})

      updated = conn.private.update_character
      assert updated.meta.env["static/sadly"] == 3
      refute Map.has_key?(updated.meta.env, :"static/sadly")
    end
  end
end
