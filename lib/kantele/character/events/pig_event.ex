defmodule Kantele.Character.PigEvent do
  @moduledoc """
  拱猪座位同步（动作 handler 判定 → 角色进程落地）。

  ## 为什么需要它

  LPC `pigroom.c` 里桌长散桌时会**直接改别人的 temp**：

      pl[seat[i]]->delete_temp("pigging_seat");

  本移植里 `meta` 只有角色自己的进程能安全修改（`Kantele.Character.Records`
  也只在该进程里落盘），因此 `RoomActions.City.PigRoom` 对**同桌其他人**的
  座位变更只发事件 `pig/seat`，由各自的角色进程执行 `set_temp` / `delete_temp`。
  行动者自己的座位则在同一 handler 里直接改（避免一次多余的往返）。

  对应关系：

  - `event("pig/seat", %{seat: "north"})` → `set_temp("pigging_seat", "north")`
  - `event("pig/seat", %{seat: nil})`     → `delete_temp("pigging_seat")`

  该 temp 是**会话级**运行态（不落盘），`look table` 与 `valid_leave`
  （`me->query_temp('pigging_seat')`）都读它。
  """

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.SkillUpgrade

  @doc "topic: pig/seat -> seat/2"
  def seat(conn, %{data: %{seat: seat}}) do
    character = conn.private.update_character || conn.character

    meta =
      case seat do
        nil -> PlayerMeta.delete_temp(character.meta, "pigging_seat")
        s when is_binary(s) and s != "" -> PlayerMeta.put_temp(character.meta, "pigging_seat", s)
        _ -> PlayerMeta.delete_temp(character.meta, "pigging_seat")
      end

    put_character(conn, %{character | meta: meta})
  end

  @doc "topic: pig/feed_power -> feed_power/2：非猪玩家获得 feed-power 熟练度提升"
  def feed_power(conn, %{data: %{amount: amount}}) when is_integer(amount) do
    character = conn.private.update_character || conn.character
    {stats, _improved?} = SkillUpgrade.improve(character.meta.stats, "feed-power")
    put_character(conn, %{character | meta: %{character.meta | stats: stats}})
  end

  def feed_power(conn, _data), do: conn

  @doc "topic: pig/stat -> stat/2：累加拱猪持久统计（pig_played/pig_score/pig_head）"
  def stat(conn, %{data: deltas}) when is_map(deltas) do
    character = conn.private.update_character || conn.character
    meta = apply_pig_stat_deltas(character.meta, deltas)
    put_character(conn, %{character | meta: meta})
  end

  def stat(conn, _data), do: conn

  # 将 pig_stat 的增量累加到角色 meta 的三个持久字段（pig_played/pig_score/pig_head）。
  defp apply_pig_stat_deltas(meta, deltas) do
    %{
      meta
      | pig_played: meta.pig_played + (Map.get(deltas, :pig_played, 0) || 0),
        pig_score: meta.pig_score + (Map.get(deltas, :pig_score, 0) || 0),
        pig_head: meta.pig_head + (Map.get(deltas, :pig_head, 0) || 0)
    }
  end
end
