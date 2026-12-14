defmodule Kantele.World.PunishDaemonTest do
  @moduledoc """
  T2：PunishDaemon 扫描与筛选（对应 LPC adm/daemons/punishd.c）。

  覆盖：
  - 无在线角色 → 空结果
  - 巫师被过滤（不入屠戮/通缉列表）
  - 鬼魂被过滤
  - 无房间角色被过滤
  - 禁闭角色被过滤
  - PK 大赛进行中跳过扫描
  - boot_sync? 跳过扫描
  - need_punish：combat_exp >= 100_000 且 need_punish 非空 → 惩罚目标
  - need_punish：combat_exp < 100_000 → 不入惩罚列表
  - killer：combat_exp < 300_000 且在通缉名单 → 抓捕目标
  - killer：combat_exp >= 300_000 → 不入抓捕列表
  - 惩罚目标按 combat_exp 降序排列
  - scanned_at 返回天数
  """

  use ExUnit.Case, async: false

  alias Kantele.World.PunishDaemon

  # ---- 测试角色工厂 ----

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

  defp wizard(name, combat_exp, room_id) do
    %Kalevala.Character{
      id: "player:#{name}",
      name: name,
      pid: self(),
      room_id: room_id,
      attributes: %{"wiz_level" => 1},
      meta: %{stats: %{combat_exp: combat_exp}, env: %{}}
    }
  end

  defp ghost(name, combat_exp, room_id) do
    %Kalevala.Character{
      id: "player:#{name}",
      name: name,
      pid: self(),
      room_id: room_id,
      attributes: %{"wiz_level" => 0},
      meta: %{stats: %{combat_exp: combat_exp}, env: %{ghost: true}}
    }
  end

  defp no_room(name, combat_exp) do
    %Kalevala.Character{
      id: "player:#{name}",
      name: name,
      pid: self(),
      room_id: nil,
      attributes: %{"wiz_level" => 0},
      meta: %{stats: %{combat_exp: combat_exp}, env: %{}}
    }
  end

  defp need_punish(name, combat_exp, room_id) do
    %Kalevala.Character{
      id: "player:#{name}",
      name: name,
      pid: self(),
      room_id: room_id,
      attributes: %{"wiz_level" => 0},
      meta: %{
        stats: %{combat_exp: combat_exp},
        env: %{"combat/need_punish" => "这厮逼人太甚，真是岂有此理！"}
      }
    }
  end

  defp killer(name, combat_exp, room_id) do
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

    %{
      is_pking: fn -> Map.get(overrides, :is_pking, false) end,
      characters: fn -> Map.get(overrides, :characters, []) end,
      wizardp: fn _ -> Map.get(overrides, :wizardp, false) end,
      in_prison?: fn _ -> Map.get(overrides, :in_prison, false) end,
      wanted_killer_names: fn -> Map.get(overrides, :wanted, []) end
    }
  end

  defp start_daemon(opts) do
    name = :"punish_daemon_test_#{System.unique_integer([:positive])}"
    opts = Keyword.put_new(opts, :name, name)
    opts = Keyword.put_new(opts, :boot_sync?, false)
    {:ok, pid} = PunishDaemon.start_link(opts)
    pid
  end

  # ---- 测试 ----

  describe "scan/0 基础" do
    test "无在线角色 → 空结果" do
      daemon = start_daemon(deps: deps())

      result = PunishDaemon.scan(daemon)

      assert result.punish_targets == []
      assert result.catch_targets == []
      assert is_integer(result.scanned_at)
    end

    test "扫描后状态可通过 status/0 查询" do
      daemon = start_daemon(deps: deps())

      PunishDaemon.scan(daemon)
      status = PunishDaemon.status(daemon)

      assert is_integer(status.scanned_at)
      assert status.punish_targets == []
      assert status.catch_targets == []
    end
  end

  describe "门控过滤" do
    test "巫师被过滤（不入屠戮列表）" do
      daemon = start_daemon(deps: deps(characters: [wizard("巫师", 200_000, "z:room")]))

      result = PunishDaemon.scan(daemon)

      assert result.punish_targets == []
      assert result.catch_targets == []
    end

    test "巫师被过滤（不入通缉列表）" do
      daemon =
        start_daemon(
          deps:
            deps(
              characters: [killer("巫师杀手", 50_000, "z:room")],
              wizardp: fn _ -> true end,
              wanted: ["巫师杀手"]
            )
        )

      result = PunishDaemon.scan(daemon)

      assert result.catch_targets == []
    end

    test "鬼魂被过滤" do
      daemon = start_daemon(deps: deps(characters: [ghost("鬼魂", 150_000, "z:room")]))

      result = PunishDaemon.scan(daemon)

      assert result.punish_targets == []
      assert result.catch_targets == []
    end

    test "无房间角色被过滤" do
      daemon = start_daemon(deps: deps(characters: [no_room("无房", 150_000)]))

      result = PunishDaemon.scan(daemon)

      assert result.punish_targets == []
      assert result.catch_targets == []
    end

    test "禁闭角色被过滤" do
      daemon =
        start_daemon(
          deps: deps(characters: [need_punish("囚犯", 150_000, "z:room")], in_prison: true)
        )

      result = PunishDaemon.scan(daemon)

      assert result.punish_targets == []
    end
  end

  describe "PK 大赛跳过" do
    test "PK 大赛进行中 → 空结果" do
      daemon =
        start_daemon(
          deps:
            deps(
              is_pking: true,
              characters: [need_punish("屠戮者", 150_000, "z:room")]
            )
        )

      result = PunishDaemon.scan(daemon)

      assert result.punish_targets == []
      assert result.catch_targets == []
      assert result.scanned_at == nil
    end
  end

  describe "boot_sync? 跳过" do
    test "boot_sync? 为 true → 空结果" do
      daemon =
        start_daemon(
          deps: deps(characters: [need_punish("屠戮者", 150_000, "z:room")]),
          boot_sync?: true
        )

      result = PunishDaemon.scan(daemon)

      assert result.punish_targets == []
      assert result.catch_targets == []
    end

    test "boot_sync? 为 false → 正常扫描" do
      daemon =
        start_daemon(
          deps: deps(characters: [need_punish("屠戮者", 150_000, "z:room")]),
          boot_sync?: false
        )

      result = PunishDaemon.scan(daemon)

      assert length(result.punish_targets) == 1
    end
  end

  describe "need_punish 屠戮惩罚" do
    test "combat_exp >= 100_000 且 need_punish 非空 → 惩罚目标" do
      daemon = start_daemon(deps: deps(characters: [need_punish("屠戮者", 150_000, "z:room")]))

      result = PunishDaemon.scan(daemon)

      assert length(result.punish_targets) == 1
      {char, reason} = hd(result.punish_targets)
      assert char.name == "屠戮者"
      assert reason == "这厮逼人太甚，真是岂有此理！"
    end

    test "combat_exp < 100_000 且 need_punish 非空 → 不入惩罚列表" do
      low = %Kalevala.Character{
        id: "player:低",
        name: "低",
        pid: self(),
        room_id: "z:room",
        attributes: %{"wiz_level" => 0},
        meta: %{
          stats: %{combat_exp: 50_000},
          env: %{"combat/need_punish" => "这厮逼人太甚，真是岂有此理！"}
        }
      }

      daemon = start_daemon(deps: deps(characters: [low]))

      result = PunishDaemon.scan(daemon)

      assert result.punish_targets == []
    end

    test "combat_exp >= 100_000 但无 need_punish → 不入惩罚列表" do
      no_punish = %Kalevala.Character{
        id: "player:无惩",
        name: "无惩",
        pid: self(),
        room_id: "z:room",
        attributes: %{"wiz_level" => 0},
        meta: %{stats: %{combat_exp: 150_000}, env: %{}}
      }

      daemon = start_daemon(deps: deps(characters: [no_punish]))

      result = PunishDaemon.scan(daemon)

      assert result.punish_targets == []
    end

    test "惩罚目标按 combat_exp 降序排列" do
      daemon =
        start_daemon(
          deps:
            deps(
              characters: [
                need_punish("低", 100_000, "z:room"),
                need_punish("中", 200_000, "z:room"),
                need_punish("高", 300_000, "z:room")
              ]
            )
        )

      result = PunishDaemon.scan(daemon)

      names = Enum.map(result.punish_targets, fn {c, _} -> c.name end)
      assert names == ["高", "中", "低"]
    end

    test "混合角色：只有符合条件的入列表" do
      daemon =
        start_daemon(
          deps:
            deps(
              characters: [
                wizard("巫师", 500_000, "z:room"),
                ghost("鬼魂", 200_000, "z:room"),
                no_room("无房", 250_000),
                need_punish("合格屠戮者", 150_000, "z:room"),
                mortal("普通", 50_000)
              ]
            )
        )

      result = PunishDaemon.scan(daemon)

      assert length(result.punish_targets) == 1
      assert elem(hd(result.punish_targets), 0) |> Map.get(:name) == "合格屠戮者"
    end
  end

  describe "killer 通缉抓捕" do
    test "combat_exp < 300_000 且在通缉名单 → 抓捕目标" do
      daemon =
        start_daemon(deps: deps(characters: [killer("通缉犯", 50_000, "z:room")], wanted: ["通缉犯"]))

      result = PunishDaemon.scan(daemon)

      assert length(result.catch_targets) == 1
      assert hd(result.catch_targets).name == "通缉犯"
    end

    test "combat_exp >= 300_000 → 不入抓捕列表" do
      high_killer = %Kalevala.Character{
        id: "player:大侠",
        name: "大侠",
        pid: self(),
        room_id: "z:room",
        attributes: %{"wiz_level" => 0},
        meta: %{stats: %{combat_exp: 300_000}, env: %{}}
      }

      daemon = start_daemon(deps: deps(characters: [high_killer], wanted: ["大侠"]))

      result = PunishDaemon.scan(daemon)

      assert result.catch_targets == []
    end

    test "不在通缉名单 → 不入抓捕列表" do
      daemon =
        start_daemon(deps: deps(characters: [killer("普通", 50_000, "z:room")], wanted: ["其他人"]))

      result = PunishDaemon.scan(daemon)

      assert result.catch_targets == []
    end

    test "通缉名单为空 → 无抓捕目标" do
      daemon = start_daemon(deps: deps(characters: [killer("无名", 50_000, "z:room")], wanted: []))

      result = PunishDaemon.scan(daemon)

      assert result.catch_targets == []
    end
  end

  describe "scan_result 字段" do
    test "scanned_at 为当天天数" do
      daemon = start_daemon(deps: deps())

      result = PunishDaemon.scan(daemon)

      expected = div(System.system_time(:second), 86_400)
      assert result.scanned_at == expected
    end
  end
end
