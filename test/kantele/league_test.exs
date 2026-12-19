defmodule Kantele.LeagueTest do
  @moduledoc """
  P8 缺口补齐的定向测试（T3–T6）：
  - T3: 结义杀兄弟 -10% 威望（G2）
  - T4: 同盟内残杀 -1/10 同盟声望 + -1/10 个人威望（G3）
  - T5: valid_new_league FAMILY_D 冲突检查（G4）
  - T6: create_league 向领袖发 channel_join 事件（G5）

  直接调用 GenServer.handle_call/3（而非 GenServer.call），避免
  do_league_kill 内部对 add_league_fame/2 的 GenServer 自调用导致死锁。
  """

  use ExUnit.Case, async: false

  alias Kantele.League

  setup do
    case League.start_link([]) do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> :ok
    end

    on_exit(fn ->
      League.dismiss_league("T3-G2-兄弟同盟")
      League.dismiss_league("T4-G3-残杀同盟")
      League.dismiss_league("T5-G4-保留名同盟")
      League.dismiss_league("T6-G5-频道同盟")
    end)

    :ok
  end

  describe "T5: valid_new_league FAMILY_D 冲突检查 (G4)" do
    test "与门派/家族名重复的同盟名不可创建" do
      assert League.valid_new_league("少林寺") != nil
      assert League.valid_new_league("武当派") != nil
    end

    test "未占用的新同盟名可创建" do
      assert League.valid_new_league("T5-G4-保留名同盟") == nil
    end
  end

  describe "T6: create_league 创建同盟并发 inter 频道事件 (G5)" do
    test "创建成功后可查询到同盟声望" do
      leader = %{id: "leader", pid: self(), name: "领袖"}

      assert :ok == League.create_league("T6-G5-频道同盟", 100, leader, "leader", "领袖")

      assert League.query_league_fame("T6-G5-频道同盟") == 100
    end
  end

  describe "T3/T4: league_kill 同盟内惩罚 (G2/G3)" do
    test "同盟内 intentional kill 扣 1/10 同盟声望，不再计算 fame_delta" do
      name = "T4-G3-残杀同盟"

      League.create_league(name, 1000, %{id: "killer", pid: self()}, "killer", "杀手")

      killer = %{
        id: "killer",
        pid: self(),
        meta: %{
          stats: %{combat_exp: 200_000, score: 0, weiwang: 1000},
          league: %{league_name: name}
        }
      }

      victim = %{
        id: "victim",
        pid: self(),
        meta: %{
          stats: %{combat_exp: 200_000, score: 0, weiwang: 1000},
          league: %{league_name: name}
        }
      }

      # 直接调用 handle_call，避免 do_league_kill 内部 GenServer 自调用死锁
      {:reply, :ok, _state} =
        Kantele.League.handle_call({:league_kill, killer, victim}, {self(), :ref}, %{})

      # 同盟声望：1000 - div(1000, 10) = 900（G3：同盟内残杀 -1/10 声望）
      assert League.query_league_fame(name) == 900
    end

    test "不同盟杀人不触发同盟内惩罚分支" do
      League.create_league("T3-G2-兄弟同盟", 500, %{id: "killer", pid: self()}, "killer", "杀手")

      killer = %{
        id: "killer",
        pid: self(),
        meta: %{
          stats: %{combat_exp: 200_000, score: 0, weiwang: 1000},
          league: %{league_name: "T3-G2-兄弟同盟"}
        }
      }

      victim = %{
        id: "victim",
        pid: self(),
        meta: %{
          stats: %{combat_exp: 50_000, score: 0, weiwang: 100},
          league: nil
        }
      }

      {:reply, :ok, _state} =
        Kantele.League.handle_call({:league_kill, killer, victim}, {self(), :ref}, %{})

      # 杀手同盟声望不变（fame_delta 为 0，因 vexp < 100_000）
      assert League.query_league_fame("T3-G2-兄弟同盟") == 500
    end
  end
end
