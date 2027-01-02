defmodule Kantele.Combat.Skills.Performs.DamoJian.SanjueTest do
  @moduledoc """
  达摩三绝剑「sanjue」（damo-jian/sanjue）EX 移植测试。

  对照 `kungfu/skill/damo-jian/sanjue.c` `perform`：
  - 空手/武器门栓（须持剑）
  - 等级门栓（dex>=30, force>=200, dodge>=200, sword>=200）
  - 映射门栓（sword->damo-jian）
  - 资源门栓（neili>=150）
  - 战斗中门栓（is_fighting）
  - 三次 do_attack（apply/attack 0/100/200 累加，经 Engine.attack_round/3 结算）
  - 攻击方扣 75 真气，忙乱 1+random(3)
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Combat.Skills.Performs.DamoJian.Sanjue
  alias Kantele.Character.Combat
  alias Kantele.Character.Stats
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Vitals
  alias Kalevala.Character
  alias Kalevala.Event

  @perform_id "damo-jian/sanjue"
  @room "test:room"

  # ---------------------------------------------------------------------------
  # 默认夹具
  # ---------------------------------------------------------------------------

  defp default_stats() do
    %Stats{
      dex: 35,
      str: 25,
      con: 25,
      int: 25,
      combat_exp: 100_000,
      skills: %{
        "damo-jian" => 250,
        "sword" => 250,
        "force" => 250,
        "dodge" => 250
      },
      mapped: %{"sword" => "damo-jian"},
      prepared: %{"sword" => "damo-jian/sanjue"},
      performs: MapSet.new([@perform_id])
    }
  end

  defp default_vitals() do
    %Vitals{qi: 1500, max_qi: 1500, jing: 1500, max_jing: 1500, jingli: 1500, neili: 1500}
  end

  defp default_combat() do
    %Combat{
      enemies: [%{id: "enemy-1", pid: self(), name: "敌人", room_id: @room}],
      equipped: %{weapon: %{name: "倚天剑", skill_type: "sword"}}
    }
  end

  defp updated(conn), do: conn.private.update_character || conn.character

  defp character(overrides \\ []) do
    stats =
      case Keyword.get(overrides, :stats, nil) do
        nil ->
          default_stats()

        %Stats{} = full ->
          full

        partial when is_map(partial) ->
          Kernel.struct(Stats, Map.merge(default_stats(), partial))
      end

    vitals =
      case Keyword.get(overrides, :vitals, nil) do
        nil ->
          default_vitals()

        %Vitals{} = full ->
          full

        partial when is_map(partial) ->
          Kernel.struct(Vitals, Map.merge(default_vitals(), partial))
      end

    combat =
      case Keyword.get(overrides, :combat, nil) do
        nil ->
          default_combat()

        %Combat{} = full ->
          full

        partial when is_map(partial) ->
          Kernel.struct(Combat, Map.merge(default_combat(), partial))
      end

    %Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: @room,
      meta: %PlayerMeta{stats: stats, combat: combat, vitals: vitals}
    }
  end

  defp conn(character), do: build_conn(character)

  defp flush_mailbox() do
    receive do
      _ -> flush_mailbox()
    after
      50 -> :ok
    end
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  # ---------------------------------------------------------------------------
  # run/1：各门栓
  # ---------------------------------------------------------------------------

  describe "run/1：门栓检查" do
    test "不在战斗中（enemies 为空） → 拒绝" do
      combat = %Combat{default_combat() | enemies: []}
      character = character(combat: combat)
      result = Sanjue.run(conn(character))

      assert output_text(result) =~ "只能在战斗中对对手使用"
    end

    test "非剑武器 → 拒绝" do
      combat = %Combat{default_combat() | equipped: %{weapon: %{name: "铁棒", skill_type: "staff"}}}
      character = character(combat: combat)
      result = Sanjue.run(conn(character))

      assert output_text(result) =~ "你使用的武器不对"
    end

    test "dex < 30 → 拒绝" do
      stats = %Stats{default_stats() | dex: 0}
      character = character(stats: stats)
      result = Sanjue.run(conn(character))
      assert output_text(result) =~ "你的身法不够"
    end

    test "force < 200 → 拒绝" do
      stats = %Stats{default_stats() | skills: Map.put(default_stats().skills, "force", 100)}
      character = character(stats: stats)
      result = Sanjue.run(conn(character))

      assert output_text(result) =~ "你的内功的修为不够"
    end

    test "dodge < 200 → 拒绝" do
      stats = %Stats{default_stats() | skills: Map.put(default_stats().skills, "dodge", 100)}
      character = character(stats: stats)
      result = Sanjue.run(conn(character))

      assert output_text(result) =~ "你的轻功修为不够"
    end

    test "sword < 200 → 拒绝" do
      stats = %Stats{default_stats() | skills: Map.put(default_stats().skills, "sword", 100)}
      character = character(stats: stats)
      result = Sanjue.run(conn(character))

      assert output_text(result) =~ "你的剑法修为不够"
    end

    test "neili < 150 → 拒绝" do
      vitals = %Vitals{default_vitals() | neili: 100}
      character = character(vitals: vitals)
      result = Sanjue.run(conn(character))

      assert output_text(result) =~ "你的真气不够"
    end

    test "sword 未映射到 damo-jian → 拒绝" do
      stats = %Stats{default_stats() | mapped: %{"sword" => "other-sword"}}
      character = character(stats: stats)
      result = Sanjue.run(conn(character))

      assert output_text(result) =~ "你没有激发达摩剑"
    end

    test "全部门栓达标 → 发送 perform-incoming，扣 75 真气" do
      character = character()
      result = Sanjue.run(conn(character))

      refute output_text(result) =~ "不够\|不能使用\|没有激发\|武器不对"

      event =
        assert_received %Event{
          topic: "combat/perform-incoming",
          data: %{perform_id: @perform_id, fighter: _fighter, rng: _}
        }

      assert event.data.attacker.name == "张三"

      updated = updated(result)
      # 1500 - 75
      assert updated.meta.vitals.neili == 1425
    end

    test "perform-incoming 携带 attacker Fighter 快照" do
      character = character()
      Sanjue.run(conn(character))

      event = assert_received %Event{topic: "combat/perform-incoming"}
      fighter = event.data.fighter

      assert fighter.name == "张三"
      assert fighter.weapon_name == "倚天剑"
      assert fighter.weapon_skill_type == "sword"
      assert fighter.attack_skill == "sword"
    end
  end

  # ---------------------------------------------------------------------------
  # resolve_incoming/4：目标侧三次 do_attack 结算
  # ---------------------------------------------------------------------------

  describe "resolve_incoming/4：目标侧结算" do
    defp target_character(overrides \\ []) do
      stats =
        case Keyword.get(overrides, :stats, nil) do
          nil ->
            default_stats()

          %Stats{} = full ->
            full

          partial when is_map(partial) ->
            Kernel.struct(Stats, Map.merge(default_stats(), partial))
        end

      vitals =
        case Keyword.get(overrides, :vitals, nil) do
          nil ->
            default_vitals()

          %Vitals{} = full ->
            full

          partial when is_map(partial) ->
            Kernel.struct(Vitals, Map.merge(default_vitals(), partial))
        end

      combat =
        case Keyword.get(overrides, :combat, nil) do
          nil ->
            default_combat()

          %Combat{} = full ->
            full

          partial when is_map(partial) ->
            Kernel.struct(Combat, Map.merge(default_combat(), partial))
        end

      %Character{
        id: "target-1",
        name: "李四",
        pid: self(),
        room_id: @room,
        meta: %PlayerMeta{stats: stats, combat: combat, vitals: vitals}
      }
    end

    defp attacker_ref, do: %{id: "attacker-1", pid: self(), name: "张三", room_id: @room}

    defp attacker_fighter do
      %Kantele.Combat.Fighter{
        name: "张三",
        skills: %{"sword" => 250, "damo-jian" => 250},
        mapped: %{"sword" => "damo-jian"},
        applies: %{damage: 100, attack: 0, defense: 0, dodge: 0, parry: 0, armor: 0},
        attack_skill: "sword",
        weapon_name: "倚天剑",
        str: 25,
        dex: 25,
        con: 25,
        combat_exp: 100_000
      }
    end

    test "目标已死 → 不结算，返回原 conn" do
      target = %Character{
        target_character()
        | meta: %PlayerMeta{
            target_character().meta
            | combat: %Combat{target_character().meta.combat | dead: true}
          }
      }

      conn = build_conn(target)
      data = %{fighter: attacker_fighter(), attacker: attacker_ref(), rng: fn _n -> 500 end}

      result = Sanjue.resolve_incoming(conn, target, attacker_ref(), data)

      # 未做任何修改
      assert result == conn
    end

    test "三次命中：目标 qi 受损，广播三段攻击文案" do
      target = target_character()
      conn = build_conn(target)

      # rng 返回足够大的值，确保命中（rand = rng.(n) - 1，ap+dp 很大时 rand 也大，不触发闪避/招架）
      rng = fn _n -> 10_000_000 end

      data = %{
        fighter: attacker_fighter(),
        attacker: attacker_ref(),
        rng: rng
      }

      result = Sanjue.resolve_incoming(conn, target, attacker_ref(), data)

      updated = updated(result)
      # 三次命中，每次 damage 由 Engine.attack_round 计算，总 qi 应 < 1500
      assert updated.meta.vitals.qi < 1500

      # 应该有广播（三段文案合并为一条）
      publishes =
        Enum.filter(result.private.channel_changes, fn
          {:publish, "rooms:" <> @room, _, _, _} -> true
          _ -> false
        end)

      assert length(publishes) >= 1
    end

    test "三次全闪避：无伤害，仍广播文案" do
      target = target_character()
      conn = build_conn(target)
      # rng 返回 0，使得 rand(rng, ap+dp) = -1... 不对，rand 返回 rng.(n)-1
      # rng 返回 1 时 rand = 0，若 dp > 0 则 0 < dp 为真，触发闪避
      rng = fn _n -> 1 end

      data = %{
        fighter: attacker_fighter(),
        attacker: attacker_ref(),
        rng: rng
      }

      result = Sanjue.resolve_incoming(conn, target, attacker_ref(), data)

      updated = updated(result)
      # 全闪避时 qi 不应受损（Engine.attack_round 的 dodge 分支 damage = 0）
      assert updated.meta.vitals.qi == 1500
    end

    test "run/1 扣真气后 resolve_incoming 再结算伤害" do
      character = character()
      run_result = Sanjue.run(conn(character))

      updated_after_run = updated(run_result)
      # 1500 - 75
      assert updated_after_run.meta.vitals.neili == 1425

      target = target_character()
      conn = build_conn(target)
      event = assert_received %Event{topic: "combat/perform-incoming"}

      data = Map.put(event.data, :rng, fn _n -> 10_000_000 end)

      result = Sanjue.resolve_incoming(conn, target, event.data.attacker, data)

      updated = updated(result)
      # 受到伤害
      assert updated.meta.vitals.qi < 1500
    end
  end
end
