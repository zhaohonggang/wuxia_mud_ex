defmodule Kantele.NPC.BackGuides do
  @moduledoc """
  A-5-i 三名「带人返回」NPC 的 `ask_back()` 问询处理器。

  | NPC | 关键词 | LPC 源 | 门控 | 目标房间 |
  |---|---|---|---|---|
  | 唐楠 | 金轮九转 | `d/city/npc/tang.c::ask_back` | 大轮寺弟子 | `city:xsmidao` |
  | 胖头陀 | 神龙飞天 | `kungfu/class/shenlong/pang.c::ask_back` | 神龙教弟子 | `shenlong:kongdi` |
  | 瓦耳拉齐 | 回去 | `d/gaochang/npc/waer.c::ask_back` | `marks/back` 未置 | `gaochang:entrance` |

  LPC `message_sort` / `message_vision` → `Room.tell_room/2`；
  `tell_object` → 私发 `{:room_message, text}`；`me->move()` → 玩家进程
  `character/teleport` 事件。门控失败时 LPC 用 `message_vision` 广播（不私发）。
  """

  @behaviour Kantele.NPC.AskHandler

  alias Kalevala.Event
  alias Kantele.Character.Family
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.Room

  @cyn "\e[36m"
  @hic "\e[1;36m"
  @hiy "\e[1;33m"
  @nor "\e[0m"

  @impl true
  def ask_specs do
    %{
      {"唐楠", "金轮九转"} => :tang,
      {"胖头陀", "神龙飞天"} => :pang,
      {"瓦耳拉齐", "回去"} => :waer
    }
  end

  @impl true
  def check(_asker, _npc, _keyword), do: :ok

  @impl true
  def execute(asker, npc, keyword) do
    case Map.get(ask_specs(), {npc.name, keyword}) do
      nil -> {:error, "#{npc.name}闭目不语。"}
      kind -> run(asker, npc, kind)
    end
  end

  @impl true
  def effects(_asker, _npc, _keyword), do: []

  # ---- 唐楠 / 金轮九转 ----

  defp run(asker, npc, :tang) do
    if family_name(asker) != "大轮寺" do
      tell_room(npc, @cyn <> "唐楠一脸茫然道：啥？刚才你说啥？\n" <> @nor)
      {:ok, :silent, asker}
    else
      tell_room(
        npc,
        @hiy <>
          "\n唐楠看了看" <>
          asker.name <>
          "，阴笑两声，随即在" <>
          asker.name <>
          "耳边低声说道：“小的早就为您老人家准备好了，就在柜台后面，您快跟我来吧。”说罢唐楠便领着" <>
          asker.name <>
          "快步朝后厅走去。\n\n" <> @nor
      )

      teleport(asker, "city:xsmidao")
      tell_player(asker, @cyn <> "唐楠说道：就是这里，你一直走南就行了。\n" <> @hic <> "唐楠说完便急急忙忙赶了回去。\n" <> @nor)
      {:ok, :silent, asker}
    end
  end

  # ---- 胖头陀 / 神龙飞天 ----

  defp run(asker, npc, :pang) do
    if family_name(asker) != "神龙教" do
      tell_room(npc, "胖头陀冷冷的看了" <> asker.name <> "一眼，不知道在想些什么。\n")
      {:ok, :silent, asker}
    else
      tell_room(
        npc,
        @hiy <>
          "\n胖头陀看了看" <>
          asker.name <>
          "，然后说点：既然如此，我就送你回岛。\n\n" <> @nor
      )

      teleport(asker, "shenlong:kongdi")
      tell_player(asker, @cyn <> "胖头陀说道：就送你到这里，别乱转被毒死了。\n" <> @hic <> "胖头陀说完便急急忙忙离开了。\n" <> @nor)
      {:ok, :silent, asker}
    end
  end

  # ---- 瓦耳拉齐 / 回去 ----

  defp run(asker, npc, :waer) do
    if temp_truthy?(asker, "marks/back") do
      tell_room(npc, @cyn <> "瓦耳拉齐冷笑道：你是自作自受，在这陪我一辈子吧！\n" <> @nor)
      {:ok, :silent, asker}
    else
      tell_room(
        npc,
        @cyn <>
          "瓦耳拉齐冷笑道：好吧，这次我送你回去，下次再进来就别怪我不客气了。\n" <> @nor
      )

      tell_room(
        npc,
        @hiy <> "只见瓦耳拉齐拉着" <> asker.name <> "，在迷宫内兜了几个圈子，快步奔出。\n" <> @nor
      )

      teleport(asker, "gaochang:entrance")
      tell_player(asker, @hic <> "\n你跟随瓦耳拉齐来到了高昌迷宫外。\n" <> @nor)

      character = %{asker | meta: PlayerMeta.put_temp(asker.meta, "marks/back", 1)}
      {:ok, :silent, character}
    end
  end

  # ---- helpers ----

  defp family_name(character) do
    case character.meta.family do
      family when is_map(family) -> Family.name(family)
      _ -> nil
    end
  end

  defp temp_truthy?(character, key) do
    temp = character.meta.temp || %{}
    value = Map.get(temp, key) || Map.get(temp, String.to_atom(key))
    not is_nil(value) and value != 0 and value != false
  end

  defp tell_room(npc, text) do
    if room_id = Map.get(npc, :room_id) do
      Room.tell_room(%{id: room_id}, text)
    end

    :ok
  end

  defp tell_player(character, text) do
    if is_pid(character.pid), do: send(character.pid, {:room_message, text})
  end

  defp teleport(character, room_id) do
    if is_pid(character.pid) do
      send(
        character.pid,
        %Event{
          from_pid: self(),
          topic: "character/teleport",
          data: %{room_id: room_id}
        }
      )
    end
  end
end
