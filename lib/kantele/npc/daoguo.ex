defmodule Kantele.NPC.Daoguo do
  @moduledoc """
  道果禅师（`kungfu/class/shaolin/dao-guo.c`）修理木人链的进程内状态落地。

  LPC 的 `init()` / `repairing_1..4` 都在 NPC 对象进程内执行，所以
  `set("damaged")` / `delete("damaged")` / `set("fight_times", 0)` 以及
  `set_temp("eff_status_msg", ...)` 都是对象自身状态。ex 侧跨进程调用统一走
  `npc/daoguo_repair` 事件，由本模块在**目标角色进程**里改 `meta.env` /
  `meta.temp`：

  - `action: "begin"`：记 generation token，等价于 LPC
    `remove_call_out("repairing_1")` 后新排一记定时器；旧 token 的回调到达时
    由 `Kantele.World.DaoguoRepair` 自行丢弃。
  - `action: "repaired"`：修好木人，`delete("damaged")` + `set("fight_times", 0)`
    + 恢复 `set_temp("eff_status_msg", ...)`。
  """

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.World.DaoguoRepair, as: Repair

  @doc "`npc/daoguo_repair` 事件入口。"
  def repair_state(conn, %{data: %{action: "begin", token: token}}) when is_integer(token) do
    character = current(conn)
    temp = Map.get(character.meta, :temp) || %{}
    temp = Map.put(temp, Repair.token_key(), token)

    put_character(conn, %{character | meta: %{character.meta | temp: temp}})
  end

  def repair_state(conn, %{data: %{action: "repaired"}}) do
    character = current(conn)

    env =
      character.meta
      |> Map.get(:env)
      |> map_or_empty()
      |> Map.delete("damaged")
      |> Map.delete(:damaged)
      |> Map.put("fight_times", 0)

    temp =
      character.meta
      |> Map.get(:temp)
      |> map_or_empty()
      |> Map.put("eff_status_msg", Repair.healthy_status_msg())

    put_character(conn, %{character | meta: %{character.meta | env: env, temp: temp}})
  end

  def repair_state(conn, _event), do: conn

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character

  # 小工具：避免 nil map 进入 Map.delete/2。
  defp map_or_empty(nil), do: %{}
  defp map_or_empty(value) when is_map(value), do: value
  defp map_or_empty(_), do: %{}
end
