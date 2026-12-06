defmodule Kantele.Combat.SkillsB3PriorityBatch11Test do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Skills.Performs.DulongShenzhua.{Bao, Ju}
  alias Kantele.Combat.Skills.Performs.XuanmingZhang.{Lang, Xing}

  @room "xuanming:test"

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
          skills: %{
            "parry" => Keyword.get(opts, :parry, 0),
            "dodge" => Keyword.get(opts, :dodge, 0),
            "force" => Keyword.get(opts, :force, 0)
          },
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

  defp seq_rng(values) do
    {:ok, pid} = Agent.start_link(fn -> values end)

    fn n ->
      value =
        Agent.get_and_update(pid, fn
          [head | tail] -> {head, tail}
          [] -> {1, []}
        end)

      max(min(value, n), 1)
    end
  end

  describe "B3 批次 11：dulong-shenzhua/bao 蛟龙抱" do
    test "副手有兵器时拒绝施展" do
      target = enemy()
      combat = %{Combat.new() | enemies: [target], equipped: %{"secondary_weapon" => %{}}}

      character =
        character(
          skills: %{"dulong-shenzhua" => 120, "claw" => 120, "dodge" => 160},
          mapped: %{"claw" => "dulong-shenzhua"},
          prepared: %{"claw" => "dulong-shenzhua"},
          performs: MapSet.new(["dulong-shenzhua/bao"]),
          combat: combat
        )

      conn = Bao.run(build_conn(character))

      assert output_text(conn) =~ "只能空手施展"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "命中：目标忙乱 ap/36+1，攻击方回执 160 真气 / 忙乱 1" do
      target = enemy()

      conn =
        Bao.resolve_incoming(build_conn(target), target, attacker(), %{
          ap: 100,
          rng: fn _ -> 100 end
        })

      assert published_text(conn) =~ "蛟龙抱"
      assert published_text(conn) =~ "心神惧裂"

      updated = conn.private.update_character
      assert updated.meta.combat.busy == 3

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 160, busy: 1}
      }
    end

    test "落空：攻击方回执 60 真气 / 忙乱 2，目标不忙乱" do
      target = enemy()

      conn =
        Bao.resolve_incoming(build_conn(target), target, attacker(), %{
          ap: 100,
          rng: fn _ -> 1 end
        })

      assert published_text(conn) =~ "大胆反攻"
      assert target.meta.combat.busy == 0

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 60, busy: 2}
      }
    end
  end

  describe "B3 批次 11：dulong-shenzhua/ju 真龙聚" do
    test "命中：ap + random(ap/2) 伤害与 65% 创伤，回执 220 / 忙乱 3" do
      target = enemy()

      conn =
        Ju.resolve_incoming(build_conn(target), target, attacker(), %{
          ap: 200,
          rng: seq_rng([1, 50])
        })

      assert published_text(conn) =~ "真龙聚"
      assert published_text(conn) =~ "抓出十条血痕"

      updated = conn.private.update_character
      assert updated.meta.vitals.qi == 99_751
      assert updated.meta.vitals.max_qi == 99_839

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 220, busy: 3}
      }
    end

    test "落空：目标招架化解，回执 100 / 忙乱 4" do
      target = enemy(parry: 200, force: 0)

      conn =
        Ju.resolve_incoming(build_conn(target), target, attacker(), %{
          ap: 200,
          rng: fn _ -> 1 end
        })

      assert published_text(conn) =~ "奋力招架"

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 100, busy: 4}
      }
    end
  end

  describe "B3 批次 11：xuanming-zhang/lang 惊涛骇浪" do
    test "门序：最大内力不足先于激发/准备门拒绝" do
      target = enemy()
      combat = %{Combat.new() | enemies: [target]}

      character =
        character(
          skills: %{
            "xuanming-shengong" => 200,
            "xuanming-zhang" => 200,
            "strike" => 200,
            "force" => 200,
            "dodge" => 200
          },
          max_neili: 1000,
          neili: 5000,
          performs: MapSet.new(["xuanming-zhang/lang"]),
          combat: combat
        )

      conn = Lang.run(build_conn(character))

      assert output_text(conn) =~ "内力修为不足"
      refute output_text(conn) =~ "没有激发玄冥神功"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "副手有兵器时拒绝施展" do
      target = enemy()
      combat = %{Combat.new() | enemies: [target], equipped: %{"secondary_weapon" => %{}}}

      character =
        character(
          skills: %{
            "xuanming-shengong" => 200,
            "xuanming-zhang" => 200,
            "strike" => 200,
            "force" => 200
          },
          max_neili: 5000,
          neili: 5000,
          mapped: %{"force" => "xuanming-shengong"},
          prepared: %{"strike" => "xuanming-zhang"},
          performs: MapSet.new(["xuanming-zhang/lang"]),
          combat: combat
        )

      conn = Lang.run(build_conn(character))

      assert output_text(conn) =~ "只能空手施展"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "两掌：命中回执忙乱只发一次，第二掌 busy 0，并落寒毒" do
      target = enemy()

      conn =
        Lang.resolve_incoming(build_conn(target), target, attacker(), %{
          ap: 100,
          lvl: 400,
          jiali: 10,
          rng: seq_rng([1, 1, 1, 1])
        })

      assert published_text(conn) =~ "右掌向内一转"
      assert published_text(conn) =~ "左掌紧跟而出"

      updated = conn.private.update_character
      assert updated.meta.vitals.qi == 99_800
      assert updated.meta.vitals.max_qi == 99_870

      assert conn.session["conditions"]["xuanming_poison"]["level"] == 37

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 150, busy: 4}
      }

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 200, busy: 0}
      }
    end
  end

  describe "B3 批次 11：xuanming-zhang/xing 玄冥双行" do
    test "门序：最大内力不足先于激发/准备门拒绝" do
      target = enemy()
      combat = %{Combat.new() | enemies: [target]}

      character =
        character(
          skills: %{
            "xuanming-shengong" => 240,
            "xuanming-zhang" => 240,
            "strike" => 240,
            "force" => 240,
            "dodge" => 240
          },
          max_neili: 1000,
          neili: 5000,
          performs: MapSet.new(["xuanming-zhang/xing"]),
          combat: combat
        )

      conn = Xing.run(build_conn(character))

      assert output_text(conn) =~ "内力修为不足"
      refute output_text(conn) =~ "没有激发玄冥神功"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}
    end

    test "AP 按 combat_exp 等级与最多五个 strike 技能加成" do
      target = enemy()
      combat = %{Combat.new() | enemies: [target]}

      character =
        character(
          skills: %{
            "xuanming-shengong" => 240,
            "xuanming-zhang" => 300,
            "bagua-zhang" => 200,
            "strike" => 100,
            "force" => 300
          },
          max_neili: 5000,
          neili: 5000,
          mapped: %{"force" => "xuanming-shengong"},
          prepared: %{"strike" => "xuanming-zhang"},
          performs: MapSet.new(["xuanming-zhang/xing"]),
          combat: combat
        )

      Xing.run(build_conn(character))

      assert_receive %Kalevala.Event{
        topic: "combat/perform-incoming",
        data: %{ap: 850}
      }
    end

    test "两掌：第一掌 60% 创伤、第二掌 80% 创伤，回执忙乱只发一次" do
      target = enemy()

      conn =
        Xing.resolve_incoming(build_conn(target), target, attacker(), %{
          ap: 100,
          lvl: 400,
          jiali: 10,
          rng: seq_rng([1, 1, 1, 1])
        })

      assert published_text(conn) =~ "右掌向内一转"
      assert published_text(conn) =~ "左掌紧跟而出"

      updated = conn.private.update_character
      assert updated.meta.vitals.qi == 99_890
      assert updated.meta.vitals.max_qi == 99_922

      assert conn.session["conditions"]["xuanming_poison"]["level"] > 0

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 200, busy: 4}
      }

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 300, busy: 0}
      }
    end

    test "目标已死亡时不再结算" do
      target = enemy(combat: %{Combat.new() | dead: true})

      conn =
        Xing.resolve_incoming(build_conn(target), target, attacker(), %{
          ap: 100,
          lvl: 400,
          jiali: 10,
          rng: fn _ -> 1 end
        })

      assert published_text(conn) == ""
      refute_receive %Kalevala.Event{topic: "combat/perform-feedback"}
    end
  end
end
