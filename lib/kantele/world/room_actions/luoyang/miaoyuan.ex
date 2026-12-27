defmodule Kantele.World.RoomActions.Luoyang.Miaoyuan do
  @moduledoc """
  洛阳苗园（`luoyang:miaoyuan`）的 `do_peiyu` / `do_jiaoshui` 种花流程。

  LPC 原文（`d/luoyang/miaoyuan.c`）：

  - `peiyu`（培育）：查 `temp/zhonghua` → `temp/jiaoshui == 1` → 经验门槛
    （`combat_exp >= 5000`，`> 30000 && mark/job_zhonghua > 1000` 拒绝）→
    精力 >= 50 → 广播修整土坑 → `set_temp("peiyu", 1)`、`set_temp("jiaoshui", 1)`、
    `start_busy(1 + random(3))`。
  - `jiaoshui`（浇水）：精力 >= 50 → 非忙 → `peiyu` 非空 →
    * `peiyu == 1`：广播浇水 → `jing - 30` → `set_temp("peiyu", 2)` → `start_busy(1 + random(2))`；
    * `peiyu == 2`：`random(10) < highest(random(mark/job_zhonghua), 5)` 成功/失败：
      - 成功：`mark/job_zhonghua + 1`，`switch(random(5))` 抽五种花之一；
        `random(15) == 1` 时按 2015-04-01 调整后的 `random(100) < 5` 给翡翠兰
        （`shenlong:hua4`，exp +500、potential +`100+random(100)`），否则无名花
        （`shenlong:hua2`，exp +`90+random(10)`、potential +`90+random(10)`）；
        其余情况摘下五种花之一，exp +`50+random(10)`、potential +`20+random(10)`
        （若 `query("potential") > query_potential_limit()` 则潜能改为 1），
        清三个 temp 并 `tell_object` 中文数字奖励文案。
      - 失败：广播水浇多了毁花，清三个 temp，`jing - 20`、exp +7、potential +3。

  ## 忠实原版的细节

  - LPC `do_jiaoshui` 的「无名花」分支**未** `ob->move(me)` 也**未**删除
    `jiaoshui` / `peiyu` / `zhonghua` temp，此处按原版保留（不发放物品、不清 temp）。
  - `!me->query_temp("peiyu") == 1` 按 LPC 优先级等价于 `(!peiyu) == 1`，
    即 `peiyu` 为假时回「你没事干浇什么水啊！」。
  - `query("potential") > query_potential_limit()` 用的是累计总潜能
    `stats.potential`（不是 `Stats.potential/1` 的可用潜能）。
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.RoomActions.Helpers

  @room_id "luoyang:miaoyuan"
  @mark_key "job_zhonghua"

  # LPC switch(random(5)): case 0 lan-tiane, 1 hmeigui, 2 zi-luolan,
  # 3 bai-chahua, 4 huang-meigui（按索引 0..4 排列）
  @flowers [
    "changan:lan_tiane",
    "changan:hmeigui",
    "changan:zi_luolan",
    "changan:bai_chahua",
    "changan:huang_meigui"
  ]
  @orchid "shenlong:hua4"
  @nameless_flower "shenlong:hua2"

  @no_seed "你种子都没有，还想种花？\n"
  @already_peiyu "你已经完成了培育这道程序，现在可以浇水(jiaoshui)。\n"
  @low_exp "你的经验尚浅，还是先到处多走动走动吧。\n"
  @high_exp "以你的身份大概不适合种花了吧。\n"
  @tired "你已经很疲惫了，休息一下再接着种吧。\n"
  @busy "你正忙着呢，别着急。\n"
  @no_water "你没事干浇什么水啊！\n"
  @peiyu_vision "$N把土坑周围好好地修整了一下，使土壤更加适合花的生长。\n"
  @water_first_vision "$N拿起水壶给小坑浇了一些水。\n"
  @water_second_vision "$N十分小心的给小坑里浇了一些水，突然一朵"
  @pick_vision "$N把它摘了下来，拿在手里。\n"
  @orchid_vision "$N种出了一朵翡翠兰。\n"
  @nameless_vision "$N种出了一朵无名花。\n"
  @failed_vision "$N笨手笨脚的拿起水壶给小坑里浇水，结果水洒的太多把花给毁了。\n"

  @c_num ["零", "一", "二", "三", "四", "五", "六", "七", "八", "九"]

  @impl true
  def run(conn, %{verb: "peiyu"}) do
    character = Helpers.current(conn)
    meta = character.meta
    stats = meta.stats || Stats.new()
    vitals = meta.vitals || Vitals.new()

    cond do
      !PlayerMeta.get_temp(meta, "zhonghua") ->
        Helpers.render_to_player(conn, @no_seed)

      PlayerMeta.get_temp(meta, "jiaoshui") == 1 ->
        Helpers.render_to_player(conn, @already_peiyu)

      (stats.combat_exp || 0) < 5000 ->
        Helpers.render_to_player(conn, @low_exp)

      (stats.combat_exp || 0) > 30000 and (PlayerMeta.mark(meta, @mark_key) || 0) > 1000 ->
        Helpers.render_to_player(conn, @high_exp)

      (vitals.jing || 0) < 50 ->
        Helpers.render_to_player(conn, @tired)

      true ->
        peiyu(conn, character, meta)
    end
  end

  def run(conn, %{verb: "jiaoshui"}) do
    character = Helpers.current(conn)
    meta = character.meta
    stats = meta.stats || Stats.new()
    vitals = meta.vitals || Vitals.new()

    cond do
      (vitals.jing || 0) < 50 ->
        Helpers.render_to_player(conn, @tired)

      Combat.busy?(meta.combat || %Combat{}) ->
        Helpers.render_to_player(conn, @busy)

      not truthy?(PlayerMeta.get_temp(meta, "peiyu")) ->
        Helpers.render_to_player(conn, @no_water)

      PlayerMeta.get_temp(meta, "peiyu") == 2 ->
        water_final(conn, character, meta, stats, vitals)

      PlayerMeta.get_temp(meta, "jiaoshui") == 1 ->
        water_first(conn, character, meta, vitals)

      true ->
        :not_handled
    end
  end

  def run(_conn, _params), do: :not_handled

  defp peiyu(conn, character, meta) do
    meta =
      meta
      |> PlayerMeta.put_temp("peiyu", 1)
      |> PlayerMeta.put_temp("jiaoshui", 1)
      |> Map.put(:combat, Combat.start_busy(meta.combat || %Combat{}, 1 + :rand.uniform(3) - 1))

    character = %{character | meta: meta}
    Records.save(character)

    conn
    |> put_character(character)
    |> Helpers.broadcast_vision(@room_id, @peiyu_vision)
  end

  defp water_first(conn, character, meta, vitals) do
    meta =
      meta
      |> PlayerMeta.put_temp("peiyu", 2)
      |> Map.put(:combat, Combat.start_busy(meta.combat || %Combat{}, 1 + :rand.uniform(2) - 1))

    character = %{character | meta: %{meta | vitals: Vitals.damage(vitals, :jing, 30)}}
    Records.save(character)

    conn
    |> put_character(character)
    |> Helpers.broadcast_vision(@room_id, @water_first_vision)
  end

  defp water_final(conn, character, meta, stats, vitals) do
    mark = PlayerMeta.mark(meta, @mark_key) || 0
    roll = :rand.uniform(10) - 1
    # LPC highest(random(mark/job_zhonghua), 5)；random(0) == 0
    random_mark = if mark > 0, do: :rand.uniform(mark + 1) - 1, else: 0
    threshold = max(random_mark, 5)

    if roll < threshold do
      water_success(conn, character, meta, stats, mark)
    else
      water_failure(conn, character, meta, stats, vitals)
    end
  end

  defp water_success(conn, character, meta, stats, mark) do
    meta = PlayerMeta.put_mark(meta, @mark_key, mark + 1)
    flower_id = Enum.at(@flowers, :rand.uniform(5) - 1)
    character = %{character | meta: meta}

    if :rand.uniform(15) - 1 == 1 do
      if :rand.uniform(100) - 1 < 5 do
        orchid_reward(conn, character, stats)
      else
        nameless_reward(conn, character, stats)
      end
    else
      normal_reward(conn, character, stats, flower_id)
    end
  end

  defp orchid_reward(conn, character, stats) do
    meta = clear_temps(character.meta)
    exp = 500
    pot = 100 + :rand.uniform(100) - 1
    stats = add_exp(stats, exp) |> Stats.improve_potential(pot, character)
    character = %{character | meta: %{meta | stats: stats}}
    Records.save(character)

    conn
    |> put_character(character)
    |> Helpers.broadcast_vision(@room_id, @orchid_vision)
    |> Helpers.give_item(@orchid)
  end

  # LPC 无名花分支未 ob->move(me)、未 delete_temp，忠实保留。
  defp nameless_reward(conn, character, stats) do
    exp = 90 + :rand.uniform(10) - 1
    pot = 90 + :rand.uniform(10) - 1
    stats = add_exp(stats, exp) |> Stats.improve_potential(pot, character)
    character = %{character | meta: %{character.meta | stats: stats}}
    Records.save(character)

    conn
    |> put_character(character)
    |> Helpers.broadcast_vision(@room_id, @nameless_vision)
  end

  defp normal_reward(conn, character, stats, flower_id) do
    meta = clear_temps(character.meta)
    exp = 50 + :rand.uniform(10) - 1
    pot = 20 + :rand.uniform(10) - 1

    pot = if (stats.potential || 0) > Stats.potential_limit(stats, character), do: 1, else: pot

    stats = add_exp(stats, exp) |> Stats.improve_potential(pot, character)
    character = %{character | meta: %{meta | stats: stats}}
    Records.save(character)

    flower_name =
      case Kantele.World.Item.fetch(flower_id) do
        {:ok, %{name: name}} when is_binary(name) -> name
        _ -> flower_id
      end

    vision = "#{@water_second_vision}#{flower_name}从坑里冒了出来。\n"
    reward = "通过这次训练，你获得了#{chinese_number(exp)}点经验和#{chinese_number(pot)}点潜能。\n"

    conn
    |> put_character(character)
    |> Helpers.broadcast_vision(@room_id, vision)
    |> Helpers.broadcast_vision(@room_id, @pick_vision)
    |> Helpers.give_item(flower_id)
    |> Helpers.render_to_player(reward)
  end

  defp water_failure(conn, character, meta, stats, vitals) do
    meta = clear_temps(meta)
    stats = add_exp(stats, 7) |> Stats.improve_potential(3, character)

    character = %{
      character
      | meta: %{meta | stats: stats, vitals: Vitals.damage(vitals, :jing, 20)}
    }

    Records.save(character)

    conn
    |> put_character(character)
    |> Helpers.broadcast_vision(@room_id, @failed_vision)
  end

  defp clear_temps(meta) do
    meta
    |> PlayerMeta.delete_temp("jiaoshui")
    |> PlayerMeta.delete_temp("peiyu")
    |> PlayerMeta.delete_temp("zhonghua")
  end

  defp add_exp(stats, delta),
    do: %{stats | combat_exp: (stats.combat_exp || 0) + delta}

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(_), do: true

  # chinesed.c chinese_number 逐条移植（0..<10000 覆盖 pot/exp 奖励全域）
  defp chinese_number(i) when i < 0, do: "负" <> chinese_number(-i)
  defp chinese_number(i) when i < 11, do: Enum.at(@c_num, i)
  defp chinese_number(i) when i < 20, do: "十" <> Enum.at(@c_num, i - 10)

  defp chinese_number(i) when i < 100 do
    case div(i, 10) do
      1 -> "十" <> chinese_number(rem(i, 10))
      d -> Enum.at(@c_num, d) <> "十" <> chinese_number(rem(i, 10))
    end
  end

  defp chinese_number(i) when i < 1000 do
    lead = Enum.at(@c_num, div(i, 100)) <> "百"

    case rem(i, 100) do
      0 -> lead
      r when r < 10 -> lead <> "零" <> chinese_number(r)
      r -> lead <> chinese_number(r)
    end
  end

  defp chinese_number(i) when i < 10_000 do
    lead = Enum.at(@c_num, div(i, 1000)) <> "千"

    case rem(i, 1000) do
      0 -> lead
      r when r < 100 -> lead <> "零" <> chinese_number(r)
      r -> lead <> chinese_number(r)
    end
  end

  defp chinese_number(i) do
    lead = chinese_number(div(i, 10_000)) <> "万"

    case rem(i, 10_000) do
      0 -> lead
      r when r < 1000 -> lead <> "零" <> chinese_number(r)
      r -> lead <> chinese_number(r)
    end
  end
end
