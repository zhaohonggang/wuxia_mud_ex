defmodule Kantele.Combat.Skills.JianJiaTest do
  @moduledoc """
  蒹葭「jian-jia」do_effect/2 EX 移植测试。

  对照 `kungfu/skill/jian-jia.c` do_effect(object me)：
  - 无 lvl 门栓（LPC do_effect 直接遍历房间角色）
  - 对房间内所有非自身、非死亡目标广播琴韵文案
  - 目标 temp love == 施术者 id 时，额外广播「伊人」文案与「脸红」vision 文案
  - 无伤害，纯文案广播

  注意：do_effect/2 处理结束后会把 conn.private.update_character 恢复为施术者本人。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Combat.Skills.JianJia
  alias Kantele.Character.Combat
  alias Kantele.Character.Stats
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Vitals
  alias Kalevala.Character

  @skill_id "jian-jia"
  @room "test:room"

  # ---------------------------------------------------------------------------
  # 默认夹具
  # ---------------------------------------------------------------------------

  defp default_stats() do
    %Stats{
      str: 25,
      dex: 25,
      con: 25,
      int: 25,
      combat_exp: 100_000,
      skills: %{
        "tanqin-jifa" => 100,
        "jian-jia" => 50
      },
      mapped: %{"tanqin-jifa" => "tanqin-jifa"},
      prepared: %{"tanqin-jifa" => "tanqin-jifa"},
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

    base_meta = %PlayerMeta{stats: stats, combat: combat, vitals: vitals}

    %Character{
      id: Keyword.get(overrides, :id, "target-1"),
      name: Keyword.get(overrides, :name, "李四"),
      pid: self(),
      room_id: @room,
      meta: Keyword.get(overrides, :meta, base_meta)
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
  # 基本执行
  # ---------------------------------------------------------------------------

  describe "do_effect/2：基本执行" do
    test "无房间上下文（meta.room 为空）→ 正常返回，无崩溃" do
      character = character()
      conn = conn(character)

      result = JianJia.do_effect(conn, character)

      assert updated(result) == character
    end

    test "无目标 → 正常返回，无广播" do
      character = character()
      conn = conn(character)

      result = JianJia.do_effect(conn, character)

      assert updated(result) == character
      assert publishes_to_room(result) == []
    end
  end

  # ---------------------------------------------------------------------------
  # 目标过滤：自身、死亡
  # ---------------------------------------------------------------------------

  describe "do_effect/2：目标过滤" do
    test "自身不作为目标" do
      character = character()
      target = character(id: "player-1", name: "张三")
      conn = conn_with_targets(character, [target])

      result = JianJia.do_effect(conn, character)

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

      result = JianJia.do_effect(conn, character)

      assert updated(result) == character
      assert publishes_to_room(result) == []
    end
  end

  # ---------------------------------------------------------------------------
  # 琴韵文案广播
  # ---------------------------------------------------------------------------

  describe "do_effect/2：琴韵文案" do
    test "普通目标 → 收到主文案" do
      character = character()
      target = target_character()
      conn = conn_with_targets(character, [target])

      result = JianJia.do_effect(conn, character)

      texts = publish_texts(result)
      assert Enum.any?(texts, &(&1 =~ "但听琴韵中奏着「蒹葭苍苍，白露为霜，所谓伊人，在天一方……」"))
      assert Enum.any?(texts, &(&1 =~ "却不知琴韵何以如此缠绵，竟似充满了思慕之情"))
    end

    test "temp love 匹配 → 额外收到「伊人」文案与「脸红」vision 文案" do
      character = character()

      target = %Character{
        target_character()
        | meta: %PlayerMeta{
            target_character().meta
            | temp: Map.put(target_character().meta.temp, "love", "player-1")
          }
      }

      conn = conn_with_targets(character, [target])

      result = JianJia.do_effect(conn, character)

      texts = publish_texts(result)
      assert Enum.any?(texts, &(&1 =~ "但听琴韵中奏着「蒹葭苍苍，白露为霜，所谓伊人，在天一方……」"))
      assert Enum.any?(texts, &(&1 =~ "你心中蓦地一动：他琴中所提的「伊人」难道是我么？"))
      assert Enum.any?(texts, &(&1 =~ "的脸微微一红"))
    end

    test "多个目标：每个目标独立广播" do
      character = character()

      target1 =
        target_character(
          id: "target-1",
          name: "李四"
        )

      target2 =
        target_character(
          id: "target-2",
          name: "王五",
          meta: %PlayerMeta{
            target_character().meta
            | temp: Map.put(target_character().meta.temp, "love", "player-1")
          }
        )

      conn = conn_with_targets(character, [target1, target2])

      result = JianJia.do_effect(conn, character)

      texts = publish_texts(result)
      # 两个目标都应收到主文案（每个目标一次，共 2 次主文案）
      main_count = Enum.count(texts, &(&1 =~ "但听琴韵中奏着「蒹葭苍苍，白露为霜，所谓伊人，在天一方……」"))
      assert main_count == 2

      # 只有 target2 匹配 temp love，应额外收到「伊人」文案
      love_count = Enum.count(texts, &(&1 =~ "你心中蓦地一动：他琴中所提的「伊人」难道是我么？"))
      assert love_count == 1
    end
  end

  # ---------------------------------------------------------------------------
  # conn 角色恢复
  # ---------------------------------------------------------------------------

  describe "do_effect/2：conn 角色恢复" do
    test "处理目标后，conn.private.update_character 恢复为施术者" do
      character = character()
      target = target_character()
      conn = conn_with_targets(character, [target])

      result = JianJia.do_effect(conn, character)

      updated = updated(result)
      assert updated.id == "player-1"
      assert updated.name == "张三"
    end
  end
end
