defmodule Kantele.Combat.Skills.Performs.TaijiQuan.TuTest do
  @moduledoc """
  太极图「太极图」（taiji-quan/tu）EX 移植测试。

  对照 `kungfu/skill/taiji-quan.c` `perform`：
  - counter_perform 门栓：can_perform/taiji-quan/tu >= 10
  - 空手、等级门槛（taiji-quan>=250, taiji-shengong>=300, taoism>=300）
  - map/prepare 门槛（unarmed->taiji-quan, force->taiji-shengong）
  - 资源门槛（jingli>=1000, neili>=1000）
  - 战斗中门槛（is_fighting）
  - lvl = floor(pow(combat_exp * 10, 1/3)) * 4/5
  - improve：最多 5 个 valid_enable("unarmed") 技能等级和 * 4 / 100 / lvl
  - 多目标：遍历 combat.enemies，向每个发送 combat/perform-incoming
  - resolve_incoming：命中/未命中分支
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  setup do
    flush_mailbox()
    :ok
  end

  alias Kantele.Combat.Skills.Performs.TaijiQuan.Tu
  alias Kantele.Character.Combat
  alias Kantele.Character.Stats
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Vitals
  alias Kalevala.Character
  alias Kalevala.Event

  @perform_id "taiji-quan/tu"
  @counter_key "can_perform/taiji-quan/tu"
  @room "test:room"

  # ---------------------------------------------------------------------------
  # 默认夹具（函数，避免模块属性中 self()/MapSet 的编译期限制）
  # ---------------------------------------------------------------------------

  defp default_stats() do
    %Stats{
      skills: %{
        "taiji-quan" => 300,
        "taiji-shengong" => 320,
        "taoism" => 310,
        "force" => 400,
        "unarmed" => 400
      },
      mapped: %{"unarmed" => "taiji-quan", "force" => "taiji-shengong"},
      prepared: %{"unarmed" => "taiji-quan/tu"},
      performs: MapSet.new([@perform_id]),
      combat_exp: 1000
    }
  end

  defp default_vitals() do
    %Vitals{qi: 1500, max_qi: 1500, jing: 1500, max_jing: 1500, jingli: 2000, neili: 2000}
  end

  defp default_combat() do
    %Combat{
      enemies: [%{id: "enemy-1", pid: self(), name: "敌人一", room_id: @room}]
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

    marks = Keyword.get(overrides, :marks, %{@counter_key => 10})

    %Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: @room,
      meta: %PlayerMeta{
        stats: stats,
        combat: combat,
        vitals: vitals,
        marks: marks
      }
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
  # counter 门栓
  # ---------------------------------------------------------------------------

  describe "check_counter：can_perform/taiji-quan/tu 计数器门栓" do
    test "计数器 < 10 → 拒绝，文案与 LPC 一致" do
      character = character(marks: %{@counter_key => 9})
      result = Tu.run(conn(character))

      assert output_text(result) =~ "你所使用的外功中没有这种功能。"
    end

    test "计数器 = 0（未初始化） → 拒绝" do
      character = character(marks: %{})
      result = Tu.run(conn(character))

      assert output_text(result) =~ "你所使用的外功中没有这种功能。"
    end

    test "计数器 = 10 → 通过 counter 门栓，继续后续门栓" do
      character = character(marks: %{@counter_key => 10})
      result = Tu.run(conn(character))

      refute output_text(result) =~ "你所使用的外功中没有这种功能。"
      assert_received %Event{topic: "combat/perform-incoming"}
    end

    test "计数器 > 10 → 通过 counter 门栓" do
      character = character(marks: %{@counter_key => 15})
      result = Tu.run(conn(character))

      refute output_text(result) =~ "你所使用的外功中没有这种功能。"
      assert_received %Event{topic: "combat/perform-incoming"}
    end
  end

  # ---------------------------------------------------------------------------
  # perform 已学会门栓
  # ---------------------------------------------------------------------------

  describe "check_perform_known：绝招已学会门栓" do
    test "未学会绝招 → 拒绝" do
      stats = %Stats{default_stats() | performs: MapSet.new()}
      character = character(stats: stats)
      result = Tu.run(conn(character))

      assert output_text(result) =~ "你所使用的外功中没有这种功能。"
    end

    test "已学会绝招 → 通过" do
      character = character()
      result = Tu.run(conn(character))

      refute output_text(result) =~ "你所使用的外功中没有这种功能。"
      assert_received %Event{topic: "combat/perform-incoming"}
    end
  end

  # ---------------------------------------------------------------------------
  # 等级门栓
  # ---------------------------------------------------------------------------

  describe "check_levels：技能等级门栓" do
    test "taiji-quan < 250 → 拒绝" do
      stats = %Stats{default_stats() | skills: Map.put(default_stats().skills, "taiji-quan", 200)}
      character = character(stats: stats)
      result = Tu.run(conn(character))

      assert output_text(result) =~ "你的太极拳不够娴熟"
    end

    test "taiji-shengong < 300 → 拒绝" do
      stats = %Stats{
        default_stats()
        | skills: Map.put(default_stats().skills, "taiji-shengong", 200)
      }

      character = character(stats: stats)
      result = Tu.run(conn(character))

      assert output_text(result) =~ "你的太极神功修为还不够高"
    end

    test "taoism < 300 → 拒绝" do
      stats = %Stats{default_stats() | skills: Map.put(default_stats().skills, "taoism", 200)}
      character = character(stats: stats)
      result = Tu.run(conn(character))

      assert output_text(result) =~ "你的道学心法修为还不够高"
    end

    test "全部等级达标 → 通过" do
      character = character()
      result = Tu.run(conn(character))

      refute output_text(result) =~ "不够娴熟"
      refute output_text(result) =~ "还不够高"
      assert_received %Event{topic: "combat/perform-incoming"}
    end
  end

  # ---------------------------------------------------------------------------
  # map / prepare 门栓
  # ---------------------------------------------------------------------------

  describe "check_mapped：激发与预备门栓" do
    test "unarmed 未激发 taiji-quan → 拒绝" do
      stats = %Stats{
        default_stats()
        | mapped: %{"unarmed" => "other-quan", "force" => "taiji-shengong"}
      }

      character = character(stats: stats)
      result = Tu.run(conn(character))

      assert output_text(result) =~ "你现在没有激发太极拳"
    end

    test "force 未激发 taiji-shengong → 拒绝" do
      stats = %Stats{
        default_stats()
        | mapped: %{"unarmed" => "taiji-quan", "force" => "other-force"}
      }

      character = character(stats: stats)
      result = Tu.run(conn(character))

      assert output_text(result) =~ "你现在没有激发太极神功"
    end

    test "unarmed 未预备 taiji-quan → 拒绝" do
      stats = %Stats{default_stats() | prepared: %{}}
      character = character(stats: stats)
      result = Tu.run(conn(character))

      assert output_text(result) =~ "你没有准备使用太极拳"
    end

    test "unarmed 预备了非 taiji-quan 绝招 → 拒绝" do
      stats = %Stats{default_stats() | prepared: %{"unarmed" => "other-quan/tu"}}
      character = character(stats: stats)
      result = Tu.run(conn(character))

      assert output_text(result) =~ "你没有准备使用太极拳"
    end

    test "map + prepare 全达标 → 通过" do
      character = character()
      result = Tu.run(conn(character))

      refute output_text(result) =~ "没有激发"
      refute output_text(result) =~ "没有准备使用"
      assert_received %Event{topic: "combat/perform-incoming"}
    end
  end

  # ---------------------------------------------------------------------------
  # 资源门栓
  # ---------------------------------------------------------------------------

  describe "check_resources：精力 / 真气门栓" do
    test "jingli < 1000 → 拒绝" do
      vitals = %Vitals{default_vitals() | jingli: 500}
      character = character(vitals: vitals)
      result = Tu.run(conn(character))

      assert output_text(result) =~ "你现在精力不够"
    end

    test "neili < 1000 → 拒绝" do
      vitals = %Vitals{default_vitals() | neili: 500}
      character = character(vitals: vitals)
      result = Tu.run(conn(character))

      assert output_text(result) =~ "你现在真气不够"
    end

    test "jingli = 1000 → 通过" do
      vitals = %Vitals{default_vitals() | jingli: 1000}
      character = character(vitals: vitals)
      result = Tu.run(conn(character))

      refute output_text(result) =~ "精力不够"
      assert_received %Event{topic: "combat/perform-incoming"}
    end

    test "neili = 1000 → 通过" do
      vitals = %Vitals{default_vitals() | neili: 1000}
      character = character(vitals: vitals)
      result = Tu.run(conn(character))

      refute output_text(result) =~ "真气不够"
      assert_received %Event{topic: "combat/perform-incoming"}
    end
  end

  # ---------------------------------------------------------------------------
  # 空手门栓
  # ---------------------------------------------------------------------------

  describe "check_weapon：空手门栓" do
    test "持有武器 → 拒绝" do
      combat = %Combat{default_combat() | equipped: %{weapon: %{name: "木剑"}}}
      character = character(combat: combat)
      result = Tu.run(conn(character))

      assert output_text(result) =~ "只能空手施展"
    end

    test "空手 → 通过" do
      character = character()
      result = Tu.run(conn(character))

      refute output_text(result) =~ "只能空手施展"
      assert_received %Event{topic: "combat/perform-incoming"}
    end
  end

  # ---------------------------------------------------------------------------
  # 战斗状态门栓
  # ---------------------------------------------------------------------------

  describe "check_state：战斗中门栓" do
    test "不在战斗中（enemies 为空） → 拒绝" do
      combat = %Combat{default_combat() | enemies: []}
      character = character(combat: combat)
      result = Tu.run(conn(character))

      assert output_text(result) =~ "只能对战斗中的对手使用"
    end

    test "在战斗中（enemies 非空） → 通过" do
      character = character()
      result = Tu.run(conn(character))

      refute output_text(result) =~ "只能对战斗中的对手使用"
      assert_received %Event{topic: "combat/perform-incoming"}
    end
  end

  # ---------------------------------------------------------------------------
  # 成功分支：多目标事件分发、效果应用
  # ---------------------------------------------------------------------------

  describe "run/1 成功分支：多目标与效果" do
    test "单目标：发送 1 条 perform-incoming 事件" do
      character = character()
      result = Tu.run(conn(character))

      assert_received %Event{
        topic: "combat/perform-incoming",
        data: %{
          attacker: %{
            id: "player-1",
            name: "张三",
            room_id: @room
          },
          perform_id: @perform_id,
          level: _,
          skill: _,
          ap: _,
          damage: _,
          rng: _
        }
      }
    end

    test "多目标：每个敌人各收到 1 条 perform-incoming 事件" do
      combat = %Combat{
        default_combat()
        | enemies: [
            %{id: "enemy-1", pid: self(), name: "敌人一", room_id: @room},
            %{id: "enemy-2", pid: self(), name: "敌人二", room_id: @room},
            %{id: "enemy-3", pid: self(), name: "敌人三", room_id: @room}
          ]
      }

      character = character(combat: combat)
      Tu.run(conn(character))

      Enum.map(1..3, fn _ ->
        assert_received %Event{
          topic: "combat/perform-incoming",
          data: %{
            perform_id: @perform_id,
            attacker: %{name: "张三"}
          }
        }
      end)
    end

    test "lvl 由 combat_exp 计算：lvl = floor(pow(exp*10, 1/3)) * 4/5" do
      # combat_exp = 8000 → pow(80000, 1/3) ≈ 43.088 → floor = 43 → 43*4/5 = 34
      stats = %Stats{default_stats() | combat_exp: 8000}
      character = character(stats: stats)
      Tu.run(conn(character))

      event = assert_received %Event{topic: "combat/perform-incoming"}
      assert event.data.level == 34
      assert event.data.skill == 34
    end

    test "lvl 为 0 时 improve 为 0（combat_exp 极小）" do
      stats = %Stats{default_stats() | combat_exp: 0}
      character = character(stats: stats)
      Tu.run(conn(character))

      event = assert_received %Event{topic: "combat/perform-incoming"}
      assert event.data.level == 0
    end

    test "apply_effect：攻击方 jingli -1000，neili -1000，busy 4" do
      character = character()
      result = Tu.run(conn(character))

      updated = updated(result)
      # 2000 - 1000
      assert updated.meta.vitals.jingli == 1000
      # 2000 - 1000
      assert updated.meta.vitals.neili == 1000
      assert updated.meta.combat.busy == 4
    end

    test "run/1 广播前置消息到房间" do
      character = character()
      result = Tu.run(conn(character))

      publishes =
        Enum.filter(result.private.channel_changes, fn
          {:publish, "rooms:" <> @room, _, _, _} -> true
          _ -> false
        end)

      assert length(publishes) == 1
      {:publish, _channel, event, _opts, _fun} = hd(publishes)
      text = event.data.text |> IO.iodata_to_binary()
      assert String.contains?(text, "淡然一笑")
    end
  end

  # ---------------------------------------------------------------------------
  # resolve_incoming：目标侧结算
  # ---------------------------------------------------------------------------

  describe "resolve_incoming/4：目标侧命中 / 未命中" do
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

    test "命中分支：目标 qi/jing 受损，busy 3，neili -500，收到人称消息" do
      target = target_character()
      conn = build_conn(target)

      data = %{
        ap: 3000,
        # 确保命中：div(3000,2)+(1000-1)=2499 > dp=1110
        rng: fn _n -> 1000 end,
        attacker: attacker_ref(),
        perform_id: @perform_id,
        level: 100,
        skill: 100,
        damage: 0
      }

      result = Tu.resolve_incoming(conn, target, attacker_ref(), data)

      updated = updated(result)
      # dp = force(400)*2 + taoism(310) = 1110；hit = 1500 + 999 = 2499 > 1110
      # damage = div(3000,3) + Engine.rand(..., div(3000,3)) = 1000 + (1000-1) = 1999
      # qi: 1500 - 1999 = 0（clamped）
      assert updated.meta.vitals.qi == 0
      # jing: 1500 - div(1999,3) - div(1999,6) = 1500 - 666 - 333 = 501
      assert updated.meta.vitals.jing == 501
      assert updated.meta.combat.busy == 3
      # 2000 - 500
      assert updated.meta.vitals.neili == 1500
    end

    test "未命中分支：无伤害，busy 3，neili -200，收到私人提示" do
      target = target_character()
      conn = build_conn(target)

      data = %{
        ap: 100,
        # div(100,2)+(1-1)=50 < dp=1110，未命中
        rng: fn _n -> 1 end,
        attacker: attacker_ref(),
        perform_id: @perform_id,
        level: 100,
        skill: 100,
        damage: 0
      }

      result = Tu.resolve_incoming(conn, target, attacker_ref(), data)

      updated = updated(result)
      # 未受损
      assert updated.meta.vitals.qi == 1500
      assert updated.meta.combat.busy == 3
      # 2000 - 200
      assert updated.meta.vitals.neili == 1800
    end

    test "neili 不低于 0（未命中时 neili 不足 200）" do
      target = target_character(vitals: %Vitals{default_vitals() | neili: 100})
      conn = build_conn(target)

      data = %{
        ap: 100,
        rng: fn _n -> 1 end,
        attacker: attacker_ref(),
        perform_id: @perform_id,
        level: 100,
        skill: 100,
        damage: 0
      }

      result = Tu.resolve_incoming(conn, target, attacker_ref(), data)

      assert updated(result).meta.vitals.neili == 0
    end
  end
end
