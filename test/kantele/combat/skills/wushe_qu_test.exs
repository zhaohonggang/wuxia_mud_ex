defmodule Kantele.Combat.Skills.WusheQuTest do
  @moduledoc """
  舞蛇曲「wushe-qu」do_effect/2 EX 移植测试。

  对照 `kungfu/skill/wushe-qu.c` do_effect(object me)：
  - 门栓：no_fight 房间直接 return；lvl = guzheng-jifa/2 + wushe-qu，< 50 提示
  - 内力：< 50 时清零并提示；否则扣 20 + random(10)
  - 房间 `quarrys` 缺失 → 「但是没有一条蛇出来」
  - `quarrys` 权重和为 0 → 「似乎没有什么蛇出来」
  - 有权重 → 按权重选蛇；ex 侧尚无 `/clone/beast/*` 模板，走 LPC 的
    `new()` 失败分支「似乎没有什么蛇出来」
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Combat.Skills.WusheQu
  alias Kantele.Character.Combat
  alias Kantele.Character.Stats
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Vitals
  alias Kalevala.Character

  @skill_id "wushe-qu"
  @room "test:room"

  defp stats(overrides \\ %{}) do
    base = %Stats{
      str: 25,
      dex: 25,
      con: 25,
      int: 25,
      combat_exp: 100_000,
      skills: %{"guzheng-jifa" => 100, @skill_id => 100},
      mapped: %{"guzheng-jifa" => "guzheng-jifa"},
      prepared: %{"guzheng-jifa" => "guzheng-jifa"},
      performs: MapSet.new([@skill_id])
    }

    if map_size(overrides) == 0 do
      base
    else
      Kernel.struct(Stats, Map.merge(Map.from_struct(base), overrides))
    end
  end

  defp vitals(overrides \\ %{}) do
    base = %Vitals{qi: 1500, max_qi: 1500, jing: 1500, max_jing: 1500, neili: 1500, max_neili: 3000}

    if map_size(overrides) == 0 do
      base
    else
      Kernel.struct(Vitals, Map.merge(Map.from_struct(base), overrides))
    end
  end

  defp character(overrides) do
    room = Keyword.get(overrides, :room, %{})

    base = %Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: @room,
      meta: %PlayerMeta{
        stats: Keyword.get(overrides, :stats, stats()),
        vitals: Keyword.get(overrides, :vitals, vitals()),
        combat: %Combat{enemies: [], dead: false}
      }
    }

    %{base | meta: Map.put(base.meta, :room, room)}
  end

  defp updated(conn), do: conn.private.update_character || conn.character

  defp self_texts(result) do
    Enum.map(result.output, fn entry -> entry.data end)
  end

  # ---------------------------------------------------------------------------
  # 门栓 / 前置
  # ---------------------------------------------------------------------------

  describe "do_effect/2：门栓" do
    test "no_fight 房间 → 空操作，conn 未变更" do
      character = character(room: %{no_fight: true})
      conn = build_conn(character)

      result = WusheQu.do_effect(conn, character)

      assert result == conn
    end

    test "lvl < 50（guzheng-jifa/2 + wushe-qu）→ 「满头大汗」提示，不扣内力" do
      character =
        character(
          stats: stats(%{skills: %{"guzheng-jifa" => 40, @skill_id => 20}}),
          room: %{quarrys: %{"jinshe" => 100}}
        )

      conn = build_conn(character)
      result = WusheQu.do_effect(conn, character)

      assert Enum.any?(self_texts(result), &(&1 =~ "你满头大汗的弹了半天，好像没有什么作用。"))
      assert updated(result).meta.vitals.neili == 1500
    end
  end

  # ---------------------------------------------------------------------------
  # 内力
  # ---------------------------------------------------------------------------

  describe "do_effect/2：内力" do
    test "内力 < 50 → 清零并提示「内力有些不济」" do
      character =
        character(
          vitals: vitals(%{neili: 30}),
          room: %{quarrys: %{"jinshe" => 100}}
        )

      conn = build_conn(character)
      result = WusheQu.do_effect(conn, character)

      assert Enum.any?(self_texts(result), &(&1 =~ "你隐隐觉得内力有些不济。"))
      assert updated(result).meta.vitals.neili == 0
    end

    test "内力充足 → 扣 20 + random(10)（20..29）" do
      character = character(room: %{quarrys: %{"jinshe" => 100}})
      conn = build_conn(character)

      result = WusheQu.do_effect(conn, character)

      spent = 1500 - updated(result).meta.vitals.neili
      assert spent >= 20 and spent <= 29
    end
  end

  # ---------------------------------------------------------------------------
  # quarrys 分支
  # ---------------------------------------------------------------------------

  describe "do_effect/2：quarrys" do
    test "quarrys 缺失 → 「但是没有一条蛇出来」（已扣内力）" do
      character = character(room: %{})
      conn = build_conn(character)

      result = WusheQu.do_effect(conn, character)

      assert Enum.any?(self_texts(result), &(&1 =~ "你弹了半天，但是没有一条蛇出来。"))
      assert updated(result).meta.vitals.neili < 1500
    end

    test "quarrys 权重全为 0 → 「似乎没有什么蛇出来」" do
      character = character(room: %{quarrys: %{"jinshe" => 0, "dushe" => 0}})
      conn = build_conn(character)

      result = WusheQu.do_effect(conn, character)

      assert Enum.any?(self_texts(result), &(&1 =~ "你弹了半天，但是似乎没有什么蛇出来。"))
    end

    test "quarrys 非整数权重按 0 计（LPC intp 判定）" do
      character = character(room: %{quarrys: %{"jinshe" => "abc"}})
      conn = build_conn(character)

      result = WusheQu.do_effect(conn, character)

      assert Enum.any?(self_texts(result), &(&1 =~ "你弹了半天，但是似乎没有什么蛇出来。"))
    end

    test "quarrys 有权重 → 选中蛇但模板未移植，走 LPC new() 失败分支" do
      character = character(room: %{quarrys: %{"jinshe" => 100000, "dushe" => 50000}})
      conn = build_conn(character)

      result = WusheQu.do_effect(conn, character)

      assert Enum.any?(self_texts(result), &(&1 =~ "你弹了半天，但是似乎没有什么蛇出来。"))
    end
  end

  # ---------------------------------------------------------------------------
  # conn 角色恢复
  # ---------------------------------------------------------------------------

  describe "do_effect/2：conn 角色恢复" do
    test "处理后 update_character 为施术者本人（内力已扣）" do
      character = character(room: %{quarrys: %{"jinshe" => 100}})
      conn = build_conn(character)

      result = WusheQu.do_effect(conn, character)

      assert updated(result).id == "player-1"
      assert updated(result).meta.vitals.neili < 1500
    end
  end
end
