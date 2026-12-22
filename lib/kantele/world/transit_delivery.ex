defmodule Kantele.World.TransitDelivery do
  @moduledoc """
  监工押运货单的下游收货链（LPC `d/changan/npc/worker-wang.c` /
  `worker-liu.c` 的 `heart_beat()`）。

  LPC 中两名工匠每秒心跳检查自己房间：若有一辆带 `goods/id`、`goods/amount`
  且车主在场的大车，则卸货（回补房间 product）、发现金工钱、按 `job/owner`
  判定是否本人押运并发 GIFT_D 奖励、清 `job/<goods>`、记 `mark/job_transitN`、
  销毁车辆。EX 没有通用 NPC 心跳，改用本守护进程按固定周期扫描两个目的地房间，
  语义与 LPC heart_beat 等价；奖励在玩家进程内经 `transit/delivery` 事件落地。

  注意：本模块只负责收货；把大车驶入目的地仍由 `drive` 命令完成（其完整
  LPC 对齐属另一独立缺口）。
  """

  use GenServer

  alias Kalevala.Event
  alias Kantele.World.Room

  @cycle_ms 2_000

  @destinations %{
    "changan:gongbu_shi" => %{
      worker: "王石匠",
      goods_id: "stone",
      goods_name: "石料",
      mark: "job_transit1",
      # LPC: amount / 100 * 300（整数除法，不是 amount * 3）
      pay_divisor: 100,
      pay_multiplier: 300,
      exp_base: 1500,
      exp_span: 1500,
      pot_base: 1000,
      pot_span: 1000,
      score_base: 30,
      score_span: 20
    },
    "changan:gongbu_tong" => %{
      worker: "刘工匠",
      goods_id: "cuprum_ore",
      goods_name: "铜矿石",
      mark: "job_transit2",
      pay_per_amount: 10,
      exp_base: 2000,
      exp_span: 2000,
      pot_base: 1500,
      pot_span: 1500,
      score_base: 30,
      score_span: 30
    }
  }

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: Keyword.get(opts, :name, __MODULE__))
  end

  @impl true
  def init(opts) do
    state = %{
      cycle_ms: Keyword.get(opts, :cycle_ms, @cycle_ms),
      rng: Keyword.get(opts, :rng, &:rand.uniform/1)
    }

    schedule(state.cycle_ms)
    {:ok, state}
  end

  @impl true
  def handle_info(:tick, state) do
    Enum.each(@destinations, fn {room_id, spec} -> scan(room_id, spec, state.rng) end)
    schedule(state.cycle_ms)
    {:noreply, state}
  end

  defp schedule(cycle_ms),
    do: Kantele.Scheduler.schedule_once(cycle_ms, fn -> send(self(), :tick) end)

  @doc "对单个目的地房间执行一轮收货检查；返回 `:skip` 或 `{:delivered, info}`。"
  def scan(room_id, spec, rng \\ &:rand.uniform/1) do
    with cart when is_map(cart) <- find_cart(room_id, spec.goods_id),
         owner_id when is_binary(owner_id) <- Map.get(cart.meta, "owner_id"),
         owner when is_map(owner) <- find_owner(room_id, owner_id),
         amount when is_integer(amount) and amount > 0 <-
           Map.get(cart.meta, "goods/amount") do
      deliver(room_id, spec, cart, owner, amount, rng)
    else
      _ -> :skip
    end
  end

  defp find_cart(room_id, goods_id) do
    Room.item_instances_by_id(room_id)
    |> Enum.find(fn instance ->
      Map.get(instance.meta, "goods/id") == goods_id and
        (Map.get(instance.meta, "goods/amount") || 0) > 0
    end)
  end

  defp find_owner(room_id, owner_id) do
    Room.npc_characters_by_id(room_id)
    |> Enum.find(&(&1.id == owner_id))
  end

  defp deliver(room_id, spec, cart, owner, amount, rng) do
    text = "#{spec.worker}看到#{owner.name}押货而来，连连点头道：“很好！很好！就卸到这里吧！”\n"

    Room.tell_room(%{id: room_id}, text)

    # LPC environment()->improve_product_amount(goods["id"], amount)
    current = Room.get_state_by_id(room_id, "product/" <> spec.goods_id) || 0
    :ok = Room.put_state_by_id(room_id, "product/" <> spec.goods_id, current + amount)

    rewards = %{
      coins: wages(spec, amount),
      exp: spec.exp_base + roll(rng, spec.exp_span),
      potential: spec.pot_base + roll(rng, spec.pot_span),
      score: spec.score_base + roll(rng, spec.score_span)
    }

    own_job? = Map.get(cart.meta, "job/owner") == owner.id
    job_info = Map.get(cart.meta, "job/info")

    if is_pid(owner.pid) do
      send(owner.pid, %Event{
        from_pid: self(),
        topic: "transit/delivery",
        data: %{
          goods_name: spec.goods_name,
          mark: spec.mark,
          job_info: job_info,
          own_job?: own_job?,
          rewards: rewards
        }
      })
    end

    :ok = Room.remove_item(room_id, cart.id)
    {:delivered, %{owner_id: owner.id, amount: amount, rewards: rewards, own_job?: own_job?}}
  end

  defp roll(rng, span) when is_integer(span) and span > 0, do: rng.(span)
  defp roll(_rng, _span), do: 0

  # 王石匠 LPC 是 `amount / 100 * 300`（先整除），刘工匠是 `amount * 10`。
  defp wages(spec, amount) when is_map(spec) do
    cond do
      is_integer(Map.get(spec, :pay_divisor)) and is_integer(Map.get(spec, :pay_multiplier)) ->
        div(amount, Map.fetch!(spec, :pay_divisor)) * Map.fetch!(spec, :pay_multiplier)

      is_integer(Map.get(spec, :pay_per_amount)) ->
        amount * Map.fetch!(spec, :pay_per_amount)

      true ->
        0
    end
  end
end
