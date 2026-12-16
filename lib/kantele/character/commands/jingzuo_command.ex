defmodule Kantele.Character.JingzuoCommand do
  @moduledoc """
  静坐冥想：`jingzuo` / `静坐`

  对应 LPC `cmds/skill/jingzuo.c`：峨嵋派专属，需大乘般涅磐功
  （mahayana，raw 等级）≥40。静坐 1–45 秒后获得 combat_exp +
  potential（受上限），消耗 jing；冷却 120 秒。

  守卫顺序与文案照抄 LPC main/2：family → no_fight 房间（且非
  doing=scheme）→ eff_jing<50 → busy → fighting → jingzuo_time
  冷却 → mahayana<40。

  成功后（对应 LPC main/2 尾段）：temp 置 `block_msg/all=1`（毁坏/
  昏迷同款总开关，Carry.living? 据此判定不可移动）、`no_get` /
  `no_get_from`（dbase 层置 1，EX 落 `meta.env`，随 Records 整表
  落盘回读，见 JingzuoEvent 恢复）、姿态短描述「 <静坐中>」后缀
  （LPC `disable_player(" <静坐中>")` 的等价表达：short() 在名字后
  追加该后缀），房间广播 vision「$N一躬身，坐了下来，闭目端念，
  静心打坐。」；1–45 秒后经 `JingzuoEvent` 触发 wakeup 结算，
  权威开关镜像在 temp `"jingzuo"`（与 sleep 的 `"sleeped"` 同形），
  在线期 `carry?`/`get from 人` 等消费端可读。
  """

  use Kalevala.Character.Command

  import Kalevala.Character.Conn,
    only: [put_character: 2, render: 3, render: 4, prompt: 4, delay_event: 3, delay_event: 4]

  alias Kantele.Character.CommandView
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.RoomActions.Helpers

  @cooldown_seconds 120
  @min_eff_jing 50
  @min_mahayana 40

  def run(conn, _params) do
    character = conn.character

    case guard(character) do
      {:error, message} -> fail(conn, message)
      :ok -> start_jingzuo(conn, character)
    end
  end

  # LPC main/2 守卫链（顺序照原文，拆两段收敛圈复杂度）：
  # family → no_fight → eff_jing → busy → fighting → 冷却 → mahayana
  defp guard(character) do
    case guard_room(character) do
      {:error, _} = error -> error
      :ok -> guard_state(character)
    end
  end

  defp guard_room(character) do
    family = Map.get(character.meta, :family)

    cond do
      # LPC: query("family/family_name") != "峨嵋派"
      family == nil or Map.get(family, :name) != "峨嵋派" ->
        {:error, "只有峨嵋派弟子才会才能静坐！\n"}

      # LPC: where->query("no_fight") && me->query("doing") != "scheme"
      no_fight_room?(character.room_id) and doing_of(character) != "scheme" ->
        {:error, "这里太纷杂，你没法安心静坐。\n"}

      # LPC: query("eff_jing") < 50（EX 的 eff_jing 即 vitals.max_jing）
      eff_jing(character.meta.vitals) < @min_eff_jing ->
        {:error, "你受伤太重，无法定心静坐。\n"}

      true ->
        :ok
    end
  end

  defp guard_state(character) do
    cond do
      Combat.busy?(character.meta.combat) ->
        {:error, "你正忙着呢！\n"}

      Combat.fighting?(character.meta.combat) ->
        {:error, "战斗中想静坐？你不要命啦！\n"}

      # LPC: time() - me->query("jingzuo_time") < 120
      on_cooldown?(character) ->
        {:error, "你刚才静坐过，现在头脑一片空白。\n"}

      # LPC: query_skill("mahayana", 1) < 40（raw 等级，不含映射加成）
      Stats.skill(character.meta.stats, "mahayana") < @min_mahayana ->
        {:error, "你的大乘般涅磐功还太浅薄了，没法静心静坐。\n"}

      true ->
        :ok
    end
  end

  # LPC main/2 尾段顺序：write 两行 → set_temp block_msg/all →
  # message_vision → set no_get/no_get_from → disable_player 后缀 →
  # start_call_out(random(45)+1)。
  defp start_jingzuo(conn, character) do
    meta =
      character.meta
      |> PlayerMeta.put_temp("block_msg/all", 1)
      |> PlayerMeta.put_temp("jingzuo", true)
      |> put_env("no_get", 1)
      |> put_env("no_get_from", 1)
      |> Map.put(:short_desc, " <静坐中>")

    new_character = %{character | meta: meta}

    # LPC random(45)+1 秒 → 毫秒 1000..45000
    delay_ms = 1000 + :rand.uniform(45_000)

    conn
    |> put_character(new_character)
    |> render(CommandView, "text", %{
      text: "你往床上盘膝一坐，开始静坐。\n不一会儿，你神游天外，物我两忘。\n"
    })
    |> Helpers.broadcast_vision(
      character.room_id,
      "$N一躬身，坐了下来，闭目端念，静心打坐。\n"
    )
    |> prompt(CommandView, "prompt", %{})
    |> delay_event(delay_ms, "jingzuo/wakeup", %{character_id: character.id})
  end

  defp fail(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  # EX 的 eff_jing 即 max_jing（trap_event/hell_zhen 同口径映射）
  defp eff_jing(%{max_jing: max_jing}) when is_integer(max_jing), do: max_jing
  defp eff_jing(_vitals), do: 0

  # LPC query("doing")：EX scheme 运行态只在 conn.private[:scheme]
  # （scheme_step_event 文档有此模型说明），dbase 无 doing 键；
  # temp 是唯一与之同层（会话态）的读取通道。
  defp doing_of(character) do
    PlayerMeta.get_temp(character.meta, "doing")
  end

  defp put_env(meta, key, value) do
    env = Map.put(meta.env || %{}, key, value)
    %{meta | env: env}
  end

  defp on_cooldown?(character) do
    case Map.get(character.meta.env || %{}, "jingzuo_time") do
      last when is_integer(last) -> System.system_time(:second) - last < @cooldown_seconds
      _ -> false
    end
  end

  defp no_fight_room?(room_id) do
    "no_fight" in Kantele.World.room_flags(room_id)
  end
end
