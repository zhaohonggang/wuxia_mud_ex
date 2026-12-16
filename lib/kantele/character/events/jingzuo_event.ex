defmodule Kantele.Character.JingzuoEvent do
  @moduledoc """
  静坐醒来事件（对应 LPC `cmds/skill/jingzuo.c` wakeup/2）

  静坐 1–45 秒后自动触发：按 mahayana raw 等级（>100 时
  `(x-100)/2+100` 收敛）、combat_exp/100000 分档（>150 时
  `(x-150)/4+100`、>50 时 `(x-50)/2+50`）、int/10 计算
  addp/addc；receive_damage jing 15 + receive_wound jing 3
  （所在房间 no_fight 时再 receive_wound 5）；potential 经
  `Stats.improve_potential/2` 受上限、combat_exp 累加；恢复
  disable 状态（清 temp 三键 + env 两键 + 姿态短描述）、写
  jingzuo_time、落盘；房间 vision「$N静坐完毕，缓缓睁眼，长长吐
  了一口气。」先于私有「你静坐完毕，感觉到好累。」
  """

  use Kalevala.Character.Event

  import Kalevala.Character.Conn, only: [put_character: 2, render: 3, render: 4, prompt: 4]

  alias Kantele.Character.CharacterView
  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.RoomActions.Helpers

  def wakeup(conn, %{data: %{character_id: character_id}}) do
    if conn.character.id == character_id do
      settle(conn)
    else
      conn
    end
  end

  def wakeup(conn, _event), do: settle(conn)

  defp settle(conn) do
    character = conn.character
    room_id = character.room_id

    character = character |> apply_deductions(room_id) |> apply_rewards()
    character = restore_state(character)

    Records.save(character)

    conn
    |> put_character(character)
    |> Helpers.broadcast_vision(room_id, "$N静坐完毕，缓缓睁眼，长长吐了一口气。\n")
    |> render(CommandView, "text", %{text: "你静坐完毕，感觉到好累。\n"})
    |> prompt(CommandView, "prompt", %{})
    |> render(CharacterView, "vitals")
  end

  # LPC: receive_damage("jing", 15) + receive_wound("jing", 3)
  # + no_fight 房间再 receive_wound("jing", 5)
  defp apply_deductions(character, room_id) do
    vitals =
      character.meta.vitals
      |> Vitals.damage(:jing, 15)
      |> Vitals.wound(:jing, 3)

    vitals =
      if "no_fight" in Kantele.World.room_flags(room_id) do
        Vitals.wound(vitals, :jing, 5)
      else
        vitals
      end

    %{character | meta: Map.put(character.meta, :vitals, vitals)}
  end

  # LPC wakeup/2 公式：mahayana raw（>100 收敛）、combat_exp 分档、
  # int/10；improve_potential(addp) 受上限、add("combat_exp", addc)。
  defp apply_rewards(character) do
    stats = character.meta.stats

    skillslvl = Stats.skill(stats, "mahayana")
    exppot = div(stats.combat_exp || 0, 100_000)
    intpot = div(stats.int || 0, 10)

    skillslvl = if skillslvl > 100, do: div(skillslvl - 100, 2) + 100, else: skillslvl

    exppot =
      cond do
        exppot > 150 -> div(exppot - 150, 4) + 100
        exppot > 50 -> div(exppot - 50, 2) + 50
        true -> exppot
      end

    addp = div(lpc_random(skillslvl), 5) + intpot
    addc = div(lpc_random(skillslvl), 3) + exppot

    stats =
      stats
      |> then(&Stats.improve_potential(&1, addp))
      |> then(&%{&1 | combat_exp: (&1.combat_exp || 0) + addc})

    %{character | meta: Map.put(character.meta, :stats, stats)}
  end

  # LPC 恢复序：enable_player → message_vision → set_temp
  # block_msg/all=0 → set jingzuo_time → write → delete
  # no_get/no_get_from → write_prompt。EX 结算后一并落盘：
  # temp 两键删尽（block_msg/all 以 delete 表示 0，sleep 同款）、
  # env 两键删除（LPC delete 的等价）、jingzuo_time 写 env 随
  # Records 整表落盘、短描述清空。
  defp restore_state(character) do
    meta =
      character.meta
      |> PlayerMeta.delete_temp("block_msg/all")
      |> PlayerMeta.delete_temp("jingzuo")
      |> Map.put(:short_desc, nil)

    env =
      (meta.env || %{})
      |> Map.delete("no_get")
      |> Map.delete("no_get_from")
      |> Map.put("jingzuo_time", System.system_time(:second))

    %{character | meta: %{meta | env: env}}
  end

  # LPC random(n) 取 0..n-1；n<=1 时恒 0（LPC 驱动对 random(0) 的
  # 行为未定义/恒 0 惯例），EX 侧以钳制保持确定性。
  defp lpc_random(n) when is_integer(n) and n > 1, do: :rand.uniform(n - 1)
  defp lpc_random(_n), do: 0
end
