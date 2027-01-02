defmodule Kantele.World.ItemDescHandlers.PigRules do
  @moduledoc """
  数据驱动动态 `item_desc`：拱猪规则说明（`look rules`，P5-4ad，移植自
  `d/city/eproom.c` 等四间拱猪房）。

  对应 LPC `look_rules()`：向玩家显示拱猪牌局规则文本，帮助初次入座的
  玩家了解 sit/leave/deal/bid/pass/play/refresh/skip/claim 九个动词的用法。

  渲染文本硬编码于本模块（与 LPC `look_rules` 返回字符串等价），不依赖
  房间 state。

  UCL 示例：

      item_desc = {
       rules = { kind = "pig_rules" }
      }
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView

  @default_text "这里没有这个东西。\n"

  @rules ~s"""
  拱猪规则：
    本游戏由四人参与，使用一副牌（不含大小王），每人 13 张。

    动词说明：
      sit    坐下入座（需要空位）
      leave  离开座位（牌局结束后方可离开）
      deal   发牌（由庄家发起，所有人就座后可发）
      bid    出价/叫分（决定本局底分）
      pass   放弃出牌或过牌
      play   出牌（出一张牌）
      refresh 刷新手牌视图
      skip   跳过本轮出牌
      claim  宣称本局得分（结算时调用）

    详见 help pig_cmds 与 help pig_rules。
  """

  def run(context, requester, _params) do
    text = render_text(context)
    render(context, requester.pid, CommandView, "text", %{text: ensure_newline(text)})
  end

  defp render_text(_context), do: @rules

  defp ensure_newline(text) when is_binary(text), do: String.trim_trailing(text) <> "\n"
  defp ensure_newline(_text), do: @default_text
end
