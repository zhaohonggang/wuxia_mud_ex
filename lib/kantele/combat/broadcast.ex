defmodule Kantele.Combat.Broadcast do
  @moduledoc """
  战斗文案广播

  走房间频道 `rooms:<id>`，消息 `type: "combat"`；所有订阅者（含发起者）
  通过 `Kantele.Character.CombatEvent` 的 echo 渲染。

  引擎增强：LPC `message_combatd` 语义，`publish/3` 在插值后自动拼接
  `Kantele.Character.Combat.ahinfo` 缓冲区（武器 hit_ob 回调写入的额外文案），
  并清空缓冲区，避免文案重复累积。
  """

  import Kalevala.Character.Conn

  alias Kantele.Character.Combat

  @doc "替换占位符后向房间广播战斗文案"
  def publish(conn, text, bindings \\ %{}) do
    bindings = Enum.into(bindings, %{})

    interpolated = Kantele.Combat.Messages.interpolate(text, bindings)

    # 引擎增强：自动拼接 ahinfo 缓冲区（LPC message_combatd 后清空缓冲区）
    # 使用 Kalevala.Character.Conn.character/1 读取，以拿到 put_character 已更新的角色
    # 仅当 ahinfo 非空时才清空并 put_character；否则 publish 只是广播文案，
    # 不应凭空产生 update_character（失手/忽略分支要求目标角色不动）。
    character = character(conn)
    combat = character.meta.combat
    ahinfo = (combat && combat.ahinfo) || ""
    final_text = if ahinfo != "", do: interpolated <> ahinfo, else: interpolated

    conn =
      if ahinfo != "" do
        combat = Combat.clear_ahinfo(character.meta.combat)
        character = %{character | meta: %{character.meta | combat: combat}}
        put_character(conn, character)
      else
        conn
      end

    publish_message(
      conn,
      "rooms:#{conn.character.room_id}",
      final_text,
      [type: "combat"],
      &publish_error/2
    )
  end

  def publish_error(conn, _error), do: conn
end
