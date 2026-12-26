defmodule Kantele.World.RoomActions.Register.Yanluodian.Wash do
  @moduledoc """
  `d/register/yanluodian.c` 的 `do_wash`（`add_action("do_wash", "washto")`，
  阎罗殿忘忧池洗点）。

  ## LPC 原文（`d/register/yanluodian.c:88-142`）

      sscanf(arg, "%d %d %d %d", tmpstr, tmpint, tmpcon, tmpdex) != 4 → 格式提示
      各项 10..30，总和 80 → 逐项精确提示
      receive_damage 无；写 str/int/con/dex，kar/per = 5 + random(26)
      write("你跳入忘忧池，顿时被一股激流卷了进去。\\n")
      write("只听“啪”的一声，你被湿漉漉的抛了出来。\\n")
      write("你这次获得的四项先天天赋分别是：...")
      me->set_temp("washed", 1)

  ## ex 对应

  - 与 `Kantele.Character.SetupController` 的 `validate_washto/5` + `apply_washto/5`
    同公式、同门序；本 handler 让玩家在阎罗殿内直接输入 `washto <str> <int> <con> <dex>`
    时也能执行（对应 LPC `add_action` 激活的房间动词）
  - `kar/per` 随机 `5 + :rand.uniform(26) - 1`（LPC `5 + random(26)`，5..30）
  - `washed` 标记写 `meta.temp["washed"]`，与 `Born` handler 同源
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Records
  alias Kantele.World.RoomActions.Helpers

  @format_msg "指令格式：washto <膂力> <悟性> <根骨> <身法>\n      如：washto 20 20 20 20\n属性帮助：help attribute\n"
  @enter_msg "你跳入忘忧池，顿时被一股激流卷了进去。\n"
  @exit_msg "只听“啪”的一声，你被湿漉漉的抛了出来。\n"

  @impl true
  def run(conn, %{verb: "washto", trailing: arg}) do
    do_wash(conn, String.trim(arg || ""), &:rand.uniform/1)
  end

  def run(conn, _params), do: conn

  def do_wash(conn, arg, roll \\ &:rand.uniform/1) do
    case parse_four(arg) do
      nil ->
        Helpers.render_to_player(conn, @format_msg)

      [str, int, con, dex] ->
        cond do
          str > 30 ->
            Helpers.render_to_player(conn, "你所选择的膂力参数不能大于30。\n")

          str < 10 ->
            Helpers.render_to_player(conn, "你所选择的膂力参数不能小于10。\n")

          int > 30 ->
            Helpers.render_to_player(conn, "你所选择的悟性参数不能大于30。\n")

          int < 10 ->
            Helpers.render_to_player(conn, "你所选择的悟性参数不能小于10。\n")

          con > 30 ->
            Helpers.render_to_player(conn, "你所选择的根骨参数不能大于30。\n")

          con < 10 ->
            Helpers.render_to_player(conn, "你所选择的根骨参数不能小于10。\n")

          dex > 30 ->
            Helpers.render_to_player(conn, "你所选择的身法参数不能大于30。\n")

          dex < 10 ->
            Helpers.render_to_player(conn, "你所选择的身法参数不能小于10。\n")

          str + int + con + dex != 80 ->
            Helpers.render_to_player(conn, "你所选择的属性总和必须为80。\n")

          true ->
            character = current(conn)
            stats = character.meta.stats || %Kantele.Character.Stats{}
            kar = 5 + roll.(26) - 1
            per = 5 + roll.(26) - 1

            stats = %{stats | str: str, int: int, con: con, dex: dex, kar: kar, per: per}
            meta = character.meta
            temp = Map.put(meta.temp || %{}, "washed", 1)
            character = %{character | meta: %{meta | stats: stats, temp: temp}}
            Records.save(character)

            summary =
              "\n你这次获得的四项先天天赋分别是：\n" <>
                "膂力：【 #{str} 】 悟性：【 #{int} 】 " <>
                "根骨：【 #{con} 】 身法：【 #{dex} 】\n" <>
                "如果你满意，就去投胎(born)吧！方法如<born 扬州人氏>\n\n"

            conn
            |> Helpers.render_to_player(@enter_msg)
            |> Helpers.render_to_player(@exit_msg)
            |> Helpers.render_to_player(summary)
            |> put_character(character)
        end
    end
  end

  # LPC `sscanf(arg, "%d %d %d %d", ...)` 只取前 4 个整数，多余尾参忽略。
  defp parse_four(arg) do
    parts = String.split(arg, ~r/\s+/, trim: true)

    case Enum.map(Enum.take(parts, 4), &Integer.parse/1) do
      [{a, ""}, {b, ""}, {c, ""}, {d, ""}] when length(parts) >= 4 -> [a, b, c, d]
      _ -> nil
    end
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
