defmodule Kantele.World.NpcInit.Taishan do
  @moduledoc """
  泰山区 NPC 的 `init()`：刀客、剑客、白/红/青衣武士迎接盟主。

  LPC 源：`d/taishan/npc/{dao-ke,jian-ke,wei-shi1,wei-shi2,wei-shi3}.c` `init()`。

  在玩家进屋时，NPC 先在 `/d/taishan/fengchan` 查找「mengzhu」，若玩家 id 与
  mengzhu id 相同，则 `message_vision` 致意文案：

  - 刀客：`刀客向$N躬身为礼，说道：盟主您老人家好！`
  - 剑客：`剑客向$N躬身为礼，说道：盟主您老人家好！`
  - 白衣武士：`白衣武士举起长剑，向$N齐声大喊：盟主万岁，万岁，万万岁！`
  - 红衣武士：`红衣武士举起长剑，向$N齐声大喊：盟主万岁，万岁，万万岁！`
  - 青衣武士：`青衣武士举起长剑，向$N齐声大喊：盟主万岁，万岁，万万岁！`

  ## 已知差异

  ex 中 `mengzhu` 尚未作为独立 NPC 建模于 `taishan.ucl`，`find_living("mengzhu")`
  无对应全量角色检索。故按 `player.id == "mengzhu"` 近似判定是否为盟主；
  若后续补全 mengzhu NPC，可在此改为在 `taishan:fengchan` 房间中查找 mengzhu
  实体并比对 id，以完全对齐 LPC 语义。
  """

  @mengzhu_id "mengzhu"

  @greetings %{
    "刀客" => "刀客向{name}躬身为礼，说道：盟主您老人家好！\n",
    "剑客" => "剑客向{name}躬身为礼，说道：盟主您老人家好！\n",
    "白衣武士" => "白衣武士举起长剑，向{name}齐声大喊：盟主万岁，万岁，万万岁！\n",
    "红衣武士" => "红衣武士举起长剑，向{name}齐声大喊：盟主万岁，万岁，万万岁！\n",
    "青衣武士" => "青衣武士举起长剑，向{name}齐声大喊：盟主万岁，万岁，万万岁！\n"
  }

  @taishan_names ["刀客", "剑客", "白衣武士", "红衣武士", "青衣武士"]

  @doc "玩家进屋时触发 NPC init()；返回 `{:vision, 文案}` 或 `:skip`。"
  def init(npc, player, conn) do
    cond do
      taishan_init?(npc) and mengzhu?(player) ->
        text = greeting_for(npc, player.name)
        {:vision, text}

      true ->
        :skip
    end
  end

  defp taishan_init?(%{name: name}) when is_binary(name), do: name in @taishan_names

  defp taishan_init?(%{meta: %{aliases: aliases}}) when is_list(aliases) do
    Enum.any?(aliases, &(&1 in @taishan_names))
  end

  defp taishan_init?(_), do: false

  defp mengzhu?(%{id: id}) when is_binary(id), do: id == @mengzhu_id
  defp mengzhu?(_), do: false

  defp greeting_for(%{name: name}, player_name) do
    case Map.get(@greetings, name) do
      nil -> ""
      text -> String.replace(text, "{name}", player_name)
    end
  end
end
