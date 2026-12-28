defmodule Kantele.World.RoomActions.Huashan.Sgyhole.Mianbi do
  @moduledoc """
  思过崖石洞群 `do_mianbi`（`#64`：`d/huashan/sgyhole.c` / `sgyhole2.c` /
  `sgyhole3.c` / `sgyhole4.c`）与 `sgyhole2` 的 `do_think`。

  - `huashan:sgyhole`（基本剑法 20..99）：`1 + random(int * (clever ? 2 : 1))` 点，扣精 15；
  - `huashan:sgyhole2`（祝融剑法 < 10，需基本剑法 > 祝融剑法）：
    `1 + random(int)` 点，扣精 35，`start_busy(2)`；
  - `huashan:sgyhole3`（天外玉龙）：需已会 `can_perform/poyang-jian/long`、
    未 `real_perform/poyang-jian/long`、实战经验 >= 1_000_000、破阳剑法 >= 160、
    精 >= 80；1/15 概率悟出并置 `real_perform/poyang-jian/long = 1`、
    三项技能大幅精进、扣精 75、`start_busy(2)`；
  - `huashan:sgyhole4`（基本剑法 100..150）：`1 + random(int * (clever ? 2 : 1))` 点，
    扣精 35，`start_busy(2)`；
  - `sgyhole2` `think 万剑焚云 from wall`：门控祝融剑法 >= 140、内功 >= 220、
    max_neili >= 1200、精 >= 100、尚未习得 `can_perform/zhurong-jian/wan`；
    1/10 概率悟出、扣精 95、三项技能大幅精进，否则仅 `start_busy(2 + random(4))`。

  LPC `improve_skill(skill, 1500000)` 按项目统一约定折算为 `LearnGate.improve_skill/2`（+1 级）。
  """

  use Kantele.World.RoomAction

  alias Kantele.Character.LearnGate
  alias Kantele.World.RoomActions.Huashan.Common

  @impl true
  def run(conn, %{verb: "do_mianbi", room_id: room_id})
      when room_id in [
             "huashan:sgyhole",
             "huashan:sgyhole2",
             "huashan:sgyhole3",
             "huashan:sgyhole4"
           ] do
    case room_id do
      "huashan:sgyhole" -> basic(conn, room_id, 20, 100, 15, 0)
      "huashan:sgyhole2" -> zhurong(conn, room_id)
      "huashan:sgyhole3" -> poyang(conn, room_id)
      "huashan:sgyhole4" -> basic(conn, room_id, 100, 151, 35, 2)
    end
  end

  def run(conn, %{verb: "do_think", room_id: "huashan:sgyhole2", trailing: arg}) do
    think_wanjian(conn, String.trim(to_string(arg || "")))
  end

  def run(_conn, _params), do: :not_handled

  # ---- 基本剑法石壁（sgyhole / sgyhole4） ----

  defp basic(conn, room_id, min_skill, max_skill, jing_cost, busy_rounds) do
    character = Common.current(conn)
    c_skill = Common.skill(character, "sword")

    cond do
      c_skill < min_skill ->
        Common.vision(conn, room_id, "$N对剑法的了解显然太低，无法领悟石壁内容。\n")

      not LearnGate.can_improve_skill?(Common.stats(character), "sword") ->
        Common.vision(conn, room_id, "$N的实战经验不足，无法领悟石壁内容。\n")

      Common.jing(character) < if(min_skill == 20, do: 20, else: 40) ->
        Common.vision(conn, room_id, "$N太累了，现在无法领悟石壁内容。\n")

      c_skill >= max_skill ->
        Common.vision(conn, room_id, "$N觉得石壁内容太肤浅了。\n")

      true ->
        title = if min_skill == 20, do: "基本剑法", else: "「基本剑法」"
        add = Common.int(character) * if(Common.clever?(character), do: 2, else: 1)
        points = 1 + if(add > 0, do: :rand.uniform(add), else: 0)

        conn =
          conn
          |> Common.vision(
            room_id,
            "$N面对着石壁趺坐静思，良久，对#{title}似有所悟。\n"
          )
          |> Common.damage_vital(:jing, jing_cost)
          |> Common.gain_skill("sword", points)

        if busy_rounds > 0, do: Common.start_busy(conn, busy_rounds), else: conn
    end
  end

  # ---- 祝融剑法石壁（sgyhole2） ----

  defp zhurong(conn, room_id) do
    character = Common.current(conn)
    c_skill = Common.skill(character, "zhurong-jian")

    cond do
      Common.skill(character, "sword") <= c_skill ->
        Common.render(conn, "你对剑法的了解显然太低，无法领悟石壁内容。\n")

      not LearnGate.can_improve_skill?(Common.stats(character), "zhurong-jian") ->
        Common.render(conn, "$N的实战经验不足，无法领悟石壁内容。\n")

      Common.jing(character) < 40 ->
        Common.render(conn, "你精力不能集中，现在无法领悟石壁内容。\n")

      c_skill >= 10 ->
        Common.render(conn, "你觉得石壁内容太肤浅了。\n")

      true ->
        points =
          1 + if(Common.int(character) > 0, do: :rand.uniform(Common.int(character)), else: 0)

        conn
        |> Common.vision(room_id, "$N面对着石壁趺坐静思，良久，对「祝融剑法」似有所悟。\n")
        |> Common.gain_skill("zhurong-jian", points)
        |> Common.damage_vital(:jing, 35)
        |> Common.start_busy(2)
    end
  end

  # ---- 破阳剑法「天外玉龙」石壁（sgyhole3） ----

  defp poyang(conn, room_id) do
    character = Common.current(conn)
    c_skill = Common.skill(character, "poyang-jian")

    cond do
      not Common.truthy?(Common.mark(character, "can_perform/poyang-jian/long")) ->
        Common.render(conn, "你觉得石壁上的内容对你而言过于深奥，一时难以体会。\n")

      Common.truthy?(Common.mark(character, "real_perform/poyang-jian/long")) ->
        Common.render(conn, "你觉得石壁上的内容对你而言过于肤浅。\n")

      Common.combat_exp(character) < 1_000_000 ->
        Common.render(conn, "你的实战经验不足，无法领悟石壁内容。\n")

      c_skill < 160 ->
        Common.render(conn, "你研究了半天，始终无法参悟透石壁上的内容。\n")

      Common.jing(character) < 80 ->
        Common.render(conn, "你精力不能集中，现在无法领悟石壁内容。\n")

      :rand.uniform(15) != 1 ->
        conn
        |> Common.render("你面对着石壁趺坐静思，良久，对「天外玉龙」这招似有所悟，但仍有许多不解之处。\n")
        |> Common.start_busy(2)

      true ->
        conn =
          conn
          |> Common.vision(
            room_id,
            "\n$N面对着石壁趺坐静思，猛然间一声长叹，诸多凡尘旧事已涌上心头，$N终于将「天外玉龙」参悟出来，从此再无疑虑。\n"
          )
          |> boost_three(["sword", "poyang-jian", "martial-cognize"])
          |> Common.render("你学会了「天外玉龙」。\n")
          |> Common.put_mark("real_perform/poyang-jian/long", 1)
          |> Common.damage_vital(:jing, 75)
          |> Common.start_busy(2)

        conn
    end
  end

  # ---- 万剑焚云参悟（sgyhole2） ----

  defp think_wanjian(conn, msg) do
    character = Common.current(conn)

    cond do
      msg == "" ->
        Common.render(conn, "什么？\n")

      true ->
        case String.split(msg, " from ", parts: 2) do
          ["万剑焚云", "wall"] -> think_wanjian_gates(conn, character)
          ["万剑焚云", _] -> Common.render(conn, "这里没什么给你参悟的啊！\n")
          _ -> Common.render(conn, "你想参悟什么？\n")
        end
    end
  end

  defp think_wanjian_gates(conn, character) do
    cond do
      Common.busy?(character) ->
        Common.render(conn, "你现在正忙着呢。\n")

      Common.fighting?(character) ->
        Common.render(conn, "你在战斗哦？！小心，来了！！！\n")

      Common.truthy?(Common.mark(character, "can_perform/zhurong-jian/wan")) ->
        Common.render(conn, "你不是已经会了吗？\n")

      Common.skill(character, "zhurong-jian") < 140 ->
        Common.render(conn, "你祝融剑法不够娴熟，无法贯通石壁上的绝学！\n")

      Common.skill(character, "force") < 220 ->
        Common.render(conn, "你内功修为不够，无法贯通石壁上的绝学！\n")

      Common.max_neili(character) < 1200 ->
        Common.render(conn, "你的内力修为不足，无法贯通石壁上的绝学！\n")

      Common.jing(character) < 100 ->
        Common.render(conn, "你的精力无法集中，无法领悟石壁上的绝学！\n")

      true ->
        conn = Common.start_busy(conn, 3 + :rand.uniform(4))

        if :rand.uniform(10) != 1 do
          Common.render(conn, "你仔细参悟石壁上的绝学，若有所悟，但是始终无法融会贯通！\n")
        else
          conn
          |> Common.damage_vital(:jing, 95)
          |> Common.start_busy(1 + :rand.uniform(4))
          |> Common.render("猛然间，你一声长啸，胸中豁然贯通，再无疑虑。\n")
          |> Common.render("你终于通晓了绝学「万剑焚云」。\n")
          |> Common.put_mark("can_perform/zhurong-jian/wan", 1)
          |> boost_three(["sword", "zhurong-jian", "martial-cognize"])
        end
    end
  end

  defp boost_three(conn, skills) do
    stats =
      Enum.reduce(skills, Common.stats(Common.current(conn)), fn skill, acc ->
        {acc2, _improved} = LearnGate.improve_skill(acc, skill)
        acc2
      end)

    Common.put_stats(conn, stats)
  end
end
