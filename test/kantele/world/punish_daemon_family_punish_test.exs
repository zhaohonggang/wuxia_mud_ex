defmodule Kantele.World.PunishDaemonFamilyPunishTest do
  @moduledoc """
  Task #4 T6：门派追杀 family_punish 定向测试（对应 LPC punishd.c::family_punish）。

  覆盖 daemon 的筛选/派发规则，以及 family/punish_clear 在玩家与 NPC 两侧的落地。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Event
  alias Kantele.Character.{Events, NonPlayerEvents, PlayerMeta, Stats}
  alias Kantele.World.PunishDaemon

  # ---- helpers ----

  defp target(opts) do
    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player:traitor"),
      name: Keyword.get(opts, :name, "叛徒"),
      room_id: Keyword.get(opts, :room_id, "z:room"),
      pid: Keyword.get(opts, :pid, self()),
      attributes: %{"wiz_level" => 0},
      meta: %PlayerMeta{
        env: Keyword.get(opts, :env, %{}),
        stats: %Stats{combat_exp: Keyword.get(opts, :exp, 150_000)}
      }
    }
  end

  defp deps(overrides) do
    overrides = Map.new(overrides)
    test = self()
    characters = Map.get(overrides, :characters, [])

    %{
      is_pking: fn -> false end,
      characters: fn -> characters end,
      wizardp: fn _ -> false end,
      in_prison?: fn _ -> false end,
      wanted_killer_names: fn -> [] end,
      no_fight?: fn room_id -> room_id in Map.get(overrides, :no_fight_rooms, []) end,
      active_punishers: fn -> Map.get(overrides, :active_punishers, []) end,
      dispatch_family_punisher: fn target, family, punisher_id ->
        send(test, {:family_dispatch, target.id, family, punisher_id})
      end,
      dispatch_catcher: fn _target -> :ok end
    }
  end

  defp start_daemon(deps) do
    name = :"punish_daemon_family_test_#{System.unique_integer([:positive])}"
    {:ok, pid} = PunishDaemon.start_link(name: name, deps: deps)
    pid
  end

  defp current_character(conn), do: conn.private.update_character || conn.character

  # ---- daemon 筛选与派发 ----

  describe "family_punish/2 筛选与派发" do
    test "LPC 精确键 少林寺 派发对应惩罚者（不是把 少林派 误当有效门派）" do
      target =
        target(
          env: %{
            betrayer: %{
              "少林寺" => 1,
              times: 1
            }
          }
        )

      PunishDaemon.scan(start_daemon(deps(characters: [target])))

      assert_received {
        :family_dispatch,
        "player:traitor",
        "少林寺",
        "punisher_shaolin_fangsheng"
      }
    end

    test "无对应惩罚者时按 LPC 直接清理背叛记录（少林派历史键）" do
      target =
        target(
          env: %{
            betrayer: %{
              "少林派" => 2,
              times: 2
            }
          }
        )

      PunishDaemon.scan(start_daemon(deps(characters: [target])))

      assert_received %Event{
        topic: "family/punish_clear",
        data: %{family: "少林派", count: 2}
      }

      refute_received {:family_dispatch, _, _, _}
    end

    test "活跃惩罚者实例被排除（对应 LPC find_object 过滤）" do
      target =
        target(
          env: %{
            betrayer: %{
              "武当派" => 1,
              times: 1
            }
          }
        )

      deps =
        deps(
          characters: [target],
          active_punishers: ["punisher_wudang_chongxu"]
        )

      PunishDaemon.scan(start_daemon(deps))

      refute_received {:family_dispatch, _, _, _}
      refute_received %Event{topic: "family/punish_clear"}
    end

    test "no_fight 房间中的玩家被跳过" do
      target =
        target(
          env: %{
            betrayer: %{
              "武当派" => 1,
              times: 1
            }
          }
        )

      deps = deps(characters: [target], no_fight_rooms: ["z:room"])

      PunishDaemon.scan(start_daemon(deps))

      refute_received {:family_dispatch, _, _, _}
      refute_received %Event{topic: "family/punish_clear"}
    end

    test "combat_exp < 100000 的玩家被跳过" do
      target =
        target(
          exp: 99_999,
          env: %{
            betrayer: %{
              "武当派" => 1,
              times: 1
            }
          }
        )

      PunishDaemon.scan(start_daemon(deps(characters: [target])))

      refute_received {:family_dispatch, _, _, _}
    end

    test "betrayer 的 times 键被跳过" do
      target = target(env: %{betrayer: %{times: 1}})

      PunishDaemon.scan(start_daemon(deps(characters: [target])))

      refute_received {:family_dispatch, _, _, _}
      refute_received %Event{topic: "family/punish_clear"}
    end

    test "同一玩家同一轮只派发一个门派惩罚者（LPC break）" do
      target =
        target(
          env: %{
            betrayer: %{
              "武当派" => 1,
              "华山派" => 1,
              times: 2
            }
          }
        )

      PunishDaemon.scan(start_daemon(deps(characters: [target])))

      assert_received {:family_dispatch, "player:traitor", family, punisher_id}
      assert family in ["武当派", "华山派"]

      expected = %{
        "武当派" => "punisher_wudang_chongxu",
        "华山派" => "punisher_huashan_murenqing"
      }

      assert punisher_id == Map.fetch!(expected, family)
      refute_received {:family_dispatch, _, _, _}
    end
  end

  # ---- 目标侧事件落地 ----

  describe "family/punish_clear 事件" do
    test "times 归零则删除整个 betrayer，并累加 detach" do
      character =
        target(
          env: %{
            detach: %{"少林派" => 1, times: 1},
            betrayer: %{"少林派" => 2, times: 2}
          }
        )

      result =
        build_conn(character)
        |> Events.call(%Event{
          topic: "family/punish_clear",
          data: %{family: "少林派", count: 2}
        })

      env = current_character(result).meta.env
      refute Map.has_key?(env, :betrayer)
      refute Map.has_key?(env, "betrayer")

      assert env[:detach]["少林派"] == 2
      assert env[:detach][:times] == 2
    end

    test "times 未归零只清该门派，保留其余背叛记录" do
      character =
        target(
          env: %{
            betrayer: %{"武当派" => 1, "华山派" => 3, times: 4}
          }
        )

      result =
        build_conn(character)
        |> Events.call(%Event{
          topic: "family/punish_clear",
          data: %{family: "武当派", count: 1}
        })

      betrayer = current_character(result).meta.env[:betrayer]
      refute Map.has_key?(betrayer, "武当派")
      assert betrayer["华山派"] == 3
      assert betrayer[:times] == 3
    end

    test "NPC 侧也路由同一清理事件" do
      character =
        target(
          env: %{
            betrayer: %{"少林派" => 1, times: 1}
          }
        )

      result =
        build_conn(character)
        |> NonPlayerEvents.call(%Event{
          topic: "family/punish_clear",
          data: %{family: "少林派", count: 1}
        })

      assert current_character(result).meta.env |> Map.has_key?(:betrayer) == false
    end

    test "保持字符串 times 键不双写 atom 键" do
      character =
        target(
          env: %{
            betrayer: %{"少林派" => 2, "times" => 2}
          }
        )

      result =
        build_conn(character)
        |> Events.call(%Event{
          topic: "family/punish_clear",
          data: %{family: "少林派", count: 2}
        })

      env = current_character(result).meta.env
      refute Map.has_key?(env, "betrayer")
      refute Map.has_key?(env, :betrayer)
    end
  end
end
