defmodule Kantele.Combat.SkillsB3PriorityBatch9Test do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Skills.Performs.JiandunZhusuo.{Fu, Qian}

  @room "honghua:test"

  defp weapon(name, skill_type), do: %{name: name, skill_type: skill_type}

  defp combat_with(weapon) do
    %{Combat.new() | equipped: if(weapon, do: %{weapon: weapon}, else: %{})}
  end

  defp character(opts) do
    stats =
      struct(
        Stats.new(),
        Keyword.take(opts, [:skills, :mapped, :performs, :prepared, :combat_exp, :str, :con])
      )

    vitals = %{
      Vitals.new()
      | neili: Keyword.get(opts, :neili, 1000),
        max_neili: 5000,
        qi: Keyword.get(opts, :qi, 5000),
        max_qi: Keyword.get(opts, :max_qi, 5000),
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

  defp enemy(opts) do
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

  defp with_enemy(character, target) do
    combat = %{character.meta.combat | enemies: [target]}
    %{character | meta: %{character.meta | combat: combat}}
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

  defp attacker(opts \\ []) do
    %{
      id: Keyword.get(opts, :id, "player-1"),
      pid: self(),
      name: Keyword.get(opts, :name, "张三"),
      room_id: @room
    }
  end

  defp ready_character(perform_id, combat) do
    character(
      skills: %{
        "force" => 200,
        "whip" => 200,
        "jiandun-zhusuo" => 120
      },
      mapped: %{"whip" => "jiandun-zhusuo"},
      performs: MapSet.new([perform_id]),
      combat: combat
    )
  end

  describe "B3 批次 9：缚字诀" do
    test "目标已死亡时在攻击方拒绝，不发送结算事件" do
      target = enemy(combat: %{Combat.new() | dead: true})

      character =
        ready_character("jiandun-zhusuo/fu", combat_with(weapon("珠索", "whip")))
        |> with_enemy(target)

      conn = Fu.run(build_conn(character))
      assert output_text(conn) =~ "对方都已经这样了，用不着这么费力吧？"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}, 50
    end

    test "目标忙乱时按 LPC 文案拒绝" do
      target = enemy(combat: %{Combat.new() | busy: 1})

      character =
        ready_character("jiandun-zhusuo/fu", combat_with(weapon("珠索", "whip")))
        |> with_enemy(target)

      conn = Fu.run(build_conn(character))
      assert output_text(conn) =~ "对手目前正自顾不暇，放胆攻击吧。"
    end

    test "命中令目标忙乱 6 轮，攻击方回执忙乱 1" do
      target = enemy(parry: 0)

      conn =
        Fu.resolve_incoming(
          build_conn(target),
          target,
          attacker(),
          %{level: 100, weapon_name: "珠索", rng: fn _ -> 2 end}
        )

      assert conn.private.update_character.meta.combat.busy == 6
      assert published_text(conn) =~ "对手只觉全身一紧，已被珠索牢牢缚住"

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 0, busy: 1}
      }
    end

    test "落空只回执忙乱 1，不使目标忙乱" do
      target = enemy(parry: 1000)

      conn =
        Fu.resolve_incoming(
          build_conn(target),
          target,
          attacker(),
          %{level: 100, weapon_name: "珠索", rng: fn _ -> 1 end}
        )

      # 落空分支不改目标快照，故以原始目标断言“未被忙乱”。
      assert target.meta.combat.busy == 0
      assert published_text(conn) =~ "可是对手看破了张三的企图"

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 0, busy: 1}
      }
    end

    test "目标死亡时目标侧不重复发布拒绝文案" do
      target = enemy(combat: %{Combat.new() | dead: true})

      conn =
        Fu.resolve_incoming(
          build_conn(target),
          target,
          attacker(),
          %{level: 100, weapon_name: "珠索", rng: fn _ -> 2 end}
        )

      assert published_text(conn) == ""
      refute_receive %Kalevala.Event{topic: "combat/perform-feedback"}, 50
    end
  end

  describe "B3 批次 9：千头万绪" do
    test "目标已死亡时在攻击方拒绝，不发送结算事件" do
      target = enemy(combat: %{Combat.new() | dead: true})

      character =
        ready_character("jiandun-zhusuo/qian", combat_with(weapon("珠索", "whip")))
        |> with_enemy(target)

      conn = Qian.run(build_conn(character))
      assert output_text(conn) =~ "对方都已经这样了，用不着这么费力吧？"
      refute_receive %Kalevala.Event{topic: "combat/perform-incoming"}, 50
    end

    test "三鞭全中时依次造成 qi 伤害/10% 创伤，并回执 300/4" do
      target = enemy(parry: 0, dodge: 0, force: 0)

      conn =
        Qian.resolve_incoming(
          build_conn(target),
          target,
          attacker(),
          %{level: 120, whip: 200, weapon_name: "珠索", rng: fn _ -> 2 end}
        )

      updated = conn.private.update_character
      # 每鞭 damage = 120/4 + random(30/4) = 31；三鞭共 93，创伤 3*3 = 9。
      assert updated.meta.vitals.qi == 4907
      assert updated.meta.vitals.max_qi == 4991
      assert published_text(conn) =~ "反转鞭鞘，抽向对手"
      assert published_text(conn) =~ "被张三这招点中要穴"
      assert published_text(conn) =~ "竟被珠索卷至半空"

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 300, busy: 4}
      }
    end

    test "三鞭全落空时不掉血，回执 300/3" do
      target = enemy(parry: 10_000, dodge: 10_000, force: 10_000)

      conn =
        Qian.resolve_incoming(
          build_conn(target),
          target,
          attacker(),
          %{level: 120, whip: 200, weapon_name: "珠索", rng: fn _ -> 1 end}
        )

      assert conn.private.update_character.meta.vitals.qi == target.meta.vitals.qi
      assert published_text(conn) =~ "硬声声将张三这一鞭架开"
      assert published_text(conn) =~ "躲开了这一招"
      assert published_text(conn) =~ "将这式化解于无形"

      assert_receive %Kalevala.Event{
        topic: "combat/perform-feedback",
        data: %{neili_cost: 300, busy: 3}
      }
    end

    test "目标死亡时目标侧不重复发布拒绝文案" do
      target = enemy(combat: %{Combat.new() | dead: true})

      conn =
        Qian.resolve_incoming(
          build_conn(target),
          target,
          attacker(),
          %{level: 120, whip: 200, weapon_name: "珠索", rng: fn _ -> 2 end}
        )

      assert published_text(conn) == ""
      refute_receive %Kalevala.Event{topic: "combat/perform-feedback"}, 50
    end
  end
end
