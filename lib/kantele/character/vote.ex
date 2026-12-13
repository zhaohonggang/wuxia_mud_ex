defmodule Kantele.Character.Vote do
  @moduledoc """
  投票 daemon（Vote_D 的 EX 落点）。

  对应 LPC `cmds/std/vote.c` 与 `cmds/std/vote/{chblk,unchblk}.c`：LPC 把
  `vote/count`、`vote/reason`、`vote/juror/user|ip` 挂在**被投票者**身上；EX 用
  被投票者名字作键，把同一组状态放进本 daemon 的 ETS 表。写入经 GenServer
  串行化，读取直接查 ETS（与旧实现一致，进程内有效、不落盘）。

  ## 动议状态

      %{reason: "chblk" | "unchblk", count: integer, jurors: [name],
        threshold: integer, initiator: name, created_at: integer}

  门槛由 `Kantele.Character.VoteRules.threshold/3` 在**每一票**时重算并传入，
  对应 LPC 每次投票都重新调用 `valid_voters(me)`。

  ## 到期

  LPC `vote_clear` 条件到期时删掉 `vote/reason`、`vote/juror`、`vote/count`；
  EX 由 `Kantele.Character.VoteClear.update_condition/1` 调 `tick/3` 完成同一件事。

  ## 公共 API

  - `is_voting?/0` / `query_all_votes/0`：动议列表（bare `vote` 的 EX 扩展展示）
  - `pending/1`：查某被投票者身上的进行中动议
  - `cast/4`：投一票（voter, act, victim, threshold）
  - `tick/3`：条件心跳；`cancel/1`：撤销
  - `reset!/0`：测试用清表
  """

  use GenServer

  @table :kantele_vote
  @default %{motions: %{}}

  # ---- 进程 ----

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  def ensure!() do
    # 不用 whereis + call 的两步式：测试进程结束时链接的 daemon 会随之退出，
    # 两步之间可能出现「查到旧 pid、call 时已死」的竞态。
    case start_link() do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> :ok
    end
  end

  @impl true
  def init(_opts) do
    fresh? = :ets.whereis(@table) == :undefined

    if fresh? do
      :ets.new(@table, [:named_table, :public, :set, read_concurrency: true])
    end

    # 重启时保留 ETS 里的进行中动议（LPC daemon 重载才清空）。
    state = if fresh?, do: @default, else: read_state_no_ensure()
    write_state(state)
    {:ok, state}
  end

  # ---- 读取 ----

  def read_state do
    ensure!()

    read_state_no_ensure()
  end

  defp read_state_no_ensure do
    case :ets.lookup(@table, @table) do
      [{@table, state}] -> state
      _ -> @default
    end
  end

  def is_voting? do
    map_size(read_state().motions) > 0
  end

  def query_all_votes do
    read_state().motions
    |> Map.values()
    |> Enum.sort_by(& &1.created_at)
  end

  @doc "查某被投票者身上的动议（对应 LPC `victim->query_condition(\"vote_clear\")` + reason）。"
  def pending(victim) when is_binary(victim) do
    Map.get(read_state().motions, victim)
  end

  def pending(_), do: nil

  # ---- 写入（经 GenServer 串行化） ----

  @doc """
  投一票。返回：

  - `{:ok, %{motion: ..., remaining: integer, passed: boolean}}`
  - `{:error, :another_motion}` — 同一被投票者身上已有别的动议
  - `{:error, :already_voted}` — 同一 id 重复投（调用方负责 abuse +1）

  LPC 的 IP 维度去重不可移植（EX 无 IP 访问器）。
  """
  def cast(voter, act, victim, threshold)
      when is_binary(voter) and is_binary(act) and is_binary(victim) and is_integer(threshold) do
    ensure!()
    GenServer.call(__MODULE__, {:cast, voter, act, victim, threshold})
  end

  @doc """
  `vote_clear` 到期/提前结束时清动议。返回 `{:expire, :cancelled}` 或
  `{:expire, :stale}`（动议已不存在，比如已通过，此时不应再发取消提示）。
  """
  def tick(victim, reason, duration) do
    ensure!()
    GenServer.call(__MODULE__, {:tick, victim, reason, duration})
  end

  @doc "撤销某被投票者身上的动议。"
  def cancel(victim) do
    ensure!()
    GenServer.call(__MODULE__, {:cancel, victim})
  end

  @doc "测试用：清空全部动议。"
  def reset! do
    ensure!()
    GenServer.call(__MODULE__, :reset)
  end

  @impl true
  def handle_call(:reset, _from, _state) do
    write_state(@default)
    {:reply, :ok, @default}
  end

  def handle_call({:cast, voter, act, victim, threshold}, _from, _state) do
    state = read_state()

    result =
      case Map.get(state.motions, victim) do
        %{reason: other} when other != act ->
          {:error, :another_motion}

        %{jurors: jurors} = motion ->
          if voter in jurors do
            {:error, :already_voted}
          else
            commit_vote(state, victim, %{
              motion
              | count: motion.count + 1,
                jurors: [voter | jurors]
            })
          end

        nil ->
          motion = %{
            reason: act,
            count: 1,
            jurors: [voter],
            threshold: threshold,
            initiator: voter,
            created_at: System.system_time(:second)
          }

          commit_vote(state, victim, motion)
      end

    {:reply, result, state}
  end

  def handle_call({:tick, victim, reason, duration}, _from, _state) do
    state = read_state()

    result =
      case Map.get(state.motions, victim) do
        %{reason: ^reason} when duration <= 1 ->
          write_state(%{state | motions: Map.delete(state.motions, victim)})
          {:expire, :cancelled}

        %{reason: ^reason} ->
          {:continue, duration - 1}

        _ ->
          {:expire, :stale}
      end

    {:reply, result, state}
  end

  def handle_call({:cancel, victim}, _from, _state) do
    state = read_state()
    write_state(%{state | motions: Map.delete(state.motions, victim)})
    {:reply, :ok, state}
  end

  # ---- 内部 ----

  defp commit_vote(state, victim, motion) do
    if motion.count >= motion.threshold do
      write_state(%{state | motions: Map.delete(state.motions, victim)})

      {:ok,
       %{
         motion: motion,
         remaining: 0,
         passed: true
       }}
    else
      write_state(%{state | motions: Map.put(state.motions, victim, motion)})

      {:ok,
       %{
         motion: motion,
         remaining: motion.threshold - motion.count,
         passed: false
       }}
    end
  end

  defp write_state(state) do
    :ets.insert(@table, {@table, state})
    :ok
  end
end
