defmodule Kantele.Combat.Skills.XiyuTiezhengTest do
  @moduledoc """
  襄阳铁箏「xiyu-tiezheng」do_effect/2 EX 移植测试。

  对照 `kungfu/skill/xiyu-tiezheng.c` do_effect(object me)：
  - 门栓：房间非 no_fight/skybook，lvl >= 150（lvl = guzheng-jifa/2 + xiyu-tiezheng）
  - lvl 重算：lvl = lvl/5 + force，lvl /= 2
  - 目标过滤：非自身、非死亡、目标 xiyu-tiezheng 不过高（无 die_guard 检查）
  - 灵力对抗：lvl + random(lvl) >= 目标 force 才造成伤害
  - 伤害计算：damage = 施术者 max_neili - 目标 max_neili，>= 500 才生效
  - 伤害应用：damage/10 后，jing 伤 = damage，jing 创 = damage/3（无 qi 伤害）
  - 文案广播：三条目标文案（奥妙之处/难受/鬼哭狼嚎）

  差异说明（对照 qixian-wuxingjian/tieqin-yin）：
  - 基础技为 guzheng-jifa（非 tanqin-jifa）
  - 无 die_guard 检查、无 max_neili < 10 检查、无 max_neili+500 内力门槛
  - diff < 500 时直接触发「难受」（无内力门槛拦截）

  注意：do_effect/2 处理结束后会把 conn.private.update_character 恢复为施术者本人，
  因此目标的 vitals 变更无法从返回 conn 中直接读取；目标伤害是否发生，
  通过广播文案来断言。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Combat.Skills.XiyuTiezheng
  alias Kantele.Character.Combat
  alias Kantele.Character.Stats
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Vitals
  alias Kalevala.Character

  @skill_id "xiyu-tiezheng"
  @room "test:room"

  # ---------------------------------------------------------------------------
  # 默认夹具
  # ---------------------------------------------------------------------------

  # 施术者：guzheng-jifa=400, xiyu-tiezheng=300, force=200, max_neili=3000
  #   lvl1 = 400/2 + 300 = 500
  #   lvl2 = div(500/5 + 200, 2) = div(300, 2) = 150 （刚好达标）
  defp default_stats() do
    %Stats{
      str: 25,
      dex: 25,
      con: 25,
      int: 25,
      combat_exp: 100_000,
      skills: %{
        "guzheng-jifa" => 400,
        "xiyu-tiezheng" => 300,
        "force" => 200
      },
      mapped: %{"force" => "force"},
      prepared: %{"force" => "force"},
      performs: MapSet.new([@skill_id])
    }
  end

  defp default_vitals() do
    %Vitals{qi: 1500, max_qi: 1500, jing: 1500, max_jing: 1500, neili: 1500, max_neili: 3000}
  end

  defp default_combat() do
    %Combat{enemies: [], dead: false}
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
          Kernel.struct(Stats, Map.merge(Map.from_struct(default_stats()), partial))
      end

    vitals =
      case Keyword.get(overrides, :vitals, nil) do
        nil ->
          default_vitals()

        %Vitals{} = full ->
          full

        partial when is_map(partial) ->
          Kernel.struct(Vitals, Map.merge(Map.from_struct(default_vitals()), partial))
      end

    combat =
      case Keyword.get(overrides, :combat, nil) do
        nil ->
          default_combat()

        %Combat{} = full ->
          full

        partial when is_map(partial) ->
          Kernel.struct(Combat, Map.merge(Map.from_struct(default_combat()), partial))
      end

    room = Keyword.get(overrides, :room, %{})

    character = %Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: @room,
      meta: %PlayerMeta{stats: stats, combat: combat, vitals: vitals}
    }

    %{character | meta: Map.put(character.meta, :room, room)}
  end

  defp conn(character), do: build_conn(character)

  defp conn_with_targets(character, targets) do
    conn = build_conn(character)
    %{conn | private: %{conn.private | room: %{characters: targets}}}
  end

  defp target_character(overrides \\ []) do
    stats =
      case Keyword.get(overrides, :stats, nil) do
        nil ->
          default_stats()

        %Stats{} = full ->
          full

        partial when is_map(partial) ->
          Kernel.struct(Stats, Map.merge(Map.from_struct(default_stats()), partial))
      end

    vitals =
      case Keyword.get(overrides, :vitals, nil) do
        nil ->
          default_vitals()

        %Vitals{} = full ->
          full

        partial when is_map(partial) ->
          Kernel.struct(Vitals, Map.merge(Map.from_struct(default_vitals()), partial))
      end

    combat =
      case Keyword.get(overrides, :combat, nil) do
        nil ->
          default_combat()

        %Combat{} = full ->
          full

        partial when is_map(partial) ->
          Kernel.struct(Combat, Map.merge(Map.from_struct(default_combat()), partial))
      end

    %Character{
      id: "target-1",
      name: "李四",
      pid: self(),
      room_id: @room,
      meta: %PlayerMeta{stats: stats, combat: combat, vitals: vitals}
    }
  end

  defp publishes_to_room(result) do
    Enum.filter(result.private.channel_changes, fn
      {:publish, "rooms:" <> @room, _, _, _} -> true
      _ -> false
    end)
  end

  defp publish_texts(result) do
    publishes_to_room(result)
    |> Enum.map(fn
      {:publish, _channel, event, _opts, _fun} ->
        event.data.text |> IO.iodata_to_binary()
    end)
  end

  # ---------------------------------------------------------------------------
  # 门栓：房间 no_fight / skybook / 等级不足
  # ---------------------------------------------------------------------------

  describe "do_effect/2：门栓检查" do
    test "no_fight 房间 → 空操作，conn 未变更" do
      character = character(room: %{:no_fight => true})
      conn = conn(character)

      result = XiyuTiezheng.do_effect(conn, character)

      assert result == conn
    end

    test "skybook 房间 → 空操作，conn 未变更" do
      character = character(room: %{:skybook => true})
      conn = conn(character)

      result = XiyuTiezheng.do_effect(conn, character)

      assert result == conn
    end

    test "lvl < 150 → 空操作，conn 未变更" do
      stats = %Stats{
        default_stats()
        | skills: %{"guzheng-jifa" => 100, "xiyu-tiezheng" => 40, "force" => 100}
      }

      character = character(stats: stats)
      conn = conn(character)

      result = XiyuTiezheng.do_effect(conn, character)

      assert result == conn
    end

    test "无房间上下文（meta.room 为空）且 lvl >= 150 → 继续执行" do
      character = character()
      conn = conn(character)

      result = XiyuTiezheng.do_effect(conn, character)

      assert updated(result) == character
    end
  end

  # ---------------------------------------------------------------------------
  # 目标过滤：自身、死亡、目标技能过高（无 die_guard 检查）
  # ---------------------------------------------------------------------------

  describe "do_effect/2：目标过滤" do
    test "自身不作为目标" do
      character = character()
      target = character(id: "player-1", name: "张三")
      conn = conn_with_targets(character, [target])

      result = XiyuTiezheng.do_effect(conn, character)

      assert updated(result) == character
      assert publishes_to_room(result) == []
    end

    test "死亡目标被跳过" do
      character = character()

      target = %Character{
        target_character()
        | meta: %PlayerMeta{
            target_character().meta
            | combat: %Combat{target_character().meta.combat | dead: true}
          }
      }

      conn = conn_with_targets(character, [target])

      result = XiyuTiezheng.do_effect(conn, character)

      assert updated(result) == character
      assert publishes_to_room(result) == []
    end

    test "目标 xiyu-tiezheng 过高（me*2/3 < target）被跳过" do
      character = character()

      target_stats = %Stats{
        default_stats()
        | skills: %{"xiyu-tiezheng" => 300, "force" => 1}
      }

      target = target_character(stats: target_stats)
      conn = conn_with_targets(character, [target])

      result = XiyuTiezheng.do_effect(conn, character)

      assert updated(result) == character
      assert publishes_to_room(result) == []
    end
  end

  # ---------------------------------------------------------------------------
  # 灵力对抗：lvl + random(lvl) vs 目标 force
  # ---------------------------------------------------------------------------

  describe "do_effect/2：灵力对抗" do
    test "目标 force 过高 → 抵抗，收到「颇有奥妙之处」文案，无伤害" do
      character = character()
      target_stats = %Stats{default_stats() | skills: %{"force" => 500, "xiyu-tiezheng" => 1}}

      target =
        target_character(
          stats: target_stats,
          vitals: %Vitals{
            default_vitals()
            | max_neili: 2000
          }
        )

      conn = conn_with_targets(character, [target])

      result = XiyuTiezheng.do_effect(conn, character)

      texts = publish_texts(result)
      assert Enum.any?(texts, &(&1 =~ "你听了心中不禁微微一动"))
      assert not Enum.any?(texts, &(&1 =~ "心浮气躁"))
    end

    test "目标 force 极低 → 不抵抗，继续后续判定" do
      character = character()
      target_stats = %Stats{default_stats() | skills: %{"force" => 1, "xiyu-tiezheng" => 1}}

      target =
        target_character(
          stats: target_stats,
          vitals: %Vitals{
            default_vitals()
            | max_neili: 1600
          }
        )

      conn = conn_with_targets(character, [target])

      result = XiyuTiezheng.do_effect(conn, character)

      texts = publish_texts(result)
      assert Enum.any?(texts, &(&1 =~ "心浮气躁"))
    end
  end

  # ---------------------------------------------------------------------------
  # 伤害门槛：damage < 500 时「难受」（无内力门槛，直接触发）
  # ---------------------------------------------------------------------------

  describe "do_effect/2：伤害门槛" do
    test "max_neili 差值 < 500 → 目标「难受」" do
      # xiyu-tiezheng.c 无 `max_neili + 500 > my_max_neili` 内力门槛
      # 故 diff < 500 时直接触发「难受」
      character = character()
      target_stats = %Stats{default_stats() | skills: %{"force" => 1, "xiyu-tiezheng" => 1}}

      target =
        target_character(
          stats: target_stats,
          vitals: %Vitals{
            default_vitals()
            | max_neili: 2600
          }
        )

      conn = conn_with_targets(character, [target])

      result = XiyuTiezheng.do_effect(conn, character)

      texts = publish_texts(result)
      assert Enum.any?(texts, &(&1 =~ "你忽然觉得一阵难受，连忙运了一口气，才清醒过来。"))
      assert not Enum.any?(texts, &(&1 =~ "心浮气躁"))
    end

    test "max_neili 差值 = 500 刚好达标 → 继续伤害计算" do
      character = character()
      target_stats = %Stats{default_stats() | skills: %{"force" => 1, "xiyu-tiezheng" => 1}}

      target =
        target_character(
          stats: target_stats,
          vitals: %Vitals{
            default_vitals()
            | max_neili: 2500
          }
        )

      conn = conn_with_targets(character, [target])

      result = XiyuTiezheng.do_effect(conn, character)

      texts = publish_texts(result)
      assert Enum.any?(texts, &(&1 =~ "心浮气躁"))
    end
  end

  # ---------------------------------------------------------------------------
  # 伤害应用：jing 伤害与创伤（无 qi）
  # ---------------------------------------------------------------------------

  describe "do_effect/2：伤害应用" do
    test "正常命中：目标 jing 受损并受创，broadcast 中招文案" do
      character = character()
      # diff = 3000 - 2000 = 1000 >= 500
      # damage = 1000 / 10 = 100
      # jing: damage = 100，jing 创: damage / 3 = 33
      target_stats = %Stats{default_stats() | skills: %{"force" => 1, "xiyu-tiezheng" => 1}}

      target =
        target_character(
          stats: target_stats,
          vitals: %Vitals{
            default_vitals()
            | max_neili: 2000
          }
        )

      conn = conn_with_targets(character, [target])

      result = XiyuTiezheng.do_effect(conn, character)

      texts = publish_texts(result)
      assert Enum.any?(texts, &(&1 =~ "心浮气躁"))
    end

    test "多个目标：每个目标独立判定" do
      character = character()

      target1 =
        target_character(
          id: "target-1",
          name: "李四",
          stats: %Stats{default_stats() | skills: %{"force" => 1, "xiyu-tiezheng" => 1}},
          vitals: %Vitals{default_vitals() | max_neili: 2000}
        )

      target2 =
        target_character(
          id: "target-2",
          name: "王五",
          stats: %Stats{default_stats() | skills: %{"force" => 500, "xiyu-tiezheng" => 1}},
          vitals: %Vitals{default_vitals() | max_neili: 2000}
        )

      conn = conn_with_targets(character, [target1, target2])

      result = XiyuTiezheng.do_effect(conn, character)

      updated = updated(result)
      assert updated.meta.vitals.jing == 1500

      texts = publish_texts(result)
      assert length(texts) == 2
    end
  end

  # ---------------------------------------------------------------------------
  # conn 角色恢复
  # ---------------------------------------------------------------------------

  describe "do_effect/2：conn 角色恢复" do
    test "处理目标后，conn.private.update_character 恢复为施术者" do
      character = character()

      target =
        target_character(
          stats: %Stats{default_stats() | skills: %{"force" => 1, "xiyu-tiezheng" => 1}},
          vitals: %Vitals{default_vitals() | max_neili: 2000}
        )

      conn = conn_with_targets(character, [target])

      result = XiyuTiezheng.do_effect(conn, character)

      updated = updated(result)
      assert updated.id == "player-1"
      assert updated.name == "张三"
    end
  end
end
