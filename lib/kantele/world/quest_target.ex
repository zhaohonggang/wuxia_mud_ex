defmodule Kantele.World.QuestTarget do
  @moduledoc """
  师门任务动态目标 NPC 的运行时位置注册表（消费侧索引）。

  对应 LPC `clone/misc/yinzongxiang.c::find_room()` 中：

      npc = find_living(quest["id"]);
      if (!npc) { ... 任务目标早就无影无踪了 ...; return 0; }
      room = environment(npc);
      destruct(this_object());
      return room;

  以及 LPC `adm/daemons/questd.c` 派发任务目标 NPC 时的
  `NPC_D->place_npc` / `NPC_D->random_move`（目标 NPC 会在各房间间游走）。

  LPC 是单进程内核对象表，`find_living(id)` 直接查全局 living 表，
  `environment(npc)` 拿它当前所在房间；EX 里 NPC 分散在各房间进程，
  没有全局「NPC id → 房间」索引。本模块集中提供该索引（与 `FingerD` /
  `Arena` 同款 `Kalevala.Cache` 受监督注册表）：

    - 生产侧派出 / 移动任务目标 NPC 时调用 `register/2`（`move/2` 为别名）；
    - 目标 NPC 消失 / 任务过期时调用 `unregister/1`；
    - `rideto npc` 消费侧调用 `find_room/1` 拿目标当前房间，等价于
      `find_living(quest["id"]) + environment(npc)`。

  ## 与生产侧缺口的分层

  本模块只提供「目标 id → 房间」的**运行时定位能力**（消费侧完整落地）。
  LPC `adm/daemons/questd.c` 那套「师门任务动态生成 `killed.c` 目标 NPC、
  写入 `quest/id`、定时 `random_move`」的生产侧派发子系统尚未在 EX 建模，
  另立正式迁移计划（见 `docs/师门任务动态目标NPC移植计划.zh-CN.md`）。
  待生产侧落地后，只需在 place_npc / random_move / destruct 处接入本模块即可，
  消费侧 `rideto npc` 无需改动。
  """

  use Kalevala.Cache

  @registry_key "quest_targets"

  @doc "登记（或刷新）任务目标 NPC 当前所在房间（对应 `NPC_D->place_npc`）。"
  def register(quest_id, room_id)
      when is_binary(quest_id) and quest_id != "" and is_binary(room_id) do
    put(@registry_key, Map.put(targets_map(), quest_id, room_id))
    :ok
  end

  def register(_, _), do: :ok

  @doc "任务目标 NPC 移动后更新房间（对应 `NPC_D->random_move`）。"
  def move(quest_id, room_id), do: register(quest_id, room_id)

  @doc "目标 NPC 消失 / 任务过期时注销（对应 `destruct(npc)`）。"
  def unregister(quest_id) when is_binary(quest_id) do
    put(@registry_key, Map.delete(targets_map(), quest_id))
    :ok
  end

  def unregister(_), do: :ok

  @doc "清空全部登记（测试清理用）。"
  def clear_all do
    put(@registry_key, %{})
    :ok
  end

  @doc """
  按 `quest["id"]` 查任务目标 NPC 当前所在房间。

  命中返回 `{:ok, room_id}`，否则 `:error`（对应 `find_living` 失败）。
  fail-safe：注册表未启动或异常时返回 `:error`，绝不把命令进程带崩。
  """
  def find_room(quest_id) when is_binary(quest_id) and quest_id != "" do
    case Map.fetch(targets_map(), quest_id) do
      {:ok, room_id} when is_binary(room_id) -> {:ok, room_id}
      _ -> :error
    end
  end

  def find_room(_), do: :error

  defp targets_map do
    case safe_get(@registry_key) do
      {:ok, map} when is_map(map) -> map
      _ -> %{}
    end
  end

  defp safe_get(key) do
    get(key)
  rescue
    _ -> :error
  catch
    _, _ -> :error
  end
end
