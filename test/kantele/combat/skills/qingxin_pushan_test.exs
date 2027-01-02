defmodule Kantele.Combat.Skills.QingxinPushanTest do
  @moduledoc """
  清心普善咒「qingxin-pushan」do_effect/2 EX 移植测试。

  对照 `kungfu/skill/qingxin-pushan.c` do_effect(object me)：
  - 门栓：lvl >= 100（lvl = tanqin-jifa/2 + qingxin-pushan）
  - 目标过滤：非自身、非死亡
  - 疗伤效果：房间内所有目标 jing 恢复 random(lvl) + 10（不超过 max_jing）
  - 文案广播：房间范围单条文案，含施术者姓名

  注意：do_effect/2 处理结束后会把 conn.private.update_character 恢复为施术者本人，
  因此目标的 vitals 变更无法从返回 conn 中直接读取；目标疗伤是否发生，
  通过广播文案来断言。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Combat.Skills.QingxinPushan
  alias Kantele.Character.Combat
  alias Kantele.Character.Stats
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Vitals
  alias Kalevala.Character

  @skill_id "qingxin-pushan"
  @room "test:room"

  # ---------------------------------------------------------------------------
  # 默认夹具
  # ---------------------------------------------------------------------------

  # 施术者：tanqin-jifa=400, qingxin-pushan=300
  #   lvl = 400/2 + 300 = 500 （>= 100，通过门栓）
  defp default_stats() do
    %Stats{
      str: 25,
      dex: 25,
      con: 25,
      int: 25,
      combat_exp: 100_000,
      skills: %{
        "tanqin-jifa" => 400,
        "qingxin-pushan" => 300
      },
      mapped: %{},
      prepared: %{},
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
          Kernel.struct(Combat, Map.merge(default_combat(), partial))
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
  # 门栓：等级不足
  # ---------------------------------------------------------------------------

  describe "do_effect/2：门栓检查" do
    test "lvl < 100 → 空操作，conn 未变更" do
      # tanqin-jifa=100, qingxin-pushan=50 → lvl = 50 + 50 = 100 （不 < 100，通过）
      # 改用 tanqin-jifa=80, qingxin-pushan=10 → lvl = 40 + 10 = 50 < 100 → 拦截
      stats = %Stats{default_stats() | skills: %{"tanqin-jifa" => 80, "qingxin-pushan" => 10}}
      character = character(stats: stats)
      conn = conn(character)

      result = QingxinPushan.do_effect(conn, character)

      assert result == conn
    end

    test "lvl = 100 刚好达标 → 继续执行" do
      # tanqin-jifa=100, qingxin-pushan=50 → lvl = 50 + 50 = 100
      stats = %Stats{default_stats() | skills: %{"tanqin-jifa" => 100, "qingxin-pushan" => 50}}
      character = character(stats: stats)
      conn = conn(character)

      result = QingxinPushan.do_effect(conn, character)

      # 无目标时应正常返回（无崩溃）
      assert updated(result) == character
    end

    test "无房间上下文（meta.room 为空）且 lvl >= 100 → 继续执行" do
      character = character()
      conn = conn(character)

      # 无目标时应正常返回（无崩溃）
      result = QingxinPushan.do_effect(conn, character)

      assert updated(result) == character
    end
  end

  # ---------------------------------------------------------------------------
  # 目标过滤：自身、死亡
  # ---------------------------------------------------------------------------

  describe "do_effect/2：目标过滤" do
    test "自身不作为目标" do
      character = character()
      # 同 id 视为自身
      target = character(id: "player-1", name: "张三")
      conn = conn_with_targets(character, [target])

      result = QingxinPushan.do_effect(conn, character)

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

      result = QingxinPushan.do_effect(conn, character)

      assert updated(result) == character
      assert publishes_to_room(result) == []
    end
  end

  # ---------------------------------------------------------------------------
  # 疗伤应用：jing 治疗
  # ---------------------------------------------------------------------------

  describe "do_effect/2：疗伤应用" do
    test "正常命中：目标 jing 回复，broadcast 疗伤文案" do
      character = character()
      # lvl = 500，heal_amount = :rand.uniform(500) + 10，范围 11..510
      # 目标 jing=1500，max_jing=1500，已满，heal 后仍为 1500
      target_stats = default_stats()
      target = target_character(stats: target_stats)
      conn = conn_with_targets(character, [target])

      result = QingxinPushan.do_effect(conn, character)

      # 应广播疗伤文案（含施术者姓名）
      texts = publish_texts(result)
      assert Enum.any?(texts, &(&1 =~ "你听了张三的曲子，觉得神情气爽，精神也好多了。"))
    end

    test "多个目标：每个目标独立判定，单条房间广播" do
      character = character()

      target1 =
        target_character(
          id: "target-1",
          name: "李四",
          vitals: %{jing: 500, max_jing: 1500}
        )

      target2 =
        target_character(
          id: "target-2",
          name: "王五",
          vitals: %{jing: 300, max_jing: 1500}
        )

      conn = conn_with_targets(character, [target1, target2])

      result = QingxinPushan.do_effect(conn, character)

      updated = updated(result)
      # 施术者本人不应有变化
      assert updated.meta.vitals.jing == 1500

      # 单条房间广播（LPC message("vision", ..., obs) 一次发给所有观察者）
      texts = publish_texts(result)
      assert length(texts) == 1
      assert Enum.any?(texts, &(&1 =~ "你听了张三的曲子，觉得神情气爽，精神也好多了。"))
    end
  end

  # ---------------------------------------------------------------------------
  # conn 角色恢复：do_effect 后 update_character 应为施术者本人
  # ---------------------------------------------------------------------------

  describe "do_effect/2：conn 角色恢复" do
    test "处理目标后，conn.private.update_character 恢复为施术者" do
      character = character()
      target = target_character()
      conn = conn_with_targets(character, [target])

      result = QingxinPushan.do_effect(conn, character)

      updated = updated(result)
      assert updated.id == "player-1"
      assert updated.name == "张三"
    end
  end
end
