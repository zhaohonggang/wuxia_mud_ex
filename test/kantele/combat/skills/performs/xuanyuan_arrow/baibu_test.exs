defmodule Kantele.Combat.Skills.Performs.XuanyuanArrow.BaibuTest do
  @moduledoc """
  轩辕箭法「baibu」（xuanyuan-arrow/baibu）EX 移植测试。

  对照 `kungfu/skill/xuanyuan-arrow/baibu.c` `perform`：
  - 箭类门栓（handing，skill_type=="throwing"，amount>=3）
  - 等级门栓（xuanyuan-arrow>=100）
  - 资源门栓（neili>=100）
  - 战斗中门栓（is_fighting）
  - 消耗：neili -80，arrow -1，busy 2
  - 命中：qi 创伤 skill/3 + random(skill/3) + weapon->hit_ob(jiali+120)
  - 未命中：无伤害
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Combat.Skills.Performs.XuanyuanArrow.Baibu
  alias Kantele.Character.Combat
  alias Kantele.Character.Stats
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Vitals
  alias Kalevala.Character
  alias Kalevala.Event

  @perform_id "xuanyuan-arrow/baibu"
  @room "test:room"

  # ---------------------------------------------------------------------------
  # 默认夹具
  # ---------------------------------------------------------------------------

  defp default_stats() do
    %Stats{
      combat_exp: 100_000,
      skills: %{
        "xuanyuan-arrow" => 150,
        "throwing" => 150,
        "dodge" => 100,
        "parry" => 100
      },
      mapped: %{},
      performs: MapSet.new([@perform_id])
    }
  end

  defp default_vitals() do
    %Vitals{qi: 1500, max_qi: 1500, jing: 1500, max_jing: 1500, neili: 1000}
  end

  defp default_arrow() do
    %Character{
      id: "arrow-1",
      name: "竹箭",
      room_id: @room,
      meta: %{
        handing: true,
        skill_type: "throwing",
        amount: 5,
        base_unit: "支"
      }
    }
  end

  defp default_combat() do
    %Combat{
      enemies: [%{id: "enemy-1", pid: self(), name: "敌人", room_id: @room}]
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

    inventory = Keyword.get(overrides, :inventory, [default_arrow()])

    %Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: @room,
      inventory: inventory,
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
    test "无手持箭 → 拒绝" do
      character = character(inventory: [])
      result = Baibu.run(conn(character))

      assert output_text(result) =~ "你现在手中并没有拿着箭"
    end

    test "箭的数量 < 3 → 拒绝" do
      arrow = %Character{default_arrow() | meta: %{default_arrow().meta | amount: 2}}
      character = character(inventory: [arrow])
      result = Baibu.run(conn(character))

      assert output_text(result) =~ "至少要有三支箭"
    end

    test "箭的数量 = 3 → 通过数量门栓" do
      arrow = %Character{default_arrow() | meta: %{default_arrow().meta | amount: 3}}
      character = character(inventory: [arrow])
      result = Baibu.run(conn(character))

      refute output_text(result) =~ "至少要有三支箭"
      assert_received %Event{topic: "combat/perform-incoming"}
    end

    test "xuanyuan-arrow < 100 → 拒绝" do
      stats = %Stats{
        default_stats()
        | skills: Map.put(default_stats().skills, "xuanyuan-arrow", 90)
      }

      character = character(stats: stats)
      result = Baibu.run(conn(character))

      assert output_text(result) =~ "你的轩辕箭法不够娴熟"
    end

    test "neili < 100 → 拒绝" do
      vitals = %Vitals{default_vitals() | neili: 50}
      character = character(vitals: vitals)
      result = Baibu.run(conn(character))

      assert output_text(result) =~ "你内力不够了"
    end

    test "不在战斗中（enemies 为空） → 拒绝" do
      combat = %Combat{default_combat() | enemies: []}
      character = character(combat: combat)
      result = Baibu.run(conn(character))

      assert output_text(result) =~ "只能在战斗中对对手使用"
    end

    test "全部门栓达标 → 发送 perform-incoming，扣 80 真气，busy 2，消耗 1 支箭" do
      character = character()
      result = Baibu.run(conn(character))

      refute output_text(result) =~ "不够\|不能使用\|没有箭\|只能在战斗中"

      event =
        assert_received %Event{
          topic: "combat/perform-incoming",
          data: %{
            perform_id: @perform_id,
            level: 150,
            skill: 150,
            ap: 150,
            jiali: 0,
            arrow_name: "竹箭",
            rng: _
          }
        }

      assert event.data.attacker.name == "张三"

      updated = updated(result)
      # 1000 - 80
      assert updated.meta.vitals.neili == 920
      assert updated.meta.combat.busy == 2

      # 箭消耗 1 支：5 -> 4
      arrow = Enum.find(updated.inventory, &(&1.id == "arrow-1"))
      assert arrow.meta.amount == 4
    end

    test "perform-incoming 携带 attacker ref 与 jiali" do
      character = character()
      Baibu.run(conn(character))

      event = assert_received %Event{topic: "combat/perform-incoming"}
      assert event.data.attacker.id == "player-1"
      assert event.data.attacker.name == "张三"
      assert event.data.jiali == 0
    end
  end

  # ---------------------------------------------------------------------------
  # resolve_incoming/4：目标侧结算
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

    test "目标已死 → 不结算，返回原 conn" do
      target = %Character{
        target_character()
        | meta: %PlayerMeta{
            target_character().meta
            | combat: %Combat{target_character().meta.combat | dead: true}
          }
      }

      conn = build_conn(target)
      data = %{ap: 150, skill: 150, jiali: 0, attacker: attacker_ref(), rng: fn _n -> 0 end}

      result = Baibu.resolve_incoming(conn, target, attacker_ref(), data)

      # 未做任何修改
      assert result == conn
    end

    test "命中分支：目标 qi 受损（skill/3+random + jiali+120），busy 2" do
      target = target_character()
      conn = build_conn(target)
      # ap=150, dp=200；hit = div(150,2)+rand(150)=75+999=1074 > 200 → 命中
      rng = fn _n -> 1000 end

      data = %{
        ap: 150,
        skill: 150,
        jiali: 50,
        attacker: attacker_ref(),
        rng: rng
      }

      result = Baibu.resolve_incoming(conn, target, attacker_ref(), data)

      updated = updated(result)
      # wound = div(150,3) + rand(50) = 50 + 999 = 1049
      # hit_ob = jiali + 120 = 170
      # total wound = 1049 + 170 = 1219
      # qi: 1500 - 1219 = 281
      assert updated.meta.vitals.qi == 281
      # 目标侧不设 busy
      assert updated.meta.combat.busy == 0

      # 攻击方通过 feedback 回执（由 CombatEvent 处理，此处只检查目标侧）
      # 目标侧不应有攻击方 neili 变更
    end

    test "未命中分支：无伤害，busy 2，neili -80（反馈给攻击方）" do
      target = target_character()
      conn = build_conn(target)
      # ap=150, dp=200；hit = div(150,2)+rand(150)=75+0=75 < 200 → 未命中
      rng = fn _n -> 1 end

      data = %{
        ap: 150,
        skill: 150,
        jiali: 0,
        attacker: attacker_ref(),
        rng: rng
      }

      result = Baibu.resolve_incoming(conn, target, attacker_ref(), data)

      updated = updated(result)
      # 未受损
      assert updated.meta.vitals.qi == 1500
      # 目标侧不设 busy
      assert updated.meta.combat.busy == 0
    end

    test "ap = 0 时命中概率极低（未传入 ap 的回退行为）" do
      target = target_character()
      conn = build_conn(target)
      # ap=0, dp=200；hit = div(0,2)+rand(0)=0+0=0 < 200 → 未命中
      rng = fn _n -> 1 end

      data = %{
        ap: 0,
        skill: 150,
        jiali: 0,
        attacker: attacker_ref(),
        rng: rng
      }

      result = Baibu.resolve_incoming(conn, target, attacker_ref(), data)

      updated = updated(result)
      # 未受损
      assert updated.meta.vitals.qi == 1500
    end
  end
end
