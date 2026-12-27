defmodule Kantele.World.QuanzhenZhangyaoAccept do
  @moduledoc """
  #57 全真掌药道长 `accept_object/2`（`d/quanzhen/npc/zhangyao.c:65-148`）：
  龟甲（`clone_lib:guijia`）/ 茯苓（`quanzhen:fuling`）双材料炼龟苓膏状态机。

  LPC 四分支（每种材料各四支）：

  - 材料不匹配 → `notify_fail("掌药道长摇头道：这不是配药的材料。\\n")`；
  - 已持另一味材料 → 炼成 `quanzhen:gao` 赠予赠予者，清空两味材料标记；
    （注：LPC 在茯苓分支里也写「接过龟甲」，此处逐字保留原版文案）
  - 本味材料已交过 → `write("掌药道长摇了摇头，说道：这<材>我已经有了。\\n")` 拒收；
  - 首次交本味材料 → 置 `set_temp("<flag>", 1)` + 对应「就缺另一味」文案，销毁材料。

  NPC 的 `query_temp("guijia")` / `query_temp("fuling")` 在 ex 侧以房间 state
  `"quanzhen_zhangyao/guijia"` / `"quanzhen_zhangyao/fuling"` 持久化。
  """

  alias Kalevala.Event
  alias Kantele.World.Room

  @guijia_ids ["clone_lib:guijia", "clone_lib:items.guijia", "guijia"]
  @fuling_ids ["quanzhen:fuling", "quanzhen:items.fuling", "fu ling"]
  @gao "quanzhen:gao"

  @guijia_state "quanzhen_zhangyao/guijia"
  @fuling_state "quanzhen_zhangyao/fuling"

  @not_material "掌药道长摇头道：这不是配药的材料。"
  @complete "掌药道长接过龟甲，说道：龟甲和茯苓都有了，这副龟苓膏可炼成了。\n"
  @dup_guijia "掌药道长摇了摇头，说道：这龟甲我已经有了。"
  @dup_fuling "掌药道长摇了摇头，说道：这茯苓我已经有了。"
  @need_fuling "掌药道长接过龟甲，笑道：龟甲有了，就缺茯苓了。\n"
  @need_guijia "掌药道长接过茯苓，笑道：茯苓有了，就缺龟甲了。\n"

  def handle(_conn, npc, item_instance, data, _from_name) do
    item_id = Map.get(item_instance, :item_id)
    room_id = Map.get(npc, :room_id)
    guijia? = item_id in @guijia_ids
    fuling? = item_id in @fuling_ids

    cond do
      !guijia? and !fuling? ->
        decline(data, @not_material)

      guijia? ->
        cond do
          truthy?(Room.get_state_by_id(room_id, @fuling_state)) ->
            finish(data, item_instance, room_id)

          truthy?(Room.get_state_by_id(room_id, @guijia_state)) ->
            decline(data, @dup_guijia)

          true ->
            Room.put_state_by_id(room_id, @guijia_state, 1)
            accept(data, item_instance, @need_fuling)
        end

      fuling? ->
        cond do
          truthy?(Room.get_state_by_id(room_id, @guijia_state)) ->
            finish(data, item_instance, room_id)

          truthy?(Room.get_state_by_id(room_id, @fuling_state)) ->
            decline(data, @dup_fuling)

          true ->
            Room.put_state_by_id(room_id, @fuling_state, 1)
            accept(data, item_instance, @need_guijia)
        end
    end
  end

  defp finish(data, item_instance, room_id) do
    Room.delete_state_by_id(room_id, @guijia_state)
    Room.delete_state_by_id(room_id, @fuling_state)

    reply(data, %{
      ok: true,
      instance_id: Map.get(item_instance, :id),
      message: @complete,
      grant_items: [@gao]
    })
  end

  defp accept(data, item_instance, message),
    do: reply(data, %{ok: true, instance_id: Map.get(item_instance, :id), message: message})

  defp decline(data, reason), do: reply(data, %{ok: false, reason: reason})

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(_), do: true

  defp reply(data, payload) do
    case Map.get(data, :reply_to) do
      pid when is_pid(pid) ->
        send(pid, %Event{from_pid: self(), topic: "give_character_object/result", data: payload})

      _ ->
        :ok
    end
  end
end
