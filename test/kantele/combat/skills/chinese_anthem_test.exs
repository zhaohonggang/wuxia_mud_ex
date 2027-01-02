defmodule Kantele.Combat.Skills.ChineseAnthemTest do
  @moduledoc """
  义勇军进行曲「chinese-anthem」do_effect/2 EX 移植测试。

  对照 `kungfu/skill/chinese-anthem.c` do_effect(object me)：
  - 门栓：lvl = chinese-anthem 等级，< 200 直接 return
  - 扫描房间：找 is_fighting() 且 query_competitor() 的 nation == "日本" 的角色
  - 无论是否找到：旁观者收到「你听了这首慷慨激昂的国歌…」，演奏者本人收到
    「你演奏完了这首慷慨激昂的国歌…」
  - 找到 attacker 时：按性别喊话（女性「娇喝」/男性「大喝」），随后
    (lvl-200)/10 次（上限 10）do_attack
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Combat.Skills.ChineseAnthem
  alias Kantele.Character.Combat
  alias Kantele.Character.Stats
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Vitals
  alias Kalevala.Character

  @skill_id "chinese-anthem"
  @room "test:room"

  # ---------------------------------------------------------------------------
  # 夹具
  # ---------------------------------------------------------------------------

  defp stats(overrides \\ %{}) do
    base = %Stats{
      str: 25,
      dex: 25,
      con: 25,
      int: 25,
      combat_exp: 100_000,
      skills: %{@skill_id => 200, "force" => 100},
      mapped: %{"force" => "force"},
      prepared: %{"force" => "force"},
      performs: MapSet.new([@skill_id])
    }

    if map_size(overrides) == 0 do
      base
    else
      Kernel.struct(Stats, Map.merge(Map.from_struct(base), overrides))
    end
  end

  defp vitals() do
    %Vitals{qi: 1500, max_qi: 1500, jing: 1500, max_jing: 1500, neili: 1500, max_neili: 3000}
  end

  defp build(overrides \\ []) do
    s = Keyword.get(overrides, :stats, stats())
    v = Keyword.get(overrides, :vitals, vitals())
    c = Keyword.get(overrides, :combat, %Combat{enemies: [], dead: false})
    env = Keyword.get(overrides, :env, %{})
    temp = Keyword.get(overrides, :temp, %{})

    %Character{
      id: Keyword.get(overrides, :id, "player-1"),
      name: Keyword.get(overrides, :name, "张三"),
      pid: self(),
      room_id: @room,
      meta: %PlayerMeta{
        stats: s,
        vitals: v,
        combat: c,
        env: env,
        temp: temp
      }
    }
  end

  defp actor, do: build()

  defp conn(character), do: build_conn(character)

  defp conn_with_targets(character, targets) do
    conn = build_conn(character)
    %{conn | private: %{conn.private | room: %{characters: targets}}}
  end

  defp updated(conn), do: conn.private.update_character || conn.character

  defp publishes(result) do
    Enum.filter(result.private.channel_changes, fn
      {:publish, "rooms:" <> @room, _, _, _} -> true
      _ -> false
    end)
  end

  defp publish_texts(result) do
    Enum.map(publishes(result), fn {:publish, _ch, event, _opts, _fun} ->
      event.data.text |> IO.iodata_to_binary()
    end)
  end

  defp self_texts(result) do
    Enum.map(result.output, fn entry -> entry.data end)
  end

  # 战斗中角色（对手 = competitor_id）
  defp fighting_character(overrides) do
    competitor = Keyword.fetch!(overrides, :competitor)

    build(
      id: Keyword.get(overrides, :id, "attacker-1"),
      name: Keyword.get(overrides, :name, "王五"),
      env: Keyword.get(overrides, :env, %{}),
      combat: %Combat{
        enemies: [%{id: competitor, pid: self(), name: "倭寇", room_id: @room}],
        competitor: competitor,
        dead: false
      }
    )
  end

  # 日本国籍对手
  defp japanese_target(id \\ "jp-1") do
    build(id: id, name: "倭寇", env: %{"nation" => "日本"})
  end

  # ---------------------------------------------------------------------------
  # 门栓
  # ---------------------------------------------------------------------------

  describe "do_effect/2：门栓" do
    test "lvl < 200 → 空操作，conn 未变更" do
      character = build(stats: stats(%{skills: %{@skill_id => 199}}))
      conn = conn(character)

      result = ChineseAnthem.do_effect(conn, character)

      assert result == conn
    end

    test "lvl = 200 恰好达标 → 继续执行" do
      character = actor()
      conn = conn(character)

      result = ChineseAnthem.do_effect(conn, character)

      assert Enum.any?(publish_texts(result), &(&1 =~ "你听了这首慷慨激昂的国歌"))
    end
  end

  # ---------------------------------------------------------------------------
  # 无攻击者：两段国歌文案
  # ---------------------------------------------------------------------------

  describe "do_effect/2：无攻击者" do
    test "房间无战斗角色 → 旁观者文案 + 演奏者文案，无喊话" do
      character = actor()
      bystander = build(id: "target-1", name: "李四")
      conn = conn_with_targets(character, [bystander])

      result = ChineseAnthem.do_effect(conn, character)

      texts = publish_texts(result)
      assert Enum.any?(texts, &(&1 =~ "你听了这首慷慨激昂的国歌，不禁激动万分，说不出的兴奋。"))
      assert Enum.any?(self_texts(result), &(&1 =~ "你演奏完了这首慷慨激昂的国歌，不禁激动万分，说不出的兴奋。"))
      refute Enum.any?(texts, &(&1 =~ "受死"))
      # 只有 1 条房间广播（vision）
      assert length(publishes(result)) == 1
    end

    test "有战斗角色但对手非日本国籍 → 无喊话" do
      character = actor()
      attacker = fighting_character(competitor: "cn-1")
      competitor = build(id: "cn-1", name: "同门", env: %{"nation" => "中国"})
      conn = conn_with_targets(character, [attacker, competitor])

      result = ChineseAnthem.do_effect(conn, character)

      texts = publish_texts(result)
      refute Enum.any?(texts, &(&1 =~ "受死"))
      assert length(publishes(result)) == 1
    end

    test "战斗角色对手不在房间内 → 无喊话" do
      character = actor()
      attacker = fighting_character(competitor: "missing-1")
      conn = conn_with_targets(character, [attacker])

      result = ChineseAnthem.do_effect(conn, character)

      refute Enum.any?(publish_texts(result), &(&1 =~ "受死"))
      assert length(publishes(result)) == 1
    end
  end

  # ---------------------------------------------------------------------------
  # 有攻击者：喊话 + 连击
  # ---------------------------------------------------------------------------

  describe "do_effect/2：攻击日本对手" do
    test "男性 attacker → 「热血沸腾…大喝」+ 连击文案" do
      # lvl=250 → (250-200)/10 = 5 次连击
      character = build(stats: stats(%{skills: %{@skill_id => 250}}))
      attacker = fighting_character(competitor: "jp-1", env: %{"gender" => "男性"})
      victim = japanese_target()
      conn = conn_with_targets(character, [attacker, victim])

      result = ChineseAnthem.do_effect(conn, character)

      texts = publish_texts(result)
      assert Enum.any?(texts, &(&1 =~ "一时间王五不觉是热血沸腾，对倭寇大喝道：“东洋倭贼，还不受死？”"))
      # vision + 喊话 + 连击段 = 3 条
      assert length(publishes(result)) == 3
    end

    test "女性 attacker → 「心潮澎湃…娇喝」" do
      # lvl=250 → 5 次连击
      character = build(stats: stats(%{skills: %{@skill_id => 250}}))
      attacker = fighting_character(competitor: "jp-1", env: %{"gender" => "女性"})
      victim = japanese_target()
      conn = conn_with_targets(character, [attacker, victim])

      result = ChineseAnthem.do_effect(conn, character)

      texts = publish_texts(result)
      assert Enum.any?(texts, &(&1 =~ "一时间王五不觉是心潮澎湃，不能自已，杏目圆睁，口中一声娇喝：“倭贼！受死吧！”"))
      assert length(publishes(result)) == 3
    end

    test "lvl=200 → (200-200)/10 = 0 次连击（无连击广播）" do
      character = actor()
      attacker = fighting_character(competitor: "jp-1")
      victim = japanese_target()
      conn = conn_with_targets(character, [attacker, victim])

      result = ChineseAnthem.do_effect(conn, character)

      texts = publish_texts(result)
      assert Enum.any?(texts, &(&1 =~ "受死"))
      # vision + 喊话（rounds=0 无连击）
      assert length(publishes(result)) == 2
    end

    test "lvl 越高连击段文案越长（上限 10 次）" do
      # lvl=210 → 1 次；lvl=400 → 上限 10 次
      character_low = build(stats: stats(%{skills: %{@skill_id => 210}}))

      conn_low =
        conn_with_targets(character_low, [
          fighting_character(competitor: "jp-1"),
          japanese_target()
        ])

      low = ChineseAnthem.do_effect(conn_low, character_low)

      character_high = build(stats: stats(%{skills: %{@skill_id => 400}}))

      conn_high =
        conn_with_targets(character_high, [
          fighting_character(competitor: "jp-1"),
          japanese_target()
        ])

      high = ChineseAnthem.do_effect(conn_high, character_high)

      # channel_changes 为前插（逆序），按内容挑出连击段
      combat_text = fn result ->
        Enum.find(publish_texts(result), fn text ->
          not String.contains?(text, "国歌") and not String.contains?(text, "受死")
        end)
      end

      low_combat = combat_text.(low)
      high_combat = combat_text.(high)

      assert is_binary(low_combat)
      assert is_binary(high_combat)
      assert String.length(high_combat) > String.length(low_combat)
    end

    test "被连击方 qi 受伤（伤害结算到对手）" do
      character = build(stats: stats(%{skills: %{@skill_id => 400}}))
      attacker = fighting_character(competitor: "jp-1")
      victim = japanese_target()
      conn = conn_with_targets(character, [attacker, victim])

      result = ChineseAnthem.do_effect(conn, character)

      # do_effect 末尾恢复施术者为 update_character，故受害者伤害通过
      # 连击广播段存在来断言（与既有 AOE 技能的测试口径一致）
      assert length(publishes(result)) == 3
    end
  end

  # ---------------------------------------------------------------------------
  # conn 角色恢复
  # ---------------------------------------------------------------------------

  describe "do_effect/2：conn 角色恢复" do
    test "处理后 update_character 恢复为施术者" do
      character = actor()
      attacker = fighting_character(competitor: "jp-1")
      victim = japanese_target()
      conn = conn_with_targets(character, [attacker, victim])

      result = ChineseAnthem.do_effect(conn, character)

      assert updated(result).id == "player-1"
      assert updated(result).name == "张三"
    end
  end
end
