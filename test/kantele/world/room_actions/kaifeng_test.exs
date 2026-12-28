defmodule Kantele.World.RoomActions.KaifengTest do
  @moduledoc """
  #59 kaifeng #7：藏剑楼/密室房间动作 handler 单元测试。

  对应 LPC：
  - d/kaifeng/hh_jianlou2.c::do_zou（走八卦练连环迷踪腿）
  - d/kaifeng/hh_jianlou3.c::do_think（参悟墙上剑法，练基本剑法）
  - d/kaifeng/hh_mishi.c::do_think（参悟墙上拳法，练基本拳脚）

  与 kaifeng_comments_test.exs 同款模式：plain-map 角色，直接调用 handler.run/2。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Kaifeng.HhJianlou2.Zou

  import Kalevala.Character.Conn, only: [put_character: 2]

  @jj2 "kaifeng:hh_jianlou2"
  @jj3 "kaifeng:hh_jianlou3"
  @mishi "kaifeng:hh_mishi"

  @jj3_module Kantele.World.RoomActions.Kaifeng.HhJianlou3.Think
  @mishi_module Kantele.World.RoomActions.Kaifeng.HhMishi.Think

  # ---- 注册表断言 ----

  test "RoomActionHandlers 注册了 kaifeng jj2 do_zou" do
    assert RoomActionHandlers.lookup(@jj2, "do_zou") ==
             {:ok, {Zou, :run}}
  end

  test "RoomActionHandlers 注册了 kaifeng jj3 do_think" do
    assert RoomActionHandlers.lookup(@jj3, "do_think") ==
             {:ok, {@jj3_module, :run}}
  end

  test "RoomActionHandlers 注册了 kaifeng mishi do_think" do
    assert RoomActionHandlers.lookup(@mishi, "do_think") ==
             {:ok, {@mishi_module, :run}}
  end

  # ---- 连接构造 ----

  defp base_conn(room_id) do
    base_conn(room_id, %{})
  end

  defp base_conn(room_id, stats) when is_map(stats) do
    vitals = %Vitals{qi: 100, jing: 200}

    %Conn{
      character: %Kalevala.Character{
        name: "测试者",
        room_id: room_id,
        meta: %PlayerMeta{
          stats: %Stats{skills: stats},
          combat: %Combat{},
          vitals: vitals,
          env: %{}
        },
        inventory: []
      },
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp set_qi(conn, qi) do
    character = conn.character
    vitals = %{character.meta.vitals | qi: qi}
    put_character(conn, %{character | meta: %{character.meta | vitals: vitals}})
  end

  defp set_jing(conn, jing) do
    character = conn.character
    vitals = %{character.meta.vitals | jing: jing}
    put_character(conn, %{character | meta: %{character.meta | vitals: vitals}})
  end

  defp set_combat_busy(conn) do
    character = conn.character
    combat = %Combat{character.meta.combat | busy: 1}
    put_character(conn, %{character | meta: %{character.meta | combat: combat}})
  end

  defp output(conn), do: Enum.map_join(conn.output, & &1.data)

  defp character_of(conn), do: conn.private.update_character || conn.character

  # =====================================================================
  # do_zou（藏剑楼二层：走八卦练连环迷踪腿）
  # =====================================================================

  describe "do_zou（hh_jianlou2）" do
    test "arg 非 bagua → 提示" do
      conn = base_conn(@jj2)
      result = Zou.run(conn, %{verb: "zou", trailing: "foo", room_id: @jj2})
      assert output(result) =~ "你要怎么走？"
    end

    test "忙碌中 → 提示" do
      conn = base_conn(@jj2, %{"lianhuan-mizongtui" => 50})
      conn = set_combat_busy(conn)
      result = Zou.run(conn, %{verb: "zou", trailing: "bagua", room_id: @jj2})
      assert output(result) =~ "你现在正忙着呢。"
    end

    test "连环迷踪腿 < 10 → 无效果" do
      conn = base_conn(@jj2, %{"lianhuan-mizongtui" => 5})
      result = Zou.run(conn, %{verb: "zou", trailing: "bagua", room_id: @jj2})
      assert output(result) =~ "似乎没什么效果"
    end

    test "连环迷踪腿 > 180 → 无法再提高" do
      conn = base_conn(@jj2, %{"lianhuan-mizongtui" => 200, "unarmed" => 200})
      result = Zou.run(conn, %{verb: "zou", trailing: "bagua", room_id: @jj2})
      assert output(result) =~ "已经不能再通过走八卦来提高了"
    end

    test "基本拳脚 < 连环迷踪腿 → 水平有限" do
      conn = base_conn(@jj2, %{"lianhuan-mizongtui" => 50, "unarmed" => 10})
      result = Zou.run(conn, %{verb: "zou", trailing: "bagua", room_id: @jj2})
      assert output(result) =~ "基本拳脚水平有限"
    end

    test "qi < 30 → 过于疲倦" do
      conn = base_conn(@jj2, %{"lianhuan-mizongtui" => 50, "unarmed" => 100})
      conn = set_qi(conn, 10)
      result = Zou.run(conn, %{verb: "zou", trailing: "bagua", room_id: @jj2})
      assert output(result) =~ "过于疲倦"
    end

    test "成功路径：扣 qi + 提升技能 + busy + 广播+私发" do
      conn = base_conn(@jj2, %{"lianhuan-mizongtui" => 50, "unarmed" => 100})
      result = Zou.run(conn, %{verb: "zou", trailing: "bagua", room_id: @jj2})

      # 私发文案
      assert output(result) =~ "有了新的理解"

      # 角色状态已更新（qi 扣 20）
      character = character_of(result)
      vitals = character.meta.vitals
      # 100 - 20
      assert Map.get(vitals, :qi) == 80
    end
  end

  # =====================================================================
  # do_think（藏剑楼三层：参悟墙上剑法，练基本剑法）
  # =====================================================================

  describe "do_think（hh_jianlou3，练剑法）" do
    test "arg 非 wall → 提示" do
      conn = base_conn(@jj3)
      result = @jj3_module.run(conn, %{verb: "think", trailing: "foo", room_id: @jj3})
      assert output(result) =~ "你要参悟什么？"
    end

    test "忙碌中 → 提示" do
      conn = base_conn(@jj3, %{"sword" => 100})
      conn = set_combat_busy(conn)
      result = @jj3_module.run(conn, %{verb: "think", trailing: "wall", room_id: @jj3})
      assert output(result) =~ "你现在正忙着呢。"
    end

    test "剑法 < 50 → 过于高深" do
      conn = base_conn(@jj3, %{"sword" => 10})
      result = @jj3_module.run(conn, %{verb: "think", trailing: "wall", room_id: @jj3})
      assert output(result) =~ "过于高深"
    end

    test "剑法 > 180 → 过于肤浅" do
      conn = base_conn(@jj3, %{"sword" => 200})
      result = @jj3_module.run(conn, %{verb: "think", trailing: "wall", room_id: @jj3})
      assert output(result) =~ "过于肤浅"
    end

    test "jing < 100 → 精神不济" do
      conn = base_conn(@jj3, %{"sword" => 100})
      conn = set_jing(conn, 50)
      result = @jj3_module.run(conn, %{verb: "think", trailing: "wall", room_id: @jj3})
      assert output(result) =~ "精神不济"
    end

    test "成功路径：扣 jing + 提升剑法 + busy + 广播+私发" do
      conn = base_conn(@jj3, %{"sword" => 100})
      result = @jj3_module.run(conn, %{verb: "think", trailing: "wall", room_id: @jj3})

      # 私发文案
      assert output(result) =~ "新的领悟"

      # 角色状态已更新（jing 扣 80）
      character = character_of(result)
      vitals = character.meta.vitals
      # 200 - 80
      assert Map.get(vitals, :jing) == 120
    end
  end

  # =====================================================================
  # do_think（密室：参悟墙上拳法，练基本拳脚）
  # =====================================================================

  describe "do_think（hh_mishi，练拳脚）" do
    test "arg 非 wall → 提示" do
      conn = base_conn(@mishi)
      result = @mishi_module.run(conn, %{verb: "think", trailing: "foo", room_id: @mishi})
      assert output(result) =~ "你要参悟什么？"
    end

    test "拳法 < 50 → 过于高深" do
      conn = base_conn(@mishi, %{"unarmed" => 10})
      result = @mishi_module.run(conn, %{verb: "think", trailing: "wall", room_id: @mishi})
      assert output(result) =~ "过于高深"
    end

    test "拳法 > 180 → 过于肤浅" do
      conn = base_conn(@mishi, %{"unarmed" => 200})
      result = @mishi_module.run(conn, %{verb: "think", trailing: "wall", room_id: @mishi})
      assert output(result) =~ "过于肤浅"
    end

    test "jing < 80 → 精力无法集中" do
      conn = base_conn(@mishi, %{"unarmed" => 100})
      conn = set_jing(conn, 50)
      result = @mishi_module.run(conn, %{verb: "think", trailing: "wall", room_id: @mishi})
      assert output(result) =~ "精力无法集中"
    end

    test "成功路径：扣 jing + 提升拳脚 + busy + 广播+私发" do
      conn = base_conn(@mishi, %{"unarmed" => 100})
      result = @mishi_module.run(conn, %{verb: "think", trailing: "wall", room_id: @mishi})

      # 私发文案
      assert output(result) =~ "新的领悟"

      # 角色状态已更新（jing 扣 50 + random(0..19)）
      character = character_of(result)
      vitals = character.meta.vitals
      jing = Map.get(vitals, :jing)
      # 至少扣了 50
      assert jing <= 200 - 50
      # 最多扣了 50+19
      assert jing > 200 - 50 - 19
    end
  end
end
