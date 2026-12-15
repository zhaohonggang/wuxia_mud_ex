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

  优先级照抄 LPC：`doing == "scheme"` 先取消调度；callback busy
  （`is_busy && !intp(query_busy)`）调 `interrupt_me` —— 自杀倒计时即属此类，
  走 `halt_suicide` 的「打消了寻死的念头」。EX 无 callback busy 引擎，
  故先查 suicide 会话态（`SuicideStepEvent.active?/1`），命中即清状态并输出
  LPC 文案返回，不触碰战斗态；未命中才走原有停手逻辑（向敌人发 `combat/halt`
  并清空自身敌人列表）。
  """

  use Kalevala.Character.Command

  alias Kalevala.Event
  alias Kantele.Character.Combat
  alias Kantele.Character.CommandView
  alias Kantele.Character.SuicideStepEvent

  def run(conn, _params) do
    if SuicideStepEvent.active?(conn) do
      conn
      |> SuicideStepEvent.clear_state()
      |> render(CommandView, "text", %{text: SuicideStepEvent.halt_text()})
      |> prompt(CommandView, "prompt", %{})
    else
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
end
