defmodule Kantele.World.DaxiaoGame do
  @moduledoc """
  大小赌博纯逻辑模块（P5-9 #9），对应 `d/city/daxiao.c` 的 `fresh()` / `do_gamble()` /
  `sos()` 三段逻辑。

  使用三粒色子，点数总和：
  - 4-10 为「小」
  - 11-17 为「大」
  - 三枚相同（豹子）：大小通吃，所有人下注均输

  房间状态字段：
  - `dice`: [a, b, c] 三粒骰子点数（nil 表示尚未 fresh）
  - `status`: :idle | :betting | :settled
  - `bets`: [%{player_id, kind, amount}] 下注记录
  """
  defstruct [:dice, :status, :bets]

  @min_wager 1
  @max_wager 50

  @kind_map %{
    "big" => :big,
    "small" => :small,
    "大" => :big,
    "小" => :small
  }

  def new do
    %__MODULE__{dice: nil, status: :idle, bets: []}
  end

  # LPC fresh()：掷三粒色子，置 room_status。
  def fresh(state) do
    dice = [Enum.random(1..6), Enum.random(1..6), Enum.random(1..6)]
    %{state | dice: dice, status: :betting, bets: []}
  end

  # 点数和分类：:big / :small / :triple
  defp classify(dice) do
    [a, b, c] = dice
    if a == b and b == c do
      :triple
    else
      total = a + b + c
      if total <= 10, do: :small, else: :big
    end
  end

  def kind_name(:big), do: "大"
  def kind_name(:small), do: "小"

  # 下注：校验后把下注记进状态，返回 {:ok, new_state} 或 {:error, msg}。
  def place_bet(state, player, kind, amount) do
    cond do
      not is_binary(kind) ->
        {:error, "下注种类错误，请用 big 或 small。\n"}

      amount < @min_wager ->
        {:error, "最低押注 1 文铜钱。\n"}

      amount > @max_wager ->
        {:error, "最高押注 50 文铜钱。\n"}

      Map.get(@kind_map, kind, :invalid) == :invalid ->
        {:error, "只能押 big 或 small。\n"}

      true ->
        bet = %{player_id: player.id, kind: Map.get(@kind_map, kind), amount: amount}
        {:ok, %{state | bets: [bet | state.bets], status: :betting}}
    end
  end

  # 结算：判大小/通吃，返回 {state, winner, total_wager, payouts}。
  #
  # payouts 为 [%{player_id, won, payout}] 列表，won 为 true 者需发放奖金。
  def finish(state) do
    dice = state.dice || [0, 0, 0]
    result = classify(dice)

    {payouts, winner, total} =
      Enum.reduce(state.bets, {[], nil, 0}, fn bet, {acc, _winner, _total} ->
        won =
          cond do
            result == :triple -> false
            bet.kind == result -> true
            true -> false
          end

        payout = if won, do: bet.amount * 2, else: 0
        {[%{player_id: bet.player_id, won: won, payout: payout} | acc],
         if(won and is_nil(_winner), do: result, else: _winner),
         _total + bet.amount}
      end)

    new_state = %{state | status: :settled}

    {new_state, winner, total, Enum.reverse(payouts)}
  end
end