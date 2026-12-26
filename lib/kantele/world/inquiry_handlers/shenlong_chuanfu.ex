defmodule Kantele.World.InquiryHandlers.ShenlongChuanfu do
  @moduledoc """
  d/shenlong/npc/chuanfu.c chu_hai — 老船夫出海服务。

  LPC 逻辑：
    chu_hai(who)：
      - !query_temp("出海") → 拒绝：“无功不受禄，您还是自己留着吧！”
      - 有 money ≥10000 或 party == "神龙教” → 传送到大海，广播航行文案

  ex 实现：InquiryHandler，kind = "shenlong_chuanfu"。
  UCL 端：`characters.chuanfu.inquiries` 中 `"出海"` 绑定 `{ kind = "shenlong_chuanfu" }`。

  简化模型：首次询问设置 meta.temp["出海"] = 1 并拒绝（需先付资费）；
  再次询问且已置标记 → 传送至 shenlong:dahai。神龙教弟子免资费直接通行。
  """

  import Kalevala.Character.Conn, only: [put_character: 2, render: 4, prompt: 4]

  alias Kantele.World.NpcActions.Helpers
  alias Kantele.Character.Teleport
  alias Kantele.Character.Family
  alias Kantele.Character.Records

  @need_pay "老船夫笑着对你说：无功不受禄，您还是自己留着吧！\n"
  @already_signed "老船夫笑着对你说：资费已付，船随时可以开走。\n"
  @board_msg "老船夫一招手，叫来几个年轻船夫。年轻船夫和你上了船，一声「起锚」船就开走了，但老船夫却没上船……\n"
  @sea_msg "你在海上航行了很久很久……\n"
  @shenlong_free_tpl "老船夫对你说：好！既然这位%{respect}如此看得起我，那我也拼上这条破船，舍命陪君子便了！\n"

  def run(conn, config, data) when is_map(config) and is_map(data) do
    character = current(conn)

    cond do
      Map.get(data, :asker_id) != character.id ->
        conn

      shenlong_member?(character) ->
        do_board(conn, character, @shenlong_free_tpl)

      Map.get(character.meta || %{}, :temp, %{})["出海"] ->
        do_board(conn, character, @already_signed)

      true ->
        set_sail_flag(conn, character)
    end
  end

  def run(_conn, _config, _data), do: _conn

  defp shenlong_member?(character) do
    case Map.get(character.meta || %{}, :family) do
      family when is_map(family) -> Family.name(family) == "神龙教"
      _ -> false
    end
  end

  defp do_board(conn, character, text_tpl) do
    respect = Helpers.respect(character)
    text = String.replace(text_tpl, "%{respect}", respect)

    character =
      %{character |
        meta: %{
          character.meta |
          temp: Map.delete(Map.get(character.meta, :temp) || %{}, "出海")
        }
      }

    new_character = Teleport.teleport(character, "shenlong:dahai")

    Records.save(new_character)
    conn = put_character(conn, new_character)
    conn = render_text(conn, text)
    conn = render_text(conn, @board_msg)
    conn = render_text(conn, @sea_msg)
    conn
  end

  defp set_sail_flag(conn, character) do
    temp = Map.put(Map.get(character.meta, :temp) || %{}, "出海", 1)
    character = %{character | meta: %{character.meta | temp: temp}}

    Records.save(character)
    conn = put_character(conn, character)
    conn = render_text(conn, @need_pay)
    conn
  end

  defp render_text(conn, text) do
    conn
    |> render(Kantele.Character.CommandView, "text", %{text: text})
    |> prompt(Kantele.Character.CommandView, "prompt", %{})
  end

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character
end
