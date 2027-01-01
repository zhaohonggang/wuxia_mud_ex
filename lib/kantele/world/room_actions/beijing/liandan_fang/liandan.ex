defmodule Kantele.World.RoomActions.Beijing.LiandanFang.Liandan do
  @moduledoc """
  `d/beijing/liandan_fang.c` 的 `do_liandan`（`add_action("do_liandan", "liandan")`）。

  炼丹炉炼制丹药，两步：投炉+延时结算。

  第 1 步（run/2）：守门（busy / temp liandan 1/2/3/4 / jing/qi>=80）→
  message_vision 投炉 → set_temp("liandan", 3) → start_busy(time) →
  time*1000ms 后经 trap/effect 的 {:liandan_finish} 伪效果结算。

  第 2 步（finish/1）：environment 守卫 → receive_damage jing/qi 50+random(30) →
  三条随机分支（珍品失败 / 珍品丹 / 普通丹）→ 发物 + liandan-shu 提升。

  LPC 依据：`d/beijing/liandan_fang.c` do_liandan / liandan
  """

  use Kantele.World.RoomAction

  alias Kalevala.Event
  alias Kantele.World.RoomActions.Huashan.Common

  @room_id "beijing:liandan_fang"
  @flag "liandan"

  @sm_list ~w[danS_1 danS_2 danS_3 danS_4 danS_5 danM_5 danM_9 danA_5 danB_6 danC_5 danD_6]
  @normal_list ~w[danM_3 danM_4 danM_7 danM_8 danA_3 danA_4 danB_3 danB_4 danB_5 danC_4 danD_3 danD_4 danD_5]

  @msg_busy "等你有空了再说吧。\n"
  @msg_not_started "炼丹之地，切勿滋扰。\n"
  @msg_no_materials "原料都没有，炼什么啊？\n"
  @msg_crafting "丹药炼制中，请勿分心。\n"
  @msg_finished "炼制成功，快去复命吧。\n"
  @msg_low_vitals "你现在的精神状况无法炼制丹药。\n"

  @vision_step1 "$N将原料药材一一放进炉中，盘腿坐下，闭目静待。\n"
  @vision_failure "正当$N昏昏然的时候，一阵刺鼻的气味从炉中冲出，$N急忙开炉取药，结果被弄得个灰头土脸。\n"
  @vision_special "炉顶青烟渐渐转淡，蓦然一道金光闪过，$N不禁吃了一惊，此时丹药气味渐浓，$N赶紧把炼制而成的丹丸取出。\n"
  @vision_normal "炉顶青烟渐渐转淡，丹药气味渐浓，$N高兴地把炼制而成的丹丸取出。\n"

  @skill_cap 400

  @impl true
  def run(conn, %{verb: "liandan", trailing: _arg, room_id: @room_id}) do
    liandan(conn)
  end

  def run(_conn, _params), do: :not_handled

  defp liandan(conn) do
    character = Common.current(conn)

    cond do
      Common.busy?(character) ->
        Common.render(conn, @msg_busy)

      Map.get(Common.temp(character), @flag, 0) < 1 ->
        Common.render(conn, @msg_not_started)

      Map.get(Common.temp(character), @flag, 0) < 2 ->
        Common.render(conn, @msg_no_materials)

      Map.get(Common.temp(character), @flag, 0) == 3 ->
        Common.render(conn, @msg_crafting)

      Map.get(Common.temp(character), @flag, 0) == 4 ->
        Common.render(conn, @msg_finished)

      Common.jing(character) < 80 or Common.qi(character) < 80 ->
        Common.render(conn, @msg_low_vitals)

      true ->
        time = 4 + :rand.uniform(15)

        conn
        |> Common.vision(@room_id, @vision_step1)
        |> Common.put_temp(@flag, 3)
        |> Common.start_busy(time)
        |> schedule_finish(character.pid, time)
    end
  end

  defp schedule_finish(conn, pid, time) do
    if is_pid(pid) do
      :timer.apply_after(time * 1000, __MODULE__, :fire, [pid, @room_id])
    end

    conn
  end

  def fire(pid, _room_id) when is_pid(pid) do
    send(pid, %Event{
      from_pid: self(),
      topic: "trap/effect",
      data: %{effects: [{:liandan_finish}]}
    })

    :ok
  end

  def fire(_pid, _room_id), do: :ok

  def finish(conn) do
    character = Common.current(conn)

    if character.room_id != @room_id do
      conn
    else
      skill = max(Common.skill(character, "liandan-shu"), 1)
      int_val = Common.int(character)

      conn =
        conn
        |> Common.damage_vital(:jing, 49 + :rand.uniform(30))
        |> Common.damage_vital(:qi, 49 + :rand.uniform(30))
        |> Common.delete_temp(@flag)

      conn =
        cond do
          :rand.uniform(skill) <= 100 and :rand.uniform(5) == 1 ->
            # 珍品分支（失败）
            conn
            |> Common.vision(@room_id, @vision_failure)
            |> Common.put_temp(@flag, 1)

          :rand.uniform(skill) > 101 and :rand.uniform(10) == 1 ->
            # 次品分支（珍品丹）
            item = Enum.random(@sm_list)

            conn =
              conn
              |> Common.vision(@room_id, @vision_special)
              |> Common.render("你炼成了珍品「#{item}」。\n")
              |> Common.give_item("beijing:#{item}")

            conn =
              if skill < @skill_cap do
                conn
                |> Common.gain_skill("liandan-shu", int_val + 10)
                |> Common.render("在炼丹过程中你的「炼丹术」提高了！\n")
              else
                conn
              end

          true ->
            # 普通分支
            item = Enum.random(@normal_list)

            conn =
              conn
              |> Common.vision(@room_id, @vision_normal)
              |> Common.render("你炼成了「#{item}」。\n")
              |> Common.give_item("beijing:#{item}")

            conn =
              if skill < @skill_cap do
                conn
                |> Common.gain_skill("liandan-shu", div(int_val, 4) + 1)
                |> Common.render("在炼丹过程中你的「炼丹术」提高了！\n")
              else
                conn
              end
        end

      conn
    end
  end
end
