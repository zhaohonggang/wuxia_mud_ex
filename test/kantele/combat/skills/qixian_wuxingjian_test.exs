defmodule Kantele.Combat.Skills.QixianWuxingjianTest do
  @moduledoc """
  七弦无形剑「qixian-wuxingjian」do_effect/2 EX 移植测试。

  对照 `kungfu/skill/qixian-wuxingjian.c` do_effect(object me)：
  - 门栓：房间非 no_fight/skybook，lvl >= 150（lvl = tanqin-jifa/2 + qixian-wuxingjian）
  - lvl 重算：lvl = lvl/5 + force，lvl /= 2
  - 目标过滤：非自身、非死亡、无 die_guard、目标 qixian-wuxingjian 不过高
  - 内力门槛：target max_neili < 10 →「平平常常」；target max_neili+500 > my max_neili →「内力深厚」
  - 灵力对抗：lvl + random(lvl) >= 目标 force 才造成伤害
  - 伤害计算：damage = 施术者 max_neili - 目标 max_neili，>= 500 才生效
  - 伤害应用：damage/10 后，jing 伤/创 = damage/2，qi 伤/创 = damage*2
  - 文案广播：六条目标文案（平平常常/内力深厚/奥妙之处/迷乱/心神不定）

  注意：do_effect/2 处理结束后会把 conn.private.update_character 恢复为施术者本人，
  因此目标的 vitals 变更无法从返回 conn 中直接读取；目标伤害是否发生，
  通过广播文案来断言。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Combat.Skills.QixianWuxingjian
  alias Kantele.Character.Combat
  alias Kantele.Character.Stats
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Vitals
  alias Kalevala.Character

  @skill_id "qixian-wuxingjian"
  @room "test:room"

  # ---------------------------------------------------------------------------
  # 默认夹具
  # ---------------------------------------------------------------------------

  # 施术者：tanqin-jifa=400, qixian-wuxingjian=300, force=200, max_neili=3000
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
        "tanqin-jifa" => 400,
        "qixian-wuxingjian" => 300,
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

    # room 不是 PlayerMeta 结构体字段，通过 Map.put 附加（do_effect/2 读 Map.get(meta, :room)）
    %{character | meta: Map.put(character.meta, :room, room)}
  end

  defp conn(character), do: build_conn(character)

  # 向 conn 注入房间角色列表（供 Room.characters_for_conn/1 读取）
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

      result = QixianWuxingjian.do_effect(conn, character)

      assert result == conn
    end

    test "skybook 房间 → 空操作，conn 未变更" do
      character = character(room: %{:skybook => true})
      conn = conn(character)

      result = QixianWuxingjian.do_effect(conn, character)

      assert result == conn
    end

    test "lvl < 150 → 空操作，conn 未变更" do
      # 门栓检查使用重算前的 lvl = tanqin-jifa/2 + qixian-wuxingjian
      # tanqin-jifa=100, qixian-wuxingjian=40 → lvl = 50 + 40 = 90 < 150 → 门栓拦截
      stats = %Stats{
        default_stats()
        | skills: %{"tanqin-jifa" => 100, "qixian-wuxingjian" => 40, "force" => 100}
      }

      character = character(stats: stats)
      conn = conn(character)

      result = QixianWuxingjian.do_effect(conn, character)

      assert result == conn
    end

    test "无房间上下文（meta.room 为空）且 lvl >= 150 → 继续执行" do
      character = character()
      conn = conn(character)

      # 无目标时应正常返回（无崩溃）
      result = QixianWuxingjian.do_effect(conn, character)

      assert updated(result) == character
    end
  end

  # ---------------------------------------------------------------------------
  # 目标过滤：自身、死亡、die_guard、目标技能过高
  # ---------------------------------------------------------------------------

  describe "do_effect/2：目标过滤" do
    test "自身不作为目标" do
      character = character()
      # 同 id 视为自身
      target = character(id: "player-1", name: "张三")
      conn = conn_with_targets(character, [target])

      result = QixianWuxingjian.do_effect(conn, character)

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

      result = QixianWuxingjian.do_effect(conn, character)

      assert updated(result) == character
      assert publishes_to_room(result) == []
    end

    test "die_guard 目标被跳过（PlayerMeta.temp guard_death=1）" do
      character = character()

      target = %Character{
        target_character()
        | meta: %PlayerMeta{
            target_character().meta
            | temp: Map.put(target_character().meta.temp, "guard_death", 1)
          }
      }

      conn = conn_with_targets(character, [target])

      result = QixianWuxingjian.do_effect(conn, character)

      assert updated(result) == character
      assert publishes_to_room(result) == []
    end

    test "目标 qixian-wuxingjian 过高（me*2/3 < target）被跳过" do
      character = character()
      # 施术者 qixian-wuxingjian=300，300*2/3=200；目标 qixian-wuxingjian=300 > 200
      target_stats = %Stats{
        default_stats()
        | skills: %{"qixian-wuxingjian" => 300, "force" => 1}
      }

      target = target_character(stats: target_stats)
      conn = conn_with_targets(character, [target])

      result = QixianWuxingjian.do_effect(conn, character)

      assert updated(result) == character
      assert publishes_to_room(result) == []
    end
  end

  # ---------------------------------------------------------------------------
  # 内力门槛：max_neili < 10 和 max_neili + 500 > my_max_neili
  # ---------------------------------------------------------------------------

  describe "do_effect/2：内力门槛" do
    test "目标 max_neili < 10 → 「平平常常」，无伤害" do
      character = character()
      target_stats = %Stats{default_stats() | skills: %{"qixian-wuxingjian" => 1}}

      target =
        target_character(
          stats: target_stats,
          vitals: %Vitals{
            default_vitals()
            | max_neili: 5
          }
        )

      conn = conn_with_targets(character, [target])

      result = QixianWuxingjian.do_effect(conn, character)

      texts = publish_texts(result)
      assert Enum.any?(texts, &(&1 =~ "你听后只觉得这首曲子平平常常，没半点特殊之处。"))
      assert not Enum.any?(texts, &(&1 =~ "你听得心神不定"))
    end

    test "目标 max_neili + 500 > 我 max_neili → 「内力深厚」，无伤害" do
      character = character()
      # 施术者 max_neili=3000，目标 max_neili=2600，2600+500=3100 > 3000
      target_stats = %Stats{default_stats() | skills: %{"qixian-wuxingjian" => 1, "force" => 1}}

      target =
        target_character(
          stats: target_stats,
          vitals: %Vitals{
            default_vitals()
            | max_neili: 2600
          }
        )

      conn = conn_with_targets(character, [target])

      result = QixianWuxingjian.do_effect(conn, character)

      texts = publish_texts(result)
      assert Enum.any?(texts, &(&1 =~ "你听后只觉心头一紧，可是自己内力深厚，丝毫不受影响。"))
      assert not Enum.any?(texts, &(&1 =~ "你听得心神不定"))
    end
  end

  # ---------------------------------------------------------------------------
  # 灵力对抗：lvl + random(lvl) vs 目标 force
  # ---------------------------------------------------------------------------

  describe "do_effect/2：灵力对抗" do
    test "目标 force 过高 → 抵抗，收到「颇有奥妙之处」文案，无伤害" do
      character = character()
      # lvl=150，lvl+:rand.uniform(150) 最大 300；目标 force=500 > 300，必定抵抗
      # 目标 max_neili=2000，2000+500=2500 <= 3000，不会被内力门槛截断
      target_stats = %Stats{default_stats() | skills: %{"force" => 500, "qixian-wuxingjian" => 1}}

      target =
        target_character(
          stats: target_stats,
          vitals: %Vitals{
            default_vitals()
            | max_neili: 2000
          }
        )

      conn = conn_with_targets(character, [target])

      result = QixianWuxingjian.do_effect(conn, character)

      texts = publish_texts(result)
      assert Enum.any?(texts, &(&1 =~ "你听了心中不禁微微一动"))
      assert not Enum.any?(texts, &(&1 =~ "你听得心神不定"))
    end

    test "目标 force 极低 → 不抵抗，继续后续判定" do
      character = character()
      # 目标 force=1 < lvl+1=151，必定不抵抗
      target_stats = %Stats{default_stats() | skills: %{"force" => 1, "qixian-wuxingjian" => 1}}

      target =
        target_character(
          stats: target_stats,
          vitals: %Vitals{
            default_vitals()
            | max_neili: 1600
          }
        )

      conn = conn_with_targets(character, [target])

      result = QixianWuxingjian.do_effect(conn, character)

      # 伤害 = 3000 - 1600 = 1400 >= 500，应继续并广播「心神不定」
      texts = publish_texts(result)
      assert Enum.any?(texts, &(&1 =~ "你听得心神不定"))
    end
  end

  # ---------------------------------------------------------------------------
  # 伤害门槛：damage < 500 时「迷乱」分支
  # ---------------------------------------------------------------------------

  describe "do_effect/2：伤害门槛" do
    test "max_neili 差值 < 500 → 因条件等价被「内力深厚」门槛先拦截" do
      # LPC 中：damage = my_max_neili - target_max_neili < 500
      #   ⇔ target_max_neili + 500 > my_max_neili
      # 两个条件完全等价，且「内力深厚」门槛在先，故「迷乱」分支不可达
      character = character()
      target_stats = %Stats{default_stats() | skills: %{"force" => 1, "qixian-wuxingjian" => 1}}

      target =
        target_character(
          stats: target_stats,
          vitals: %Vitals{
            default_vitals()
            | max_neili: 2600
          }
        )

      conn = conn_with_targets(character, [target])

      result = QixianWuxingjian.do_effect(conn, character)

      texts = publish_texts(result)
      assert Enum.any?(texts, &(&1 =~ "你听后只觉心头一紧，可是自己内力深厚，丝毫不受影响。"))
      assert not Enum.any?(texts, &(&1 =~ "你忽然觉得一阵迷乱"))
    end

    test "max_neili 差值 = 500 刚好达标 → 继续伤害计算" do
      character = character()
      # diff = 3000 - 2500 = 500，不 < 500，继续
      target_stats = %Stats{default_stats() | skills: %{"force" => 1, "qixian-wuxingjian" => 1}}

      target =
        target_character(
          stats: target_stats,
          vitals: %Vitals{
            default_vitals()
            | max_neili: 2500
          }
        )

      conn = conn_with_targets(character, [target])

      result = QixianWuxingjian.do_effect(conn, character)

      # damage = 500 / 10 = 50，应广播「心神不定」
      texts = publish_texts(result)
      assert Enum.any?(texts, &(&1 =~ "你听得心神不定"))
    end
  end

  # ---------------------------------------------------------------------------
  # 伤害应用：jing 和 qi 伤害与创伤
  # ---------------------------------------------------------------------------

  describe "do_effect/2：伤害应用" do
    test "正常命中：目标 jing 和 qi 受损并受创，broadcast 中招文案" do
      character = character()
      # 施术者 max_neili=3000，目标 max_neili=2000，diff=1000 >= 500
      # damage = 1000 / 10 = 100
      # jing: damage/2 = 50，qi: damage*2 = 200
      target_stats = %Stats{default_stats() | skills: %{"force" => 1, "qixian-wuxingjian" => 1}}

      target =
        target_character(
          stats: target_stats,
          vitals: %Vitals{
            default_vitals()
            | max_neili: 2000
          }
        )

      conn = conn_with_targets(character, [target])

      result = QixianWuxingjian.do_effect(conn, character)

      # 应广播中招文案
      texts = publish_texts(result)
      assert Enum.any?(texts, &(&1 =~ "你听得心神不定"))
    end

    test "多个目标：每个目标独立判定" do
      character = character()

      # 目标 1：易伤（force=1, max_neili=2000）
      target1 =
        target_character(
          id: "target-1",
          name: "李四",
          stats: %Stats{default_stats() | skills: %{"force" => 1, "qixian-wuxingjian" => 1}},
          vitals: %Vitals{default_vitals() | max_neili: 2000}
        )

      # 目标 2：高 force 抵抗（force=500）
      target2 =
        target_character(
          id: "target-2",
          name: "王五",
          stats: %Stats{default_stats() | skills: %{"force" => 500, "qixian-wuxingjian" => 1}},
          vitals: %Vitals{default_vitals() | max_neili: 2000}
        )

      conn = conn_with_targets(character, [target1, target2])

      result = QixianWuxingjian.do_effect(conn, character)

      updated = updated(result)
      # 施术者本人不应有变化
      assert updated.meta.vitals.jing == 1500
      assert updated.meta.vitals.qi == 1500

      # 两个目标都应有 broadcast（目标 1 中招 + 目标 2 抵抗）
      texts = publish_texts(result)
      assert length(texts) == 2
    end
  end

  # ---------------------------------------------------------------------------
  # conn 角色恢复：do_effect 后 update_character 应为施术者本人
  # ---------------------------------------------------------------------------

  describe "do_effect/2：conn 角色恢复" do
    test "处理目标后，conn.private.update_character 恢复为施术者" do
      character = character()

      target =
        target_character(
          stats: %Stats{default_stats() | skills: %{"force" => 1, "qixian-wuxingjian" => 1}},
          vitals: %Vitals{default_vitals() | max_neili: 2000}
        )

      conn = conn_with_targets(character, [target])

      result = QixianWuxingjian.do_effect(conn, character)

      updated = updated(result)
      assert updated.id == "player-1"
      assert updated.name == "张三"
    end
  end
end
