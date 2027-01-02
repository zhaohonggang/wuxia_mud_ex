defmodule Kantele.Combat.Skills.WusheQuTest do
  @moduledoc """
  舞蛇曲「wushe-qu」do_effect/2 EX 移植测试。

  对照 `kungfu/skill/wushe-qu.c` do_effect(object me)：
  - 门栓：no_fight 房间直接 return；lvl = guzheng-jifa/2 + wushe-qu，< 50 提示
  - 内力：< 50 时清零并提示；否则扣 20 + random(10)
  - 房间 `quarrys` 缺失 → 「但是没有一条蛇出来」
  - `quarrys` 权重和为 0 → 「似乎没有什么蛇出来」
  - 有权重 → 按权重选蛇；模板缺失/非蛇 → 「似乎没有什么蛇出来」，
    模板命中 → 「一条<蛇名>从草丛中窜了出来」

  召蛇链路的成功分支需要真实房间 GenServer + CharacterSupervisor，见
  `test/kantele/world/integration_wushe_qu_spawn_test.exs`。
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
    base = %Vitals{
      qi: 1500,
      max_qi: 1500,
      jing: 1500,
      max_jing: 1500,
      neili: 1500,
      max_neili: 3000
    }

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

    test "quarrys 有权重 → 选中蛇但世界未装载模板，走 LPC new() 失败分支" do
      character = character(room: %{quarrys: %{"jinshe" => 100_000, "dushe" => 50000}})
      conn = build_conn(character)

      result = WusheQu.do_effect(conn, character)

      assert Enum.any?(self_texts(result), &(&1 =~ "你弹了半天，但是似乎没有什么蛇出来。"))
    end
  end

  # ---------------------------------------------------------------------------
  # 召蛇：模板查找 / is_snake 判定 / 毒液等级 / 文案
  # ---------------------------------------------------------------------------

  describe "spawn_snake/4" do
    test "spawn_hook 返回 {:ok, name} → 原样透出" do
      hook = fn key, lvl -> {:ok, "蛇(#{key}/#{lvl})"} end

      assert WusheQu.spawn_snake("dushe", 120, @room, spawn_hook: hook) ==
               {:ok, "蛇(dushe/120)"}
    end

    test "spawn_hook 返回 :error → :error" do
      assert WusheQu.spawn_snake("dushe", 120, @room, spawn_hook: fn _, _ -> :error end) ==
               :error
    end

    test "spawn_hook 返回非契约值 → 归一为 :error" do
      assert WusheQu.spawn_snake("dushe", 120, @room, spawn_hook: fn _, _ -> :nope end) ==
               :error
    end

    test "世界未装载 clone_lib 模板 → :error（落 LPC 失败文案）" do
      assert WusheQu.spawn_snake("dushe", 120, @room) == :error
    end

    test "key / room_id 非字符串 → :error" do
      assert WusheQu.spawn_snake(nil, 120, @room) == :error
      assert WusheQu.spawn_snake("dushe", 120, nil) == :error
    end
  end

  describe "snake?/1（LPC snake->is_snake()）" do
    test "env 带 is_snake=1 → true" do
      proto = %Character{meta: %{env: %{"is_snake" => 1}}}

      assert WusheQu.snake?(proto)
    end

    test "env 无 is_snake（非蛇类猎物如 tu/ji）→ false" do
      proto = %Character{meta: %{env: %{}}}

      refute WusheQu.snake?(proto)
    end

    test "meta 无 env → false（不抛异常）" do
      proto = %Character{meta: %{}}

      refute WusheQu.snake?(proto)
    end
  end

  describe "boost_poison/2（LPC snake->add(\"snake_poison/level\" + random(lvl/5))）" do
    test "lvl=100 → 加 0..19" do
      env = WusheQu.boost_poison(%{"snake_poison/level" => 80}, 100)

      assert env["snake_poison/level"] in 80..99
    end

    test "lvl<5 → div(lvl,5)==0，LPC random(0) 取 0，等级不变" do
      assert WusheQu.boost_poison(%{"snake_poison/level" => 80}, 4) == %{
               "snake_poison/level" => 80
             }
    end

    test "等级键缺失时按 add 语义写入（LPC add 对缺失键从 0 起算）" do
      env = WusheQu.boost_poison(%{}, 100)

      assert env["snake_poison/level"] in 0..19
    end

    test "其它键原样保留" do
      env = WusheQu.boost_poison(%{"is_snake" => 1, "snake_poison/perhit" => 10}, 4)

      assert env["is_snake"] == 1
      assert env["snake_poison/perhit"] == 10
    end
  end

  describe "spawn_message/1" do
    test "逐字对 LPC write(HIR \"你弹了一曲...一条\" + name + \"从草丛中窜了出来。\\n\")" do
      assert WusheQu.spawn_message("毒蛇") ==
               "你弹了一曲，只听一阵嗤嗤做响，一条毒蛇从草丛中窜了出来。\n"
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
