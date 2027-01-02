defmodule Kantele.Character.ShaolinCallbackEvent do
  @moduledoc """
  少林延时 `call_out` 回调（在**角色进程**内执行）。

  LPC 的 `call_out("processing", 3, ob)` / `call_out("trapping", 20, ob, room)`
  之类回调需要读玩家 `family` / `guilty` / `temp`，并在分支里继续 `call_out`
  链式调度，所以不能只靠 `Kantele.Character.TrapEvent` 的纯副作用列表。
  本模块承接 `"shaolin/callback"` 事件，入口由
  `Kantele.World.RoomActions.Shaolin.Init` / `Zhushe.Move` 通过
  `Kantele.World.RoomActions.Shaolin.Support.schedule_callback/3` 安排。

  ## 移植的回调族

  - `:jlyuan_processing` / `:jlyuan_responsing` / `:jlyuan_beating`
    —— `d/shaolin/jlyuan.c` 戒律院三连审（3 秒 → 3/随机 0..2 秒链 → 3 秒）
  - `:shulin_trapping` —— `d/shaolin/shulin9.c` / `shulin11.c` / `shulin13.c`
    20 秒竹签陷阱后押送戒律院、恢复随机四向出口
  - `:zhushe_fainting` —— `d/shaolin/zhushe.c` 20 秒后乔三槐苏醒/死亡
  """

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Records
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Shaolin.Support

  @jlyuan "shaolin:jianyu"
  @trial_room "shaolin:jlyuan"
  @start_room "city:kedian"

  @processing_text "\n你定了定神，抬头细看，只见数十名持刀僧人将你团团围起来，\n" <>
                     "一片雪亮的刀光逼得你眼都睁不开。正前方的高台上放着一把\n" <>
                     "太师椅，居中高坐着位白须白眉的老僧，脸色铁青，目射精光，\n" <>
                     "狠狠地瞪着你。\n\n\n"

  @outsider_trial "玄痛一声大喝：尔等大胆狂徒，擅闯本寺护法松林，意在不轨，该当何罪！" <>
                    "堂堂少林寺，岂能容你等宵小如此胡作非为！执法僧兵何在！\n\n"

  @guilty_one_trial "$N！你离寺仅有数日，却在外杀人越货，胡作非为，" <>
                      "累犯大戒，败坏本寺千载清誉！你该当何罪？！执法僧兵何在！\n\n"

  @guilty_three_trial "$N！本寺护法松林历代向来不许门人弟子擅入，" <>
                        "你擅闯此地，意在不轨，该当何罪！执法僧兵何在！\n\n"

  @guilty_two_pardon "玄痛盯着$N看了半饷，说道：$N，你惩恶扬善，锄暴安" <>
                       "良，当得表彰，但出家人首戒杀生，你伤害人命，乃是僧家的重罪！ " <>
                       "你去罢，下次定不轻饶！\n\n"

  @responsing_text "僧兵大声应道：弟子在！\n"

  @beating_sentence "\n\n玄痛喝道：杖责三百，将$N打入僧监拘押三月，非洗心悔改，" <>
                      "不得释放！意图越狱者罪加一等！\n\n"

  @beating_vision "僧兵们一涌而上，乱棒齐下，$N痛得昏了过去......\n"

  @trapping_release "僧兵们把$N从陷井里起了出来，送进了戒律院！\n\n\n"

  @qiao_thanks "乔三槐缓缓苏醒了过来，说道: 谢...谢......。\n"
  @qiao_last "\n乔三槐醒了过来，说道: 再往北，往东，往西，南......出路在砖......\n\n"
  @qiao_die "说罢脑袋便软软地垂了下去......"

  def run(conn, %{data: %{kind: kind} = data}) do
    case kind do
      :jlyuan_processing -> processing(conn, data)
      :jlyuan_responsing -> responsing(conn, data)
      :jlyuan_beating -> beating(conn, data)
      :shulin_trapping -> shulin_trapping(conn, data)
      :zhushe_fainting -> zhushe_fainting(conn, data)
      _ -> conn
    end
  end

  def run(conn, _event), do: conn

  # ---- d/shaolin/jlyuan.c ----

  defp processing(conn, %{room_id: room_id}) do
    character = Support.current(conn)

    if character.room_id != room_id do
      conn
    else
      conn = Helpers.render_to_player(conn, @processing_text)
      conn = broadcast_named(conn, room_id, @outsider_trial, character.name)
      family = Map.get(character.meta || %{}, :family) || %{}
      shaolin? = Map.get(family, :name) == "少林派"
      guilty = Map.get(character.meta || %{}, :guilty, 0) || 0

      cond do
        not shaolin? ->
          conn

        guilty == 1 ->
          broadcast_named(conn, room_id, @guilty_one_trial, character.name)

        guilty == 3 ->
          broadcast_named(conn, room_id, @guilty_three_trial, character.name)

        guilty == 2 ->
          conn
          |> broadcast_named(room_id, @guilty_two_pardon, character.name)
          |> clear_guilty_and_release()

        true ->
          conn
      end
      |> maybe_schedule_responsing(shaolin? and guilty == 2)
    end
  end

  defp maybe_schedule_responsing(conn, true), do: conn

  defp maybe_schedule_responsing(conn, false) do
    Support.schedule_callback(
      Support.pid(conn),
      %{kind: :jlyuan_responsing, room_id: @trial_room, round: 3},
      3_000
    )

    conn
  end

  defp responsing(conn, %{room_id: room_id, round: round}) do
    character = Support.current(conn)

    if character.room_id != room_id do
      conn
    else
      conn = broadcast_vision(conn, room_id, @responsing_text)
      round = round - 1

      if round <= 0 do
        Support.schedule_callback(
          Support.pid(conn),
          %{kind: :jlyuan_beating, room_id: room_id},
          3_000
        )
      else
        delay = Support.random(3) * 1_000

        Support.schedule_callback(
          Support.pid(conn),
          %{kind: :jlyuan_responsing, room_id: room_id, round: round},
          delay
        )
      end

      conn
    end
  end

  defp beating(conn, %{room_id: room_id}) do
    character = Support.current(conn)

    if character.room_id != room_id do
      conn
    else
      conn =
        conn
        |> broadcast_vision(room_id, @beating_sentence)
        |> broadcast_vision(room_id, @beating_vision)

      meta = character.meta || %{}
      new_meta = if (Map.get(meta, :guilty, 0) || 0) > 0, do: %{meta | guilty: 0}, else: meta
      character = Support.set_startroom(%{character | meta: new_meta}, @jlyuan)
      conn = put_character(conn, character)
      Records.save(character)

      conn
      |> Helpers.move_to(@jlyuan)
      |> Break.unconcious()
    end
  end

  defp clear_guilty_and_release(conn) do
    character = Support.current(conn)
    meta = character.meta || %{}
    meta = Map.put(meta, :guilty, 0)
    character = Support.set_startroom(%{character | meta: meta}, @start_room)
    Records.save(character)

    conn
    |> put_character(character)
    |> Helpers.move_to("shaolin:guangchang3")
  end

  # LPC `message_vision(..., ob)` 的 `$N` 在文案里指受审玩家本人（「玄痛一声大喝：$N！」），
  # 而 Helpers.broadcast_vision 会把 `$N` 当成 `{npc}`（行动者看到「你」）。
  # 这里先把 `$N` 直接替换成玩家姓名再广播，与原版逐字一致。
  defp broadcast_named(conn, room_id, text, name) do
    Helpers.broadcast_vision(conn, room_id, String.replace(text, "$N", name))
  end

  defp broadcast_vision(conn, room_id, text) do
    Helpers.broadcast_vision(conn, room_id, text)
  end

  # ---- d/shaolin/shulin9.c / shulin11.c / shulin13.c ----

  defp shulin_trapping(conn, %{room_id: room_id}) do
    character = Support.current(conn)

    if character.room_id != room_id do
      conn
    else
      restore_shulin_exits(room_id)

      conn
      |> broadcast_vision(room_id, @trapping_release)
      |> Helpers.move_to(@trial_room)
    end
  end

  # LPC `room->set("exits/<dir>", __DIR__"shulin"+(random(8)+6))`
  defp restore_shulin_exits(room_id) do
    Enum.each(["south", "north", "east", "west"], fn dir ->
      target = "shaolin:shulin#{6 + Support.random(8)}"
      Room.set_exit(room_id, dir, target)
    end)
  end

  # ---- d/shaolin/zhushe.c ----

  defp zhushe_fainting(conn, %{room_id: room_id, qi: qi}) do
    character = Support.current(conn)

    if character.room_id != room_id do
      conn
    else
      conn =
        if qi <= 50 do
          broadcast_vision(conn, room_id, @qiao_thanks)
        else
          conn
          |> broadcast_vision(room_id, @qiao_last)
          |> broadcast_vision(room_id, @qiao_die)
        end

      Helpers.render_to_player(conn, "乔三槐缓缓死了过去。\n")
    end
  end
end
