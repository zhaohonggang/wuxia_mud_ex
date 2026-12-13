defmodule Kantele.Character.VoteClear do
  @moduledoc """
  `vote_clear` condition daemon（LPC `kungfu/condition/vote_clear.c`）。

  LPC 心跳 5..14s，`apply_condition("vote_clear", 10)` 约 95 秒；EX 的
  `condition/tick` 固定 1s，故投票发起人落条件时传 95 跳（见 `VoteCommand`）。

  LPC 到期副作用：

      me->delete("vote/reason"); me->delete("vote/juror"); me->delete("vote/count");
      tell_object(me, "因为响应的人不多，对你的投票取消了。\\n");

  EX 里这三组字段由 `Kantele.Character.Vote` daemon 持有，`tick/3` 一并清掉；
  到期提示经 `vote/expired` 事件投递到**本人进程**（条件心跳本来就跑在宿主进程）。
  动议已通过时 daemon 里没有动议，返回 `{:expire, :stale}` 静默到期，
  对应 LPC `clear_condition("vote_clear")`。

  `dispel()` 在 LPC 里恒返回 0（不可驱散）；EX 导出 `dispel_condition/2` 返回
  `:fail` 以保留同样语义。
  """

  alias Kalevala.Event
  alias Kantele.Character.Vote

  def update_condition(%{"duration" => duration, "victim" => victim, "reason" => reason} = info)
      when is_integer(duration) and is_binary(victim) and is_binary(reason) do
    case Vote.tick(victim, reason, duration) do
      {:continue, next} ->
        {:continue, Map.put(info, "duration", next)}

      {:expire, :cancelled} ->
        send(self(), %Event{
          from_pid: self(),
          topic: "vote/expired",
          data: %{}
        })

        {:expire}

      {:expire, :stale} ->
        {:expire}
    end
  end

  def update_condition(_info), do: {:expire}

  @doc "LPC `int dispel() { return 0; }`：不能靠驱散提前结束表决。"
  def dispel_condition(_info, _ctx), do: {:fail, "这个表决不是普通法术可以驱散的。"}
end
