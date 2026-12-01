defmodule Kantele.World.Story.PlayerEffect do
  @moduledoc """
  剧情守护进程向在线玩家投递副作用（对应 LPC `adm/daemons/story/*.c` 的 `give_gift` /
  `random_gift` 中对 `ob` 的 `set()`/`add()`/`set_skill()`/`unconcious()`/`tell_object()`）。

  **为什么需要本模块**：剧情驱动器（`Kantele.World.Story`）是独立 GenServer，玩家角色在各自
  进程里；`meta` 只能由所属进程安全修改并落盘。所以这里只做「找在线玩家 + 投递事件」，
  真正的写入由玩家进程的 `Kantele.Character.EffectEvent`（委托 `TrapEvent`）执行。

  与 `Kantele.Character.SpouseSadness`（#1005a）同一模式，区别是：
  SpouseSadness 用专用 topic `engage/spouse-death`，本模块复用通用副作用 topic
  `character/effects`（已存在、已支持 set_temp/set_skill/improve_skill/add/faint/text 等）。

  效果形态见 `Kantele.Character.TrapEvent` 的 moduledoc；剧情常用：

    * `{:set_mark, "story/sanfenjian", 1}` —— LPC `set("story/sanfenjian", 1)`
    * `{:set_skill, "sanfen-jianshu", 50}` —— LPC `set_skill(..., 50)`
    * `{:add, :dex, 1}` —— LPC `add("dex", 1)`
    * `{:set_vitals, %{qi: 10, max_qi: 10, jing: 1, max_jing: 1}}` —— LPC 写 qi/eff_qi/jing/eff_jing
    * `{:faint}` —— LPC `unconcious()`
    * `{:text, "...\\n"}` —— LPC `tell_object(ob, ...)`

  **离线语义**：LPC `if (!ob) return 1;`（找不到在线玩家就直接返回，不排队、不补发），
  故这里返回 `:offline` 且不投递。剧情若需要「离线也生效」必须另有设计，不在此静默扩展。
  """

  require Logger

  alias Kalevala.Event
  alias Kantele.Character.Presence

  @doc """
  向 `player_id` 投递 `effects`；返回 `:sent` / `:offline`。

  `find_player/1` 可注入以便定向测试（默认走 `Presence.characters()`，等价 LPC
  `find_player(id)`，只认在线玩家）。
  """
  def dispatch(player_id, effects, find_player \\ &default_find_player/1)
      when is_binary(player_id) and is_list(effects) do
    case find_player.(player_id) do
      %{pid: pid} when is_pid(pid) and effects != [] ->
        send(pid, %Event{
          from_pid: self(),
          topic: "character/effects",
          data: %{effects: effects}
        })

        :sent

      _ ->
        :offline
    end
  end

  def dispatch(_player_id, _effects, _find_player), do: :offline

  @doc "LPC `find_player(id)` 的 Ex 等价：在在线角色里按 id 精确查找"
  def find_player(player_id) when is_binary(player_id), do: default_find_player(player_id)
  def find_player(_), do: nil

  defp default_find_player(player_id) do
    Enum.find(safe_online_characters(), fn character -> character.id == player_id end)
  end

  # Presence ETS 未启动的纯测试进程里不要让剧情调度因附加逻辑崩溃。
  defp safe_online_characters do
    Presence.characters()
  rescue
    ArgumentError -> []
  end
end
