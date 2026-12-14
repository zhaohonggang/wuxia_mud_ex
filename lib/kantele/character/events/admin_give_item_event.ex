defmodule Kantele.Character.AdminGiveItemEvent do
  @moduledoc """
  LPC `giftall`/`giveall` 的目标侧执行端。

  EX 角色状态由 Foreman 持有，发放者不能直接改别人背包；因此由发放者发送
  `admin/give-item` 事件，目标进程自行写入 inventory 并显示火凤降礼文案。
  """

  use Kalevala.Character.Event

  import Kalevala.Character.Conn, only: [put_character: 2, render: 4]

  alias Kantele.Character.CommandView

  @hiw "\e[1;37m"
  @hir "\e[1;31m"
  @hic "\e[1;36m"
  @hig "\e[1;32m"
  @nor "\e[0m"

  @gift_text @hiw <>
               "\n\n忽然从极高极远的天空中极速降下一只浑身烈焰的" <>
               @hir <>
               "火凤" <>
               @hiw <>
               "，周身闪耀七彩光芒。\n" <>
               @nor <>
               @hic <>
               "它爪下似乎抓着什么东西，突然" <>
               @hir <>
               "火凤" <>
               @hic <>
               "松开脚爪，有个东西直向你掉落下来。\n" <>
               @nor <>
               @hig <>
               "你猛一提气纵身一跃丈高将此物抓在手中，又潇洒的飘落地面。\n\n" <> @nor

  def run(conn, %{data: %{item: item}}) when not is_nil(item) do
    character = conn.character
    inventory = [item | character.inventory || []]
    conn = put_character(conn, %{character | inventory: inventory})

    render(conn, CommandView, "text", %{text: @gift_text})
  end

  def run(conn, _event), do: conn
end
