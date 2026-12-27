defmodule Kantele.World.InquiryHandlers.HangzhouMineJob do
  @moduledoc """
  #56 杭州监工 `ask_mine()`（`d/hangzhou/npc/jiangong.c:53-90`）。

  严格按 LPC 六道门顺序逐字落地：

  1. `me->query_temp("job/mine")` → 「不是让你去采么？你干完了？少在我面前玩花样！」
  2. `combat_exp < 10000` → 「滚开，就你这点本事，下井被砸死都不知道。」
  3. `combat_exp > 300000 && mark/job_mine2 > 1000` →
     「嘿，您不是跟我开玩笑吧，干这活太委屈你了。」
  4. `qi < 120` → 「我看你已经快死了，还是快滚吧！」
  5. `query_str() < 28` → 「我说你有多点力气，也来凑热闹？」
  6. `!interactive(me)` → 「...」（本入口只由交互玩家触发）
  7. `me->set_temp("job/mine", 1)` →
     「好，你下井去采(mine)些矿石上来，放到那边的车上，干了活官府自然会给钱。」

  与通用 `JobsJob` 的区别：`JobsJob` 只按房间 id 写 `job/mine` 并回「去采矿吧。」，
  缺失全部六道门与逐字文案；本模块只对 `hangzhou:kuangshan` 的 `mine`/`采矿` 生效。
  """

  import Kalevala.Character.Conn, only: [render: 4, prompt: 4]

  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.NpcActions.Helpers, as: NpcHelpers

  @min_exp 10_000
  @veteran_exp 300_000
  @veteran_mark 1_000
  @min_qi 120
  @min_str 28

  def run(conn, _config, %{asker_id: asker_id}) do
    character = current(conn)

    if asker_id == character.id do
      ask_mine(conn, character)
    else
      conn
    end
  end

  def run(conn, _config, _data), do: conn

  defp ask_mine(conn, character) do
    meta = character.meta || %{}
    stats = meta.stats || %Stats{}
    vitals = meta.vitals || %{}
    exp = stats.combat_exp || 0
    qi = Map.get(vitals, :qi, 0) || 0
    str = Stats.str(stats)

    cond do
      truthy?(PlayerMeta.get_temp(meta, "job/mine")) ->
        reply(conn, "不是让你去采么？你干完了？少在我面前玩花样！")

      exp < @min_exp ->
        reply(conn, "滚开，就你这点本事，下井被砸死都不知道。")

      exp > @veteran_exp and (PlayerMeta.mark(meta, "job/mine2") || 0) > @veteran_mark ->
        reply(conn, "嘿，您不是跟我开玩笑吧，干这活太委屈你了。")

      qi < @min_qi ->
        reply(conn, "我看你已经快死了，还是快滚吧！")

      str < @min_str ->
        reply(conn, "我说你有多点力气，也来凑热闹？")

      true ->
        conn
        |> NpcHelpers.put_temp("job/mine", 1)
        |> reply("好，你下井去采(mine)些矿石上来，放到那边的车上，干了活官府自然会给钱。")
    end
  end

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(""), do: false
  defp truthy?(_), do: true

  defp reply(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character
end
