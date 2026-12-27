defmodule Kantele.Character.CombatChat do
  @moduledoc """
  战斗闲聊命令分发（GAP #954 / LPC `inherit/char/npc.c#chat`）

  LPC 的 `chat_msg_combat` 允许两种元素：

  - `string`：直接 `say()` 到房间；
  - `function`：`evaluate()`，常见闭包是 `(: command("perform ...") :)`、
    `(: perform_action, "sword.hua" :)`、`(: exert_function, "recover" :)`。

  转换器把闭包降级成了字符串载荷。本模块按载荷形态还原命令语义，避免
  NPC 把“施展绝招/运功”当成台词广播出去：

  - `perform <action>` / `<usage>.<move>`（含 `and` / `twice`）→ `PerformCommand`
  - `exert <function>` / `yun <function>` / 裸 `<function>` → `ExertCommand`
  - `wield <item>` / `unwield <item>` → `WieldCommand`
  - `prepare <action>` → `PrepareCommand`
  - 已注册表情名（如 `haha`）→ `EmoteCommand`
  - 其余字符串仍按 LPC `say()` 广播到房间

  命令由 NPC 自己的 `conn` 执行；`put_character/2` 的结果留在
  `private.update_character`，由 `CombatEvent.tick/2` 在继续战斗流程前刷新。
  """

  alias Kantele.Character.EmoteCommand
  alias Kantele.Character.Emotes
  alias Kantele.Character.ExertCommand
  alias Kantele.Character.PerformCommand
  alias Kantele.Character.PrepareCommand
  alias Kantele.Character.WieldCommand
  alias Kantele.World.Room

  # LPC `exert_function` 的裸函数名载荷（转换器丢掉 `exert/yun` 前缀后的形态）。
  # `surrender` 在 LPC 源里是注释掉的 `command`，不按运功处理。
  @exert_functions ~w(dispel freeze freezing heal hup powerup recover regenerate shengang shield)

  @bare_perform ~r/^[a-zA-Z0-9_-]+\.[a-zA-Z0-9_-]+(?:\s+(?:and\s+[a-zA-Z0-9_-]+\.[a-zA-Z0-9_-]+|twice))?$/

  @doc """
  把一条 `chat_msg_combat` 载荷分类为命令或普通台词。

  公开用于定向测试；运行时由 `run/3` 调用。
  """
  def classify(payload) when is_binary(payload) do
    payload = String.trim(payload)

    cond do
      payload == "" ->
        :say

      payload == "check_body" ->
        :check_body

      action = prefixed(payload, "perform") ->
        {:perform, action}

      function = prefixed(payload, "exert") ->
        {:exert, function}

      function = prefixed(payload, "yun") ->
        {:exert, function}

      item = prefixed(payload, "wield") ->
        {:wield, item}

      item = prefixed(payload, "unwield") ->
        {:unwield, item}

      action = prefixed(payload, "prepare") ->
        {:prepare, action}

      emote?(payload) ->
        {:emote, payload}

      Regex.match?(@bare_perform, payload) ->
        {:perform, payload}

      payload in @exert_functions ->
        {:exert, payload}

      true ->
        :say
    end
  end

  def classify(_payload), do: :say

  @doc """
  执行一条战斗闲聊载荷并返回更新后的 conn。

  普通台词仍走原 `Room.tell_room/2` 广播；命令则交给对应命令模块执行。
  """
  def run(conn, character, payload) do
    case classify(payload) do
      :say ->
        say(conn, character, payload)

      :check_body ->
        if character.name == "大悲老人" do
          Kantele.NPC.Dabei.check_body(conn, character)
        else
          Kantele.NPC.QiuChuji.check_body(conn, character)
        end

      {:perform, action} ->
        run_command(conn, character, &PerformCommand.run(&1, %{"action" => action}))

      {:exert, function} ->
        run_command(conn, character, &ExertCommand.run(&1, %{"function" => function}))

      {:wield, item} ->
        run_command(conn, character, &WieldCommand.wield(&1, %{"item_name" => item}))

      {:unwield, item} ->
        run_command(conn, character, &WieldCommand.unwield(&1, %{"item_name" => item}))

      {:prepare, action} ->
        run_command(conn, character, &PrepareCommand.run(&1, %{"action" => action}))

      {:emote, name} ->
        run_emote(conn, character, name)
    end
  end

  defp run_emote(conn, character, name) do
    case Emotes.get(name) do
      {:ok, emote} ->
        run_command(conn, character, &EmoteCommand.broadcast(&1, %{"text" => emote.text}))

      _ ->
        conn
    end
  end

  defp run_command(conn, character, fun) do
    # 命令模块读 `conn.character`，而 put_character/2 只写
    # `private.update_character`；连续命令必须先把最新角色放回 conn.character。
    conn = %{conn | character: character}
    fun.(conn)
  end

  defp say(conn, character, payload) do
    room = %Room{id: character.room_id}
    Room.tell_room(room, payload)
    conn
  end

  defp prefixed(payload, verb) do
    case Regex.run(~r/^#{verb}\s+(.+)$/i, payload) do
      [_, arg] -> String.trim(arg)
      _ -> nil
    end
  end

  defp emote?(payload) do
    case Emotes.get(payload) do
      {:ok, _emote} -> true
      _ -> false
    end
  rescue
    # 测试或极早期启动时缓存进程可能尚未就绪：按普通台词处理，不阻塞心跳。
    _ -> false
  end
end
