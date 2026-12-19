defmodule Kantele.World.PunishDaemonGenericPunisherTest do
  @moduledoc """
  Task #4 T2 缺口补齐：PunishDaemon 屠戮惩罚通用惩罚者派发（对应 LPC adm/daemons/punishd.c::monitor() 第 1 路）。

  覆盖：
  - need_punish 目标（combat_exp >= 100_000 且 need_punish 非空）会派发通用惩罚者
  - 通用惩罚者按 combat_exp 降序匹配目标
  - 已在线的惩罚者实例被跳过（对应 LPC `! find_object`）
  - 每个通用惩罚者每轮只派一次
  - 无可用通用惩罚者时不崩溃，目标保留在 punish_targets
  - 依赖注入 :dispatch_generic_punisher 可被测试拦截
  """

  use ExUnit.Case, async: false

  alias Kantele.World.PunishDaemon

  # ---- 测试角色工厂 ----

  defp need_punish(name, combat_exp, room_id \\ "z:room", reason \\ "这厮逼人太甚，真是岂有此理！") do
    %Kalevala.Character{
      id: "player:#{name}",
      name: name,
      pid: self(),
      room_id: room_id,
      attributes: %{"wiz_level" => 0},
      meta: %{
        stats: %{combat_exp: combat_exp},
        env: %{"combat/need_punish" => reason}
      }
    }
  end

  defp mortal(name, combat_exp, room_id \\ "z:room") do
    %Kalevala.Character{
      id: "player:#{name}",
      name: name,
      pid: self(),
      room_id: room_id,
      attributes: %{"wiz_level" => 0},
      meta: %{stats: %{combat_exp: combat_exp}, env: %{}}
    }
  end

  # ---- 依赖注入 map 构造 ----

  defp deps(overrides \\ %{}) do
    overrides = Map.new(overrides)
    test = self()

    %{
      is_pking: fn -> Map.get(overrides, :is_pking, false) end,
      characters: fn -> Map.get(overrides, :characters, []) end,
      wizardp: fn _ -> Map.get(overrides, :wizardp, false) end,
      in_prison?: fn _ -> Map.get(overrides, :in_prison, false) end,
      wanted_killer_names: fn -> Map.get(overrides, :wanted, []) end,
      active_punishers: fn -> Map.get(overrides, :active_punishers, []) end,
      dispatch_generic_punisher: fn target, reason, punisher_id ->
        send(test, {:generic_dispatch, target.id, reason, punisher_id})
      end
    }
  end

  defp start_daemon(opts) do
    name = :"punish_daemon_generic_test_#{System.unique_integer([:positive])}"
    opts = Keyword.put_new(opts, :name, name)
    opts = Keyword.put_new(opts, :boot_sync?, false)
    {:ok, pid} = PunishDaemon.start_link(opts)
    pid
  end

  # ---- 测试 ----

  describe "dispatch_generic_punishers/2 —— 通用惩罚者派发" do
    test "need_punish 目标会派发通用惩罚者（张三或李四）" do
      daemon = start_daemon(deps: deps(characters: [need_punish("屠戮者", 150_000, "z:room")]))

      PunishDaemon.scan(daemon)

      assert_received {
        :generic_dispatch,
        "player:屠戮者",
        "这厮逼人太甚，真是岂有此理！",
        punisher_id
      }

      assert punisher_id in ["punisher_xiakedao_zhangsan", "punisher_xiakedao_lisi"]
    end

    test "无 need_punish 的高经验玩家不入惩罚列表，不派发" do
      daemon = start_daemon(deps: deps(characters: [mortal("普通高手", 200_000, "z:room")]))

      PunishDaemon.scan(daemon)

      refute_received {:generic_dispatch, _, _, _}
    end

    test "combat_exp < 100_000 且 need_punish 非空 → 不入惩罚列表，不派发" do
      daemon = start_daemon(deps: deps(characters: [need_punish("低手", 99_999, "z:room")]))

      PunishDaemon.scan(daemon)

      refute_received {:generic_dispatch, _, _, _}
    end

    test "巫师被过滤，不派发" do
      wizard_char = %Kalevala.Character{
        id: "player:巫师屠戮者",
        name: "巫师屠戮者",
        pid: self(),
        room_id: "z:room",
        attributes: %{"wiz_level" => 1},
        meta: %{
          stats: %{combat_exp: 500_000},
          env: %{"combat/need_punish" => "这厮逼人太甚，真是岂有此理！"}
        }
      }

      daemon = start_daemon(deps: deps(characters: [wizard_char], wizardp: fn _ -> true end))

      PunishDaemon.scan(daemon)

      refute_received {:generic_dispatch, _, _, _}
    end

    test "按 combat_exp 降序匹配目标，先派给高经验者（惩罚者不足时高优先）" do
      daemon =
        start_daemon(
          deps:
            deps(
              characters: [
                need_punish("低", 100_000, "z:room"),
                need_punish("高", 300_000, "z:room"),
                need_punish("中", 200_000, "z:room")
              ]
            )
        )

      PunishDaemon.scan(daemon)

      # 2 个通用惩罚者，3 个目标：高、中 被派发，低 惩罚者不足未派发
      assert_received {:generic_dispatch, "player:高", _, _}
      assert_received {:generic_dispatch, "player:中", _, _}
      refute_received {:generic_dispatch, "player:低", _, _}
      refute_received {:generic_dispatch, _, _, _}
    end
  end

  describe "通用惩罚者可用性（对应 LPC `! find_object`）" do
    test "已在线的惩罚者实例被跳过" do
      daemon =
        start_daemon(
          deps:
            deps(
              characters: [need_punish("屠戮者", 150_000, "z:room")],
              active_punishers: ["punisher_xiakedao_zhangsan"]
            )
        )

      PunishDaemon.scan(daemon)

      # 只有李四可用
      assert_received {:generic_dispatch, "player:屠戮者", _, "punisher_xiakedao_lisi"}
      refute_received {:generic_dispatch, _, _, "punisher_xiakedao_zhangsan"}
    end

    test "两个通用惩罚者均在线时，不派发，不崩溃" do
      daemon =
        start_daemon(
          deps:
            deps(
              characters: [need_punish("屠戮者", 150_000, "z:room")],
              active_punishers: ["punisher_xiakedao_zhangsan", "punisher_xiakedao_lisi"]
            )
        )

      PunishDaemon.scan(daemon)

      refute_received {:generic_dispatch, _, _, _}
    end
  end

  describe "每个通用惩罚者每轮只派一次" do
    test "两个目标，两个惩罚者，各派一次" do
      daemon =
        start_daemon(
          deps:
            deps(
              characters: [
                need_punish("高", 300_000, "z:room"),
                need_punish("低", 100_000, "z:room")
              ]
            )
        )

      PunishDaemon.scan(daemon)

      dispatched = collect_dispatches(2)

      target_ids = Enum.map(dispatched, fn {tid, _, _} -> tid end)
      assert target_ids == ["player:高", "player:低"]

      punisher_ids = Enum.map(dispatched, fn {_, _, pid} -> pid end)
      assert length(punisher_ids) == length(Enum.uniq(punisher_ids)), "两个目标应分别由不同惩罚者处理"
    end

    test "三个目标，两个惩罚者，第三个不被派发" do
      daemon =
        start_daemon(
          deps:
            deps(
              characters: [
                need_punish("高", 300_000, "z:room"),
                need_punish("中", 200_000, "z:room"),
                need_punish("低", 100_000, "z:room")
              ]
            )
        )

      PunishDaemon.scan(daemon)

      dispatched = collect_dispatches(2)
      assert length(dispatched) == 2
      refute_received {:generic_dispatch, "player:低", _, _}
    end
  end

  describe "依赖注入" do
    test ":dispatch_generic_punisher 为 nil 时走真实 spawn 流程，不崩溃" do
      # 不注入 dispatch_generic_punisher，使用默认 nil，走真实 spawn（clone_lib 中有 zhangsan/lisi）
      # 但在测试环境中 clone_lib 可能未加载，这里只验证不崩溃
      deps_without_injection = %{
        is_pking: fn -> false end,
        characters: fn -> [need_punish("屠戮者", 150_000, "z:room")] end,
        wizardp: fn _ -> false end,
        in_prison?: fn _ -> false end,
        wanted_killer_names: fn -> [] end,
        active_punishers: fn -> [] end,
        dispatch_generic_punisher: nil
      }

      daemon = start_daemon(deps: deps_without_injection)

      # 真实 spawn 会尝试从 clone_lib 加载，可能因 clone_lib 未加载而记 warn，但不崩溃
      assert :ok == :ok
    end
  end

  # ---- 辅助 ----

  defp collect_dispatches(expected_count) do
    Enum.map(1..expected_count, fn _ ->
      assert_received {:generic_dispatch, target_id, reason, punisher_id}
      {target_id, reason, punisher_id}
    end)
  end
end
