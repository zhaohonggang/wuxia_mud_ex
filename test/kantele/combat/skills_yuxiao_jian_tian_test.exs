defmodule Kantele.Combat.SkillsYuxiaoJianTianTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Skills.Performs.YuxiaoJian.Tian

  @room "yuxiao:test"

  defp character(opts) do
    stat_keys = [:skills, :mapped, :performs, :prepared, :combat_exp, :str, :dex]
    stats = struct(Stats.new(), Keyword.take(opts, stat_keys))

    vitals = %{
      Vitals.new()
      | neili: Keyword.get(opts, :neili, 5000),
        max_neili: Keyword.get(opts, :max_neili, 10_000),
        qi: Keyword.get(opts, :qi, 100_000),
        max_qi: Keyword.get(opts, :max_qi, 100_000),
        jing: 2000,
        max_jing: 2000
    }

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: self(),
      room_id: @room,
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Keyword.get(opts, :combat, Combat.new())
      }
    }
  end

  defp enemy(opts \\ []) do
    character(
      Keyword.merge(
        [
          id: "mob-1",
          name: "对手",
          skills: %{"force" => Keyword.get(opts, :force, 0)},
          neili: Keyword.get(opts, :neili, 5000),
          combat: Keyword.get(opts, :combat, Combat.new())
        ],
        opts
      )
    )
  end

  defp attacker(opts \\ []) do
    %{
      id: Keyword.get(opts, :id, "player-1"),
      pid: self(),
      name: Keyword.get(opts, :name, "张三"),
      room_id: @room
    }
  end

  defp sword_combat(target, skill_type \\ "sword") do
    %{
      Combat.new()
      | enemies: [target],
        equipped: %{weapon: %{name: "长剑", skill_type: skill_type}}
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

  describe "yuxiao-jian/tian 天外清音" do
    test "未学此招时拒绝施展" do
      target = enemy()

      character =
        character(
          skills: %{"yuxiao-jian" => 180, "sword" => 200, "bibo-shengong" => 180, "force" => 200},
          mapped: %{"sword" => "yuxiao-jian"},
          performs: MapSet.new([]),
          neili: 5000,
          combat: sword_combat(target)
        )

      conn = Tian.run(build_conn(character))

      assert output_text(conn) =~ "没有这种功能"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "非战斗中对手时拒绝施展" do
      character =
        character(
          skills: %{"yuxiao-jian" => 180, "sword" => 200, "bibo-shengong" => 180, "force" => 200},
          mapped: %{"sword" => "yuxiao-jian"},
          performs: MapSet.new(["yuxiao-jian/tian"]),
          neili: 5000,
          combat: %{Combat.new() | enemies: []}
        )

      conn = Tian.run(build_conn(character))

      assert output_text(conn) =~ "只能对战斗中的对手使用"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "兵器不是 sword 时拒绝施展" do
      target = enemy()

      character =
        character(
          skills: %{"yuxiao-jian" => 180, "sword" => 200, "bibo-shengong" => 180, "force" => 200},
          mapped: %{"sword" => "yuxiao-jian"},
          performs: MapSet.new(["yuxiao-jian/tian"]),
          neili: 5000,
          combat: sword_combat(target, "blade")
        )

      conn = Tian.run(build_conn(character))

      assert output_text(conn) =~ "武器不对"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "未激发玉箫剑法时拒绝施展" do
      target = enemy()

      character =
        character(
          skills: %{"yuxiao-jian" => 180, "sword" => 200, "bibo-shengong" => 180, "force" => 200},
          mapped: %{"sword" => "taiji-jian"},
          performs: MapSet.new(["yuxiao-jian/tian"]),
          neili: 5000,
          combat: sword_combat(target)
        )

      conn = Tian.run(build_conn(character))

      assert output_text(conn) =~ "没有激发玉箫剑法"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "玉箫剑法低于 120 时拒绝施展" do
      target = enemy()

      character =
        character(
          skills: %{"yuxiao-jian" => 100, "sword" => 200, "bibo-shengong" => 180, "force" => 200},
          mapped: %{"sword" => "yuxiao-jian"},
          performs: MapSet.new(["yuxiao-jian/tian"]),
          neili: 5000,
          combat: sword_combat(target)
        )

      conn = Tian.run(build_conn(character))

      assert output_text(conn) =~ "玉箫剑法等级不够"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "碧波神功低于 120 时拒绝施展" do
      target = enemy()

      character =
        character(
          skills: %{"yuxiao-jian" => 180, "sword" => 200, "bibo-shengong" => 100, "force" => 200},
          mapped: %{"sword" => "yuxiao-jian"},
          performs: MapSet.new(["yuxiao-jian/tian"]),
          neili: 5000,
          combat: sword_combat(target)
        )

      conn = Tian.run(build_conn(character))

      assert output_text(conn) =~ "碧波神功修为不够"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "真气低于 1000 时拒绝施展" do
      target = enemy()

      character =
        character(
          skills: %{"yuxiao-jian" => 180, "sword" => 200, "bibo-shengong" => 180, "force" => 200},
          mapped: %{"sword" => "yuxiao-jian"},
          performs: MapSet.new(["yuxiao-jian/tian"]),
          neili: 500,
          combat: sword_combat(target)
        )

      conn = Tian.run(build_conn(character))

      assert output_text(conn) =~ "真气不足"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "目标已死亡时拒绝施展" do
      target = enemy(combat: %{Combat.new() | dead: true})

      character =
        character(
          skills: %{"yuxiao-jian" => 180, "sword" => 200, "bibo-shengong" => 180, "force" => 200},
          mapped: %{"sword" => "yuxiao-jian"},
          performs: MapSet.new(["yuxiao-jian/tian"]),
          neili: 5000,
          combat: sword_combat(target)
        )

      conn = Tian.run(build_conn(character))

      assert output_text(conn) =~ "用不着这么费力"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "起手广播带武器名并发送 perform-incoming" do
      target = enemy()

      character =
        character(
          skills: %{"yuxiao-jian" => 180, "sword" => 200, "bibo-shengong" => 180, "force" => 200},
          mapped: %{"sword" => "yuxiao-jian"},
          performs: MapSet.new(["yuxiao-jian/tian"]),
          neili: 5000,
          combat: sword_combat(target)
        )

      conn = Tian.run(build_conn(character))

      assert published_text(conn) =~ "剑发琴音"
      assert published_text(conn) =~ "长剑"
      assert_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "命中：扣目标 qi，攻击方回执 120 / 忙乱 1" do
      target = enemy(force: 100, qi: 1000)

      conn =
        Tian.resolve_incoming(
          build_conn(target),
          target,
          attacker(),
          %{
            ap: 500,
            # sword 500 + bibo-shengong 200
            qi_wound: 700,
            rng: fn _ -> 1 end
          }
        )

      assert published_text(conn) =~ "针扎一般"

      updated = conn.private.update_character
      # 1000 - (700/2 + 0)
      assert updated.meta.vitals.qi == 650

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 120, busy: 1}
      }
    end

    test "落空：不扣目标 qi，攻击方回执 50 / 忙乱 2" do
      target = enemy(force: 100, qi: 1000)

      conn =
        Tian.resolve_incoming(
          build_conn(target),
          target,
          attacker(),
          %{
            ap: 100,
            qi_wound: 200,
            rng: fn _ -> 1 end
          }
        )

      assert published_text(conn) =~ "撇在一边"
      assert target.meta.vitals.qi == 1000

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 50, busy: 2}
      }
    end

    test "目标已死亡时 resolve_incoming 不结算" do
      target = enemy(combat: %{Combat.new() | dead: true}, qi: 1000)

      conn =
        Tian.resolve_incoming(
          build_conn(target),
          target,
          attacker(),
          %{
            ap: 500,
            qi_wound: 700,
            rng: fn _ -> 1 end
          }
        )

      assert published_text(conn) == ""
      assert target.meta.vitals.qi == 1000
      refute_receive %Kalevala.Event{topic: "combat/perform-feedback"}
    end
  end
end
