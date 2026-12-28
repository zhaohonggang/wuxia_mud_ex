defmodule Kantele.World.RoomActions.Wudu.Vetoes do
  @moduledoc """
  #65 五毒教 `valid_leave` 特化（经 `Kantele.World.Room.check_exit_vetoes/4` 调用）。

  - `baidu1`：往 `south` 且五毒教弟子在场、非本教弟子 → 拦路；
  - `chufang`：携带 `baozi` / `hulu` 离房 → 分别提示「吃完包子再走嘛！」/「你不能把葫芦带走！」；
  - `damen`：往 `east` 且沙千里在场 → 走 `Kantele.Npc.Guarder.permit_pass/1`（门派/携带者判定）；
  - `qiandu1`：往 `north` 且五毒教弟子在场、非本教弟子 → 拦路；
  - `taohua`：往 `northwest` 放行；其它方向且非五毒教、未带诸葛行军散、`max_neili < 1000`
    → 香气迷晕、`qi -50`、1 秒后昏倒并 deny；
  - `wandu1`：往 `south` 且何红药在场、师父不是何铁手 → 拦路。

  UCL 里转换器残留的 5 条无/`LpcCondition` 不可求值 `valid_leave` 已移除，
  改由本模块按 LPC 原序精确执行。
  """

  alias Kantele.World.Item, as: ItemDef
  alias Kantele.World.NpcActions.Helpers, as: NpcHelpers
  alias Kantele.World.RoomActions.Wudu.TaohuaFall

  def check(%{id: "wudu:baidu1"}, _context, mover, "south") do
    if npc_present?("wudu:baidu1", "jiao tu") and family_name(mover) != "五毒教" do
      {:deny, "五毒教徒忽然挡住你，厉声喝道：这位#{NpcHelpers.respect(mover)}鬼头鬼脑的想干什么？\n"}
    else
      :allow
    end
  end

  def check(%{id: "wudu:chufang"}, _context, mover, _dir) do
    cond do
      carries?(mover, "baozi") ->
        {:deny, "吃完包子再走嘛！\n"}

      carries?(mover, "hulu") ->
        {:deny, "你不能把葫芦带走！\n"}

      true ->
        :allow
    end
  end

  def check(%{id: "wudu:damen"}, context, mover, "east") do
    if npc_present?("wudu:damen", "sha qianli") do
      case Kantele.Npc.Guarder.permit_pass(
             my_family: "五毒教",
             guest_family: family_name(mover),
             guest_born_family: born_family(mover),
             guest_master_id: master_name(mover),
             carried_families: carried_families(mover),
             msgs: %{
               refuse_other: "$N身形一晃，挡在$n跟前，厉声说道：非本教弟子，不得进入本教禁地。\n",
               refuse_carry: "$N对$n喝道：你背上背的是什么人？快给我放下来！\n"
             }
           ) do
        {:deny, msg} -> {:deny, msg, effects: [{:vision, msg}]}
        other -> other
      end
    else
      :allow
    end
  end

  def check(%{id: "wudu:qiandu1"}, _context, mover, "north") do
    if npc_present?("wudu:qiandu1", "di zi") and family_name(mover) != "五毒教" do
      {:deny, "五毒教弟子忽然挡住你，厉声喝道：这位#{NpcHelpers.respect(mover)}鬼头鬼脑的想干什么？\n"}
    else
      :allow
    end
  end

  def check(%{id: "wudu:taohua"} = room, _context, mover, dir) when dir != "northwest" do
    # LPC `userp(who)` 门：仅玩家受瘴气影响
    if Map.get(mover, :id, "") |> String.starts_with?("player:") and
         family_name(mover) != "五毒教" and
         not carries?(mover, "xingjun san") and
         max_neili(mover) < 1000 do
      effects = [
        {:vision, "只闻一阵浓郁的香气袭来……$N顿时觉得头重脚轻。\n"},
        {:damage, :qi, 50}
      ]

      TaohuaFall.schedule(Map.get(mover, :pid), room.id)

      {:deny, "你禁不住踉跄了几下，两腿突然一软。\n\n", effects: effects}
    else
      :allow
    end
  end

  def check(%{id: "wudu:wandu1"}, _context, mover, "south") do
    if npc_present?("wudu:wandu1", "he hongyao") and master_name(mover) != "何铁手" do
      {:deny, "何红药身形一晃，挡住你喝道：没有教主准许，谁也不得进入本教圣地。\n"}
    else
      :allow
    end
  end

  def check(_room, _context, _mover, _dir), do: :allow

  # ---- helpers ----

  defp npc_present?(room_id, keyword) do
    room_id
    |> Kantele.World.Room.npc_characters_by_id()
    |> List.wrap()
    |> Enum.any?(fn char ->
      meta = Map.get(char, :meta) || %{}

      aliases =
        Map.get(meta, :aliases) || Map.get(meta, "aliases") || Map.get(char, :aliases) || []

      Enum.any?(List.wrap(aliases), &String.contains?(to_string(&1), keyword))
    end)
  end

  defp carries?(mover, keyword) do
    (Map.get(mover, :inventory) || [])
    |> Enum.any?(fn inst ->
      item = ItemDef.instance_item(inst)
      ItemDef.matches?(item, keyword)
    end)
  end

  defp family_name(mover) do
    family = (mover.meta && mover.meta.family) || %{}
    Map.get(family, :name) || Map.get(family, "name") || Map.get(family, "family_name")
  end

  defp born_family(mover) do
    family = (mover.meta && mover.meta.family) || %{}
    Map.get(family, :born_family) || Map.get(family, "born_family")
  end

  defp master_name(mover) do
    family = (mover.meta && mover.meta.family) || %{}
    Map.get(family, :master_name) || Map.get(family, "master_name")
  end

  defp max_neili(mover) do
    vitals = (mover.meta && mover.meta.vitals) || %{}
    Map.get(vitals, :max_neili) || Map.get(vitals, "max_neili") || 0
  end

  # LPC `all_inventory(me)` 中被背着的人的门派；`meta.carrying` 是 EX 等价。
  defp carried_families(mover) do
    carrying = get_in(mover, [:meta, :carrying]) || []
    Enum.map(List.wrap(carrying), &family_name/1) |> Enum.reject(&is_nil/1)
  end
end
