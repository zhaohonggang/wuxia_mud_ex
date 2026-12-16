defmodule Kantele.Character.FightCommand do
  @moduledoc """
  开战命令：`fight <目标>` / `kill <目标>` / `hit <目标>`

  目标解析走房间事件，由房间在本地角色中按名字精确匹配
  （Kalevala.Character.matches?/2），NPC 均为单词名可直接命中。

  携带 `type`（fight/kill/hit）供房间侧的守卫（Guarder.check_enemy）
  做敌对判定（同门拒切磋、异族反杀等）。
  """

  use Kalevala.Character.Command

  def run(conn, params) do
    type =
      case params["command"] do
        "kill" -> "kill"
        "hit" -> "hit"
        "杀掉" -> "kill"
        _ -> "fight"
      end

    conn
    |> event("combat/attack", %{name: params["name"], type: type})
    |> assign(:prompt, false)
  end
end

defmodule Kantele.Character.HaltCommand do
  @moduledoc """
  停手命令：`halt`（对应 LPC `cmds/std/halt.c`）

  优先级（EX 会话态等价于 LPC callback busy 的 `interrupt_me`）：
  1. 吐纳中（`RespirateEvent.active?/1`）→ `halt_respirate`：
     私发「你将真气分压回丹田，站了起来。」、jingli 钳回 2×max、
     清姿态/short_desc、房间广播（排除行动者）；
  2. 闭关中（`ClosedStepEvent.active?/1`）→ `halt_closing`：
     潜能回补 (learned-potential)/2、清 doing/short_desc/last_closing、
     私发「你中止了闭关。」、房间 HIY 大喝行、rumor 复出文案；
  3. 自杀倒计时（`SuicideStepEvent.active?/1`）→ `halt_suicide`：
     清状态并输出 LPC 文案「你打消了寻死的念头」。
  三者均不触碰战斗态；未命中才走原有停手逻辑（向敌人发 `combat/halt`
  并清空自身敌人列表）。三者理论互斥（吐纳/闭关需非 busy，自杀需
  busy 回调），先后仅为确定性约定。
  """

  use Kalevala.Character.Command

  alias Kalevala.Event
  alias Kantele.Character.ClosedStepEvent
  alias Kantele.Character.Combat
  alias Kantele.Character.CommandView
  alias Kantele.Character.RespirateEvent
  alias Kantele.Character.SuicideStepEvent

  def run(conn, _params) do
    cond do
      RespirateEvent.active?(conn) ->
        RespirateEvent.halt(conn)

      ClosedStepEvent.active?(conn) ->
        ClosedStepEvent.halt(conn)

      SuicideStepEvent.active?(conn) ->
        conn
        |> SuicideStepEvent.clear_state()
        |> render(CommandView, "text", %{text: SuicideStepEvent.halt_text()})
        |> prompt(CommandView, "prompt", %{})

      true ->
        combat_halt(conn)
    end
  end

  # 原战斗停手逻辑（吐纳/闭关/自杀会话态均未命中的常规路径）。
  defp combat_halt(conn) do
    character = conn.character
    combat = character.meta.combat

    Enum.each(combat.enemies, fn enemy ->
      send(enemy.pid, %Event{from_pid: self(), topic: "combat/halt", data: %{id: character.id}})
    end)

    conn
    |> put_character(%{character | meta: %{character.meta | combat: Combat.new()}})
    |> render(CommandView, "text", %{text: "你收住招式，退开几步。\n"})
    |> prompt(CommandView, "prompt", %{})
  end
end
