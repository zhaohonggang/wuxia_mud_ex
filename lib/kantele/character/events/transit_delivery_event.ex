defmodule Kantele.Character.TransitDeliveryEvent do
  @moduledoc """
  玩家侧落地监工押运货单收货奖励（LPC `worker-wang.c` / `worker-liu.c`
  `heart_beat()` 中 `MONEY_D->pay_player` + `GIFT_D->bonus` +
  `delete("job/...")` + `add("mark/job_transitN", 1)`）。

  事件由 `Kantele.World.TransitDelivery` 在 NPC 侧发出；奖励/标记只能由玩家
  进程修改，故在玩家进程内落地并落盘。
  """

  use Kalevala.Character.Event

  alias Kantele.Character.CommandView
  alias Kantele.Character.Records

  def run(conn, %{data: data}) do
    character = conn.character
    rewards = Map.get(data, :rewards) || %{}
    stats = character.meta.stats || %{}

    stats = %{
      stats
      | combat_exp: (Map.get(stats, :combat_exp, 0) || 0) + int(rewards, :exp),
        potential: (Map.get(stats, :potential, 0) || 0) + int(rewards, :potential),
        score: (Map.get(stats, :score, 0) || 0) + int(rewards, :score)
    }

    coins = (Map.get(character.meta, :coins, 0) || 0) + int(rewards, :coins)

    marks = Map.get(character.meta, :marks) || %{}
    temp = Map.get(character.meta, :temp) || %{}

    {marks, temp} =
      if Map.get(data, :own_job?) do
        job_key = Map.get(data, :job_info)
        marks = if is_binary(job_key), do: Map.delete(marks, "job/" <> job_key), else: marks
        mark_key = Map.get(data, :mark)

        marks =
          if is_binary(mark_key),
            do: Map.put(marks, mark_key, (Map.get(marks, mark_key, 0) || 0) + 1),
            else: marks

        cart_temp =
          case mark_key do
            "job_transit1" -> "job/gw_cart"
            "job_transit2" -> "job/hz_cart"
            _ -> nil
          end

        temp = if is_binary(cart_temp), do: Map.delete(temp, cart_temp), else: temp
        {marks, temp}
      else
        {marks, temp}
      end

    meta = %{
      character.meta
      | stats: stats,
        coins: coins,
        marks: marks,
        temp: temp
    }

    character = %{character | meta: meta}
    goods_name = Map.get(data, :goods_name) || "货物"

    conn =
      conn
      |> put_character(character)
      |> render(CommandView, "text", %{
        text:
          "你卸下" <>
            goods_name <>
            "，将大车交给学徒拉走。\n" <>
            "你领到了一些工钱。\n" <>
            "任务完成！（实战经验+#{int(rewards, :exp)} 潜能+#{int(rewards, :potential)} 阅历+#{int(rewards, :score)} 铜钱+#{int(rewards, :coins)}）\n"
      })
      |> prompt(CommandView, "prompt", %{})

    Records.save(character)
    conn
  end

  def run(conn, _event), do: conn

  defp int(map, key), do: Map.get(map, key, 0) || 0
end
