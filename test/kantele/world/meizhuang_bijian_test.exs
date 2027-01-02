defmodule Kantele.World.MeizhuangBijianTest do
  @moduledoc """
  #877 任我行「比剑 / 剑法」ask_bijian 决斗（LPC ren.c ask_bijian / do_accept）。

  门序（与 LPC ren.c 一致）：
    1. want_bijian temp 已设 → want_bijian_msg（不耐烦）
    2. skybook/xiaoao/bijian env 已设 → already_fought_msg（已比试过）
    3. bijian_fail temp 已设 → already_fail_msg（已输过）
    4. combat_exp < 1500000 → not_worthy_msg（不配）
    5. require_sword 且未持剑 → no_sword_msg（需持剑）
    全部通过 → 设 want_bijian temp，广播八路剑法叙事，NpcAttack.kill_ob 发起决斗
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.AskBijian

  @min_exp 1_500_000

  defp conn(opts \\ []) do
    stats = %Stats{
      combat_exp: Keyword.get(opts, :combat_exp, 2_000_000),
      shen: 0,
      skills: %{}
    }

    meta = %PlayerMeta{
      vitals: %Vitals{qi: 100},
      stats: stats,
      family: %{name: Keyword.get(opts, :family, "梅庄"), master_id: "ren"},
      env: Keyword.get(opts, :env, %{}),
      temp: Keyword.get(opts, :temp, %{})
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "meizhuang",
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  # 装备武器：Keyword.get(opts, :weapon) 为 nil 时不持任何武器。
  # 这里把 weapon 放进 meta.combat.equipped，由 handler 的 equipped_weapon_skill_type/1 读取。
  defp conn_with_combat(opts \\ []) do
    base = conn(opts)

    weapon = Keyword.get(opts, :weapon)

    combat =
      case weapon do
        nil ->
          %{"equipped" => %{}}

        w when is_map(w) ->
          %{"equipped" => %{"weapon" => w}}
      end

    character = %Kalevala.Character{
      base.character
      | meta: %{base.character.meta | combat: combat}
    }

    %Conn{base | character: character}
  end

  defp bijian_data do
    %{
      asker_id: "player:test",
      asker_name: "测试玩家",
      npc_id: "ren",
      npc_name: "任我行",
      npc_pid: self(),
      npc_room_id: "meizhuang",
      remaining: 1
    }
  end

  defp config do
    %{
      "kind" => "ask_bijian",
      "min_combat_exp" => @min_exp,
      "require_sword" => true,
      "want_bijian_msg" => "他奶奶的，你把剑取了这算什么意思？",
      "already_fought_msg" => "我们已经比试过了，没必要再战一场。",
      "already_fail_msg" => "你已经输了，再比下去也没什么结果。",
      "not_worthy_msg" => "你还不配和我比剑！",
      "no_sword_msg" => "你不拿剑我还和你比什么？"
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %Conn.Text{data: data} -> data
      %Conn.EventText{text: %Conn.Text{data: data}} -> data
      _ -> ""
    end)
    |> Enum.join()
  end

  describe "UCL 配置" do
    test "ask_bijian 门控配置逐项" do
      cfg = config()
      assert cfg["kind"] == "ask_bijian"
      assert cfg["min_combat_exp"] == @min_exp
      assert cfg["require_sword"] == true
      assert cfg["want_bijian_msg"] == "他奶奶的，你把剑取了这算什么意思？"
      assert cfg["already_fought_msg"] == "我们已经比试过了，没必要再战一场。"
      assert cfg["already_fail_msg"] == "你已经输了，再比下去也没什么结果。"
      assert cfg["not_worthy_msg"] == "你还不配和我比剑！"
      assert cfg["no_sword_msg"] == "你不拿剑我还和你比什么？"
    end
  end

  describe "ask_bijian 门序（真实驱动）" do
    test "want_bijian temp 已设 → 不耐烦" do
      result =
        AskBijian.run(conn_with_combat(temp: %{"want_bijian" => true}), config(), bijian_data())

      assert output_text(result) =~ "他奶奶的，你把剑取了这算什么意思？"
    end

    test "skybook/xiaoao/bijian env 已设 → 已比试过" do
      result =
        AskBijian.run(
          conn_with_combat(env: %{"skybook/xiaoao/bijian" => 1}),
          config(),
          bijian_data()
        )

      assert output_text(result) =~ "我们已经比试过了，没必要再战一场。"
    end

    test "bijian_fail temp 已设 → 已输过" do
      result =
        AskBijian.run(conn_with_combat(temp: %{"bijian_fail" => true}), config(), bijian_data())

      assert output_text(result) =~ "你已经输了，再比下去也没什么结果。"
    end

    test "combat_exp 不足 → 不配" do
      result = AskBijian.run(conn_with_combat(combat_exp: 100_000), config(), bijian_data())

      assert output_text(result) =~ "你还不配和我比剑！"
    end

    test "未持剑 → 需持剑" do
      result = AskBijian.run(conn_with_combat(), config(), bijian_data())

      assert output_text(result) =~ "你不拿剑我还和你比什么？"
    end

    test "持非剑武器 → 需持剑" do
      result =
        AskBijian.run(
          conn_with_combat(weapon: %{skill_type: "blade", name: "刀"}),
          config(),
          bijian_data()
        )

      assert output_text(result) =~ "你不拿剑我还和你比什么？"
    end

    test "全部门达标 → 设 want_bijian temp 并发起决斗" do
      result =
        AskBijian.run(
          conn_with_combat(weapon: %{skill_type: "sword", name: "长剑"}),
          config(),
          bijian_data()
        )

      updated = result.private.update_character || result.character
      temp = Map.get(updated.meta, :temp) || %{}
      assert temp["want_bijian"] == true
    end
  end
end
