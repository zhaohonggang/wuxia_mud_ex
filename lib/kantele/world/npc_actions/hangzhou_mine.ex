defmodule Kantele.World.NpcActions.HangzhouMine do
  @moduledoc """
  #56 杭州监工 `do_mine()` / `working()` / `halt_working()`
  （`d/hangzhou/npc/jiangong.c:92-263`），注册于 `hangzhou:kuangshan` 的 `mine`。

  ## LPC 原文判定链

  `do_mine`：

  1. `is_busy()` → notify_fail「你正忙着呢，别着急。\n」
  2. `!query_temp("job/mine")` → notify_fail「你又没领活，瞎忙活啥？\n」
  3. 房内持 `job/step` 的玩家 >= 15 →
     notify_fail「现在采矿的人好多，排队等着下井，你只好先等会儿。\n」
  4. `set_temp("job/step", 1)`；`start_busy(working, halt_working)`；
     tell_object「你开始工作。\n」

  `working` 按 `job/step` 走 16 段 `switch`（第 16 段为 `default` 并 `finish = 1`）：
  每段 `receive_damage("qi", N)` 与逐字文案见 `@steps`；完成后：
  - `str >= 35` 与 `< 35` 两条监工评语；
  - `environment(me)->improve_product_amount("cuprum_ore", 10 + (str - 28))`；
  - 清 `job/mine`、`job/step`，`mark/job_mine2` +1；
  - `combat_exp < 300000` 时 `b = 40 + random(15)`，
    `add("combat_exp", b)`、`improve_potential((b+10)/3)`、`improve_skill("unarmed", (b+5)/2)`；
  - 发 `/clone/money/coin` 数量 `100 + (str - 28) * 3`；
  - 私有文案「你去管事的那里领到了工钱。」与「经过这次锻炼…」；
  - 未完成则 `add_temp("job/step", 1)`。

  `halt_working` 广播「摇摇头，没说话，将工具使劲摔在地上，不干了。」并清两枚 temp。

  ## 与 LPC 的引擎层差异

  LPC 用 `start_busy(bind(working), bind(halt_working))` 由心跳自动驱动 16 拍；
  本引擎的 `NpcActions.Jobs` 惯例是「每次输入 mine 推进一步」，故沿用按命令推进
  （忙时拒绝，与 `start_busy` 的互斥语义一致）。`halt_working/1` 作为公开函数保留，
  可由中断路径或测试直接调用；`improve_skill("unarmed", (b+5)/2)` 的熟练度增量
  按本引擎 `SkillUpgrade.improve/3` 折算为技能等级提升。
  """

  use Kantele.World.NpcAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.Character.SkillUpgrade
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Util.ChineseNumber
  alias Kantele.World.NpcActions.Helpers
  alias Kantele.World.Room

  @room_id "hangzhou:kuangshan"
  @npc_name "监工"
  @product_key "product/cuprum_ore"
  @max_concurrent 15

  # {qi damage, LPC msg（$N=玩家，$n=监工）}
  @steps [
    {1, "$N快步的朝井上走去。"},
    {1, "$N走到井口，道：我是来采矿石的。"},
    {1, "井口几个人看了看$N，一个人摆了摆手，让你坐到篮子里。"},
    {1, "$N坐在篮中，井口的人开始放绳，只听吱吱嘎嘎的，你慢慢的向下坠去。"},
    {1, "$N眼前越来越黑，可是绳子还是放个不停。"},
    {1, "忽然$N的眼前一亮，原来是一盏油灯，昏暗的火焰不断的跳动。"},
    {1, "绳子还是不断的向下放，漫漫似乎没有尽头。"},
    {1, "篮子忽然停住了，看来是到了地方，$N不禁松了一口气。"},
    {3, "$N看到有一些人正在努力的干活，$N连忙赶上去，也拿起铲子。"},
    {6, "$N慢慢的收集蓝色的矿石，将它们放到篮中。"},
    {8, "$N觉得分量差不多了，跨进篮中，拉了拉绳子。"},
    {1, "等了片刻，篮子忽然晃了晃，$N渐渐的向上升了上去。"},
    {1, "光线越来越亮，终于到了洞口，只见井口几个人忙得满头大汗。"},
    {7, "$N不及道谢，连忙扛起篮子，奔大车去了。"},
    {6, "$N赶到大车旁边，“哗啦啦”将矿石撒到车中。"},
    {4, "$N摸了摸了汗，看看空篮子，总算是干完一趟了。"}
  ]

  @impl true
  def run(conn, %{room_id: @room_id}) do
    do_mine(conn)
  end

  def run(_conn, _params), do: :not_handled

  defp do_mine(conn) do
    character = current(conn)
    meta = character.meta || %{}

    cond do
      busy?(Map.get(meta, :combat) || %{}) ->
        Helpers.render(conn, "你正忙着呢，别着急。\n")

      !truthy?(temp(meta, "job/mine")) ->
        Helpers.render(conn, "你又没领活，瞎忙活啥？\n")

      too_many_miners?() ->
        Helpers.render(conn, "现在采矿的人好多，排队等着下井，你只好先等会儿。\n")

      true ->
        conn
        |> Helpers.put_temp("job/step", 1)
        |> put_busy(1)
        |> Helpers.render("\e[1;36m你开始工作。\n\e[0m")
    end
  end

  # LPC working(object me)：按 job/step 推进一段；第 16 拍结算。
  @doc "推进一轮采矿；供命令分发或心跳中断路径调用。"
  def working(conn) do
    character = current(conn)
    meta = character.meta || %{}

    step =
      case temp(meta, "job/step") do
        value when is_integer(value) and value >= 1 -> value
        _ -> 1
      end

    {damage, template} = Enum.at(@steps, min(step, length(@steps)) - 1)
    finish? = step >= length(@steps)

    text =
      template
      |> String.replace("$N", "你")
      |> String.replace("$n", @npc_name)

    vitals = Map.get(meta, :vitals) || Vitals.new()
    vitals = Vitals.damage(vitals, :qi, damage)
    meta = %{meta | vitals: vitals}

    if finish? do
      finish_work(conn, character, meta, text)
    else
      meta = PlayerMeta.put_temp(meta, "job/step", step + 1)
      character = %{character | meta: meta}
      conn = put_character(conn, character)

      conn
      |> Helpers.render(text <> "\n")
      |> put_busy(1)
      |> persist()
    end
  end

  # LPC halt_working(object me)：中断采矿，清两枚 temp 并广播摔工具文案。
  @doc "采矿中断（LPC `halt_working`）：广播摔工具文案并清 `job/mine`、`job/step`。"
  def halt_working(conn) do
    character = current(conn)
    meta = character.meta || %{}

    meta =
      meta
      |> PlayerMeta.delete_temp("job/mine")
      |> PlayerMeta.delete_temp("job/step")

    conn
    |> put_character(%{character | meta: meta})
    |> Helpers.broadcast(
      @room_id,
      "$N摇摇头，没说话，将工具使劲摔在地上，不干了。\n"
    )
    |> persist()
  end

  defp finish_work(conn, character, meta, text) do
    stats = meta.stats || %Stats{}
    stats = %{stats | skills: stats.skills || %{}}
    vitals = meta.vitals || Vitals.new()
    str = Stats.str(stats)
    exp = stats.combat_exp || 0

    supervisor_line =
      if str >= 35 do
        "#{@npc_name}看了你采上来的矿石，点点头道：很好！这一趟弄了不少啊！\n"
      else
        "#{@npc_name}看了你搬的石料，道：还行，马马虎虎吧。走，那边领工钱去。\n"
      end

    # environment(me)->improve_product_amount("cuprum_ore", 10 + (str - 28))
    ore_delta = 10 + (str - 28)
    stock = product_amount(@room_id)
    :ok = Room.put_state_by_id(@room_id, @product_key, stock + ore_delta)

    meta =
      meta
      |> PlayerMeta.delete_temp("job/mine")
      |> PlayerMeta.delete_temp("job/step")
      |> put_mark("job/mine2", (mark(meta, "job/mine2") || 0) + 1)

    {stats, b} =
      if exp < 300_000 do
        b = 40 + (:rand.uniform(15) - 1)
        new_stats = %{stats | combat_exp: exp + b}
        new_stats = Stats.improve_potential(new_stats, div(b + 10, 3), character)
        {new_stats, b}
      else
        {stats, 0}
      end

    {stats, _character, _improved?, _notices} =
      if b > 0,
        do: SkillUpgrade.improve(stats, "unarmed", character),
        else: {stats, character, false, []}

    coins = 100 + (str - 28) * 3
    meta = %{meta | stats: stats, vitals: vitals, coins: (meta.coins || 0) + coins}
    character = %{character | meta: meta}
    conn = put_character(conn, character)

    conn =
      conn
      |> Helpers.render(text <> "\n" <> supervisor_line)
      |> Helpers.render("你去管事的那里领到了工钱。\n")

    conn =
      if b > 0 do
        Helpers.render(
          conn,
          "\n经过这次锻炼，你对武学也有了一些体会，获得了" <>
            ChineseNumber.to_chinese(b) <> "点经验和一些潜能。\n\n"
        )
      else
        conn
      end

    persist(conn)
  end

  defp product_amount(room_id) do
    case Room.get_state_by_id(room_id, @product_key) do
      value when is_integer(value) and value > 0 -> value
      _ -> 0
    end
  end

  defp too_many_miners? do
    case Room.snapshot(@room_id) do
      %{private: %{characters: characters}} when is_list(characters) ->
        Enum.count(characters, fn c ->
          meta = Map.get(c, :meta) || %{}
          temp = Map.get(meta, :temp) || Map.get(meta, "temp") || %{}
          truthy?(Map.get(temp, "job/step"))
        end) >= @max_concurrent

      _ ->
        false
    end
  rescue
    _ -> false
  end

  defp busy?(%Kantele.Character.Combat{busy: busy}) when is_integer(busy), do: busy > 0
  defp busy?(%{busy: busy}) when is_integer(busy), do: busy > 0
  defp busy?(%{busy: true}), do: true
  defp busy?(_), do: false

  defp put_busy(conn, rounds) do
    character = current(conn)
    meta = character.meta || %{}

    combat =
      Kantele.Character.Combat.start_busy(
        Map.get(meta, :combat) || Kantele.Character.Combat.new(),
        rounds
      )

    put_character(conn, %{character | meta: %{meta | combat: combat}})
  end

  defp temp(meta, key) do
    case Map.get(meta, :temp) || Map.get(meta, "temp") do
      temp when is_map(temp) -> Map.get(temp, key)
      _ -> nil
    end
  end

  defp mark(meta, key) do
    case Map.get(meta, :marks) || Map.get(meta, "marks") do
      marks when is_map(marks) -> Map.get(marks, key)
      _ -> nil
    end
  end

  defp put_mark(meta, key, value) do
    case meta do
      %PlayerMeta{} = m -> PlayerMeta.put_mark(m, key, value)
      _ -> %{meta | marks: Map.put(Map.get(meta, :marks) || %{}, key, value)}
    end
  end

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(""), do: false
  defp truthy?(_), do: true

  defp persist(conn) do
    character = current(conn)

    if is_binary(character.id) and String.starts_with?(character.id, "player:") do
      Records.save(character)
    end

    conn
  end
end
