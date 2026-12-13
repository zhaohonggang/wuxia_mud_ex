defmodule Kantele.Character.HpView do
  @moduledoc """
  hp 命令的展示（assigns 为命令层展开后的纯值）
  """

  use Kalevala.Character.View

  alias Kalevala.Character.Conn.EventText

  def render("display", assigns) do
    %EventText{
      topic: "Character.Hp",
      data: assigns,
      text: render("_display", assigns)
    }
  end

  def render("_display", assigns) do
    %{vitals: vitals, potential: potential, learned_points: learned_points} = assigns
    food = Map.get(vitals, :food, 0)

    """
    ╔════════════════════════════════════════════
    ║ {room-title}#{assigns.name}{/room-title}
    ╠════════════════════════════════════════════
    ║ 精气：{sp}#{vitals.jing}/#{vitals.max_jing}{/sp}　精力：#{vitals.jingli}/#{vitals.max_jingli}
    ║ 气血：{hp}#{vitals.qi}/#{vitals.max_qi}{/hp}　内力：{ep}#{vitals.neili}/#{vitals.max_neili}{/ep}
    ║ 食物：#{food}　潜能：#{max(potential - learned_points, 0)}
    ║ 实战经验 #{assigns.combat_exp}
    ║ #{craze_line(assigns)}
    ║ #{protection_line(assigns)}
    ╚════════════════════════════════════════════
    """
  end

  # LPC hp.c:82-88：
  #   【死亡保护】 = skybook/guard/death >= 1 ? 保護中 : 無保護
  #   【杀戮保护】 = die_guard 条件 ? 保護中 : 無保護
  defp protection_line(assigns) do
    death = if Map.get(assigns, :death_protected), do: "保護中", else: "無保護"
    kill = if Map.get(assigns, :kill_protected), do: "保護中", else: "無保護"
    "【死亡保护】 #{death}　【杀戮保护】 #{kill}"
  end

  # LPC hp.c:220-234 的愤怒行：
  #   满怒 → 「【 愤 怒 】  竖发冲冠（光明磊落）/ 怒火中烧」
  #   未满 → 「【 愤 怒 】 craze/ max (+jianu)」
  #   零   → 「【 平 和 】   ---------」
  defp craze_line(assigns) do
    craze = Map.get(assigns, :craze) || 0

    cond do
      craze <= 0 ->
        "【 平 和 】   ---------"

      Map.get(assigns, :most_craze) ->
        label = if Map.get(assigns, :personality) == "光明磊落", do: "竖发冲冠", else: "怒火中烧"
        "【 愤 怒 】  #{label}"

      true ->
        max_craze = Map.get(assigns, :max_craze) || 0
        jianu = Map.get(assigns, :jianu) || 0

        "【 愤 怒 】 #{pad(craze, 5)}/ #{pad(max_craze, 5)} (+#{pad(jianu, 3)})"
    end
  end

  defp pad(value, width), do: value |> to_string() |> String.pad_leading(width)
end
