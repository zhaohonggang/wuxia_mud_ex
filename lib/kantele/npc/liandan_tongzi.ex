defmodule Kantele.NPC.LiandanTongzi do
  @moduledoc """
  炼丹房小童问询处理器（对应 LPC `d/beijing/npc/liandan_tongzi.c` `ask_caiyao()`）。

  五个别名（`yaocai`/`草药`/`药`/`药材`/`采药`）都走同一条 LPC 门序：

  1. `temp[:caiyao]` 为 1 → 「叫你去采药，还呆在这干嘛！」
  2. `temp[:caiyao]` 为 2 → 「药采来了？还不快给我！」
  3. `temp[:liandan]` 为 2/3/4 → 分别拒绝（药材已备 / 正在炼药 / 先去复命）
  4. `temp[:liandan]` 非 1 → 「你又不炼药，要药材干什么？」
  5. 放行 → 小童广播派活文案 + `set_temp("caiyao", 1)` + NPC `caiyao` 计数 -1

  交药（`accept_object()`）由 `Kantele.World.LiandanCaiyaoAccept` + 玩家侧
  `liandan/caiyao` 事件完成。
  """

  @behaviour Kantele.NPC.AskHandler

  alias Kantele.Character.PlayerMeta
  alias Kantele.World.Room

  @keywords ~w(yaocai 草药 药 药材 采药)
  @room "beijing:liandan_neiting"

  @impl true
  def ask_specs do
    Map.new(@keywords, fn keyword ->
      {keyword,
       %{
         check: fn _asker, _npc -> :ok end,
         execute: fn asker, npc -> execute(asker, npc) end,
         effects: []
       }}
    end)
  end

  @impl true
  def check(_asker, _npc, _keyword), do: :ok

  @impl true
  def execute(asker, npc, _keyword), do: execute(asker, npc)

  @impl true
  def effects(_asker, _npc, _keyword), do: []

  defp execute(asker, npc) do
    temp = asker.meta.temp || %{}
    caiyao = temp_value(temp, :caiyao)
    liandan = temp_value(temp, :liandan)
    room_id = Map.get(npc, :room_id) || @room

    cond do
      caiyao == 1 ->
        {:error, "叫你去采药，还呆在这干嘛！"}

      caiyao == 2 ->
        {:error, "药采来了？还不快给我！"}

      liandan == 2 ->
        {:error, "药材已经准备好，可以去了。"}

      liandan == 3 ->
        {:error, "你不是在里面炼药吗？怎么出来了。"}

      liandan == 4 ->
        {:error, "还是先去复命吧。"}

      liandan != 1 ->
        {:error, "你又不炼药，要药材干什么？"}

      true ->
        Room.tell_room(%{id: room_id}, "小童对你说道：好吧，那你去城西的林子里挖几样新鲜的草药来。\n")

        meta = PlayerMeta.put_temp(asker.meta, :caiyao, 1)
        Room.put_state_by_id(@room, "caiyao", max(0, npc_caiyao() - 1))

        {:ok, :silent, %{asker | meta: meta}}
    end
  end

  defp npc_caiyao do
    case Room.get_state_by_id(@room, "caiyao") do
      nil ->
        12

      value when is_integer(value) ->
        value

      value when is_binary(value) ->
        case Integer.parse(value) do
          {n, ""} -> n
          _ -> 12
        end

      _ ->
        12
    end
  end

  defp temp_value(temp, key) do
    case Map.get(temp, key) || Map.get(temp, to_string(key)) do
      nil ->
        nil

      value when is_binary(value) ->
        case Integer.parse(value) do
          {n, ""} -> n
          _ -> nil
        end

      value ->
        value
    end
  end
end
