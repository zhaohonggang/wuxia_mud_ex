defmodule Kantele.Item.Effect.WuduPoison do
  @moduledoc """
  #65 五毒教 `only_do_effect` 物品效果（LPC `d/wudu/obj/*.c::do_effect`）。

  两类：

  - **剧毒自尽**（`meta.effect.kind == "wudu_lethal"`）：
    `chuanxin.c`（穿心莲）、`duanchang.c`（断肠草）、`fugu.c`（腐骨草）、
    `jinsheduye.c`（金蛇毒液）、`wuxing.c`（无形之毒）。共同形状是
    `message_vision(...) -> me->set_temp("die_reason", ...) -> me->die() -> destruct()`。
    文案与死因均从 UCL `meta.effect` 读取，逐项忠实保留。

  - **凝冰丹**（`meta.effect.kind == "wudu_antidote"`，`d/wudu/obj/jiedudan.c`）：
    吞下后房间广播，若带 `tianchan_zhang` 或 `sha_poison` 条件则清空、
    `start_busy(2)` 并提示「你感到内息一畅，体内的毒素开始慢慢消退。」；
    无论有无中毒都销毁物品。
  """

  import Kalevala.Character.Conn, only: [put_character: 2, render: 4, prompt: 4]

  alias Kantele.Character.{CommandView, Combat, ConditionEvent, Conditions, PlayerMeta, Records}
  alias Kantele.Feature.Damage
  alias Kantele.World.RoomActions.Helpers, as: RoomHelpers

  def lethal?(meta) do
    case effect(meta) do
      %{"kind" => "wudu_lethal"} -> true
      %{kind: "wudu_lethal"} -> true
      _ -> false
    end
  end

  def antidote?(meta) do
    case effect(meta) do
      %{"kind" => "wudu_antidote"} -> true
      %{kind: "wudu_antidote"} -> true
      _ -> false
    end
  end

  def eat(conn, character, instance, item, meta) do
    cfg = effect(meta)

    if lethal?(meta) do
      eat_lethal(conn, character, instance, item, cfg)
    else
      eat_antidote(conn, character, instance, item, cfg)
    end
  end

  defp effect(meta), do: Map.get(meta, :effect) || Map.get(meta, "effect") || %{}

  defp eat_lethal(conn, character, instance, item, cfg) do
    vision = Map.get(cfg, :vision) || Map.get(cfg, "vision") || "{npc}一仰脖，将{name}塞入了嘴中。\n"
    die_reason = Map.get(cfg, :die_reason) || Map.get(cfg, "die_reason") || "中毒身亡"

    conn =
      conn
      |> RoomHelpers.broadcast_vision(
        character.room_id,
        String.replace(vision, "{name}", item.name)
      )
      |> put_character(prepare_death(character, instance, die_reason))
      |> render(CommandView, "text", %{text: "你死了。\n"})
      |> prompt(CommandView, "prompt", %{})
      |> save()

    conn
  end

  defp prepare_death(character, instance, die_reason) do
    meta = character.meta || %PlayerMeta{}

    meta = %{
      meta
      | combat: Map.get(meta, :combat) || %Combat{},
        damage: Map.get(meta, :damage) || %{}
    }

    character = %{character | meta: meta}

    character =
      case Damage.receive_damage(character, :qi, 1) do
        {:ok, updated} -> updated
        _ -> character
      end

    character =
      case Damage.die(character) do
        {:ok, updated} -> updated
        _ -> character
      end

    # LPC 里 set_temp("die_reason") 在 die() 之前写入、由鬼魂复活时读取；
    # EX 的 Damage.die/1 会清一遍 die_reason，故在死亡管线之后再写回，
    # 保证「死因」在死亡/复活链路里可见。
    character = %{
      character
      | meta: PlayerMeta.put_temp(character.meta || %PlayerMeta{}, "die_reason", die_reason)
    }

    # LPC `destruct(this_object())`：即使死亡管线把背包移进尸体容器，也确保
    # 这枚毒物不会随尸体回流（测试无房间进程时尤其需要）。
    %{character | inventory: Enum.reject(character.inventory || [], &(&1.id == instance.id))}
  end

  defp eat_antidote(conn, character, instance, item, cfg) do
    vision = Map.get(cfg, :vision) || Map.get(cfg, "vision") || "{npc}仰脖吞下一粒{name}。\n"

    conn =
      RoomHelpers.broadcast_vision(
        conn,
        character.room_id,
        String.replace(vision, "{name}", item.name)
      )

    conds = get_conds(conn)
    has_tianchan = conds != nil and Conditions.query_condition(conds, "tianchan_zhang") != nil
    has_sha = conds != nil and Conditions.query_condition(conds, "sha_poison") != nil

    conn =
      if has_tianchan or has_sha do
        conn
        |> then(fn c ->
          c = if has_tianchan, do: ConditionEvent.clear_named(c, "tianchan_zhang"), else: c
          if has_sha, do: ConditionEvent.clear_named(c, "sha_poison"), else: c
        end)
        |> put_character(start_busy(character))
        |> render(CommandView, "text", %{
          text: "你感到内息一畅，体内的毒素开始慢慢消退。\n"
        })
      else
        conn
      end

    character = conn.character

    conn
    |> put_character(%{
      character
      | inventory: Enum.reject(character.inventory || [], &(&1.id == instance.id))
    })
    |> prompt(CommandView, "prompt", %{})
    |> save()
  end

  defp start_busy(character) do
    meta = character.meta || %{}
    combat = Map.get(meta, :combat) || %Combat{}
    %{character | meta: %{meta | combat: Combat.start_busy(combat, 2)}}
  end

  defp get_conds(conn) do
    case Map.get(conn, :session) do
      %{"conditions" => conds} -> %{conditions: conds}
      %{conditions: conds} -> %{conditions: conds}
      _ -> nil
    end
  end

  defp save(conn) do
    Records.save(conn.private.update_character || conn.character)
    conn
  end
end
