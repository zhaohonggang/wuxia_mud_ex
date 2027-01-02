defmodule Kantele.World.InquiryHandlers.DongfangKuihua do
  @moduledoc """
  东方不败「葵花魔功」问询（`kind = "dongfang_kuihua"`）。

  对应 LPC `kungfu/class/riyue/dongfang/dongfang.c:120-245` 的
  `ask_kuihua()` + `call_out("teach_kuihua", ...)` 两段链：

  1. `query_temp("teach_kh")` → `shake`，不回文本；
  2. 无 `special_skill/guimai` 且性别非「无性」→ `heng` + `kill_ob`；
  3. `pixie-jian < 300` → 按是否已学 `kuihua-mogong` 给两句不同拒绝；
  4. 达标 → `nod`/`heihei` + 台词 + 私发两段文案，置 `teach_kh`，
     扣 qi/neili 并 `start_busy(2 + random(2))`，2 拍后进入演示链；
  5. 每拍私发一段演示文案，扣 qi/neili；累计 `6 + random(2)` 拍后
     `random(10) > 7` 失败（不授予，temp 保留），否则提升
     force/dodge/parry/martial-cognize，删除 `pixie-jian`，
     `set_skill("kuihua-mogong", 250 + (lv - 300) / 2)` 并清 temp。

  引擎落点：

  - 计时用 `Process.send_after` 投回**玩家进程**的
    `character/dongfang_kuihua_step` 事件；只有玩家进程能安全改
    `meta.vitals` / `meta.stats` / `meta.temp`（与 `HellZhenEvent` 同构）。
  - 「离开师父房间」判定用玩家快照 `room_id` 与事件携带的 `npc_room_id`
    比较，对应 LPC `environment(me) != environment(this_object()) return`。
  - LPC `improve_skill(..., 1500000)` 沿用项目统一折算：本引擎 +1 级并扣
    潜能（与 `SectMasterGrant.improve_all/2` 同语义），不直接写 1_500_000。
  """

  import Kalevala.Character.Conn, only: [render: 4, prompt: 4, put_character: 2]

  alias Kalevala.Event
  alias Kantele.Character.{Combat, LearnGate, Records, SpecialSkills, Stats, Vitals}
  alias Kantele.Character.CommandView
  alias Kantele.Combat.Messages
  alias Kantele.Feature.Damage
  alias Kantele.World.InquiryHandlers.SectMasterGrant
  alias Kantele.World.NpcActions.{Helpers, NpcAttack}

  @step_topic "character/dongfang_kuihua_step"
  @teach_token "dongfang/teach_kh"
  @lpc_teach_temp "teach_kh"
  @pixie_min 300

  @demo_texts [
    "{HIG}忽然间东方不败身法陡然加快，呼啸着在你周围旋转，你感觉胸闷气短。{NOR}{nl}",
    "{HIG}霎那间一道银光闪过，东方不败手中银针顿时化分为万千幻影，缠绕在你周围，你渐渐觉得头晕目眩。{NOR}{nl}",
    "{HIG}渐渐地，东方不败身法越来越快，已化身为无数她的身影，东方不败尖啸一声，从不同的角度向你袭来。{NOR}{nl}",
    "{HIG}东方不败长袖一拂，一道银光划过，猛然间在你眼前一亮，你顿觉得胸口刺痛无比。{NOR}{nl}"
  ]
  @demo_tail "{HIC}然而你却无法捕捉到东方不败的动向！{NOR}{nl}"
  @final_a "{HIW}东方不败尖啸一声，又回到了原地，似乎从未离开过。{NOR}{nl}"
  @final_b "{HIW}东方不败再未有任何言语，只是玩弄着自己的指甲 ……{NOR}{nl}"
  @success_text "{HIG}你仔细回味刚才那惊心动魄的一幕，回想东方不败施展的各种招式，猛然间你一声长叹，心中疑虑顿然消除 ……{NOR}{nl}"
  @learned_text "{HIG}你学会了「葵花魔功」！{NOR}{nl}"

  @doc "topic: character/dongfang_kuihua_step -> DongfangKuihuaEvent.step/2"
  def step_topic, do: @step_topic

  @doc "LPC query_temp(\"teach_kh\") / generation token 的 temp 键"
  def teach_token_key, do: @teach_token

  @doc "公开供定向测试：LPC ask_kuihua 的门槛，返回 {:ok, lv} | {:shake} | {:hostile} | {:deny, text}"
  def gate_error(character, config) do
    cond do
      teaching?(character) ->
        {:shake}

      hostile?(character, config) ->
        {:hostile}

      Stats.skill(stats_of(character), "pixie-jian") < @pixie_min ->
        text =
          if Stats.skill(stats_of(character), "kuihua-mogong") > 0,
            do: Map.get(config, "deny_practice") || "下去好好练习，别来烦我！",
            else: Map.get(config, "deny_low_skill") || "滚开！就凭你也配问这个？！"

        {:deny, text}

      true ->
        {:ok, Stats.skill(stats_of(character), "pixie-jian")}
    end
  end

  @doc "对应 LPC `tell_object` 的 ANSI/{nl} 渲染，公开供事件与测试共用"
  def render_private(text, data \\ %{}) do
    SectMasterGrant.render_msg1(to_string(text || ""), data)
  end

  def run(conn, config, data) when is_map(config) and is_map(data) do
    character = current(conn)

    if Map.get(data, :asker_id) != character.id do
      conn
    else
      case gate_error(character, config) do
        {:shake} ->
          npc_emote(conn, Map.get(config, "already_emote") || "摇了摇头", data)

        {:hostile} ->
          conn = npc_emote(conn, Map.get(config, "hostile_emote") || "哼了一声", data)
          attack(conn, character, data)

        {:deny, text} ->
          reply(conn, to_string(text))

        {:ok, lv} ->
          start_chain(conn, character, config, data, lv)
      end
    end
  end

  def run(conn, _config, _data), do: conn

  @doc "起链：置 teach_kh、扣首轮 qi/neili、排 2 拍后的演示回调。"
  def start_chain(conn, character, config, data, lv, opts \\ []) do
    token = :erlang.unique_integer([:positive])
    character = put_teach_temp(character, token)
    conn = put_character(conn, character)

    conn =
      Enum.reduce(
        Map.get(config, "start_emotes") || ["nod", "heihei"],
        conn,
        fn emote, acc -> npc_emote(acc, emote, data) end
      )

    conn =
      case Map.get(config, "npc_say") do
        say when is_binary(say) and byte_size(say) > 0 ->
          Helpers.say(
            conn,
            Map.get(data, :npc_room_id),
            Map.get(data, :npc_name),
            render_private(say, data)
          )

        _ ->
          conn
      end

    conn =
      case Map.get(config, "private_msg_intro") do
        text when is_binary(text) and byte_size(text) > 0 ->
          reply(conn, render_private(text, data))

        _ ->
          conn
      end

    vitals = Map.get(character.meta, :vitals) || Vitals.new()
    qi = Map.get(vitals, :qi, 0) || 0

    if qi < 2000 do
      knock_out(conn, character)
    else
      vitals =
        vitals
        |> Vitals.wound(:qi, div(qi, 4))
        |> Map.put(:neili, max(0, (Map.get(vitals, :neili, 0) || 0) - (2000 - lv)))

      combat =
        Combat.start_busy(
          Map.get(character.meta, :combat) || Combat.new(),
          2 + :rand.uniform(2) - 1
        )

      character = %{character | meta: %{character.meta | vitals: vitals, combat: combat}}
      conn = put_character(conn, character)
      Records.save(character)

      conn = reply(conn, status_text(qi_ratio(vitals), false))

      step_data = %{
        token: token,
        lv: lv,
        j: 0,
        target: 6 + :rand.uniform(2) - 1,
        npc_room_id: Map.get(data, :npc_room_id),
        npc_name: Map.get(data, :npc_name),
        scale: Keyword.get(opts, :scale, 1)
      }

      schedule_step(character, step_data, 2, step_data.scale)
      conn
    end
  end

  @doc "把下一拍事件投给玩家进程；scale 仅供定向测试压缩延时。"
  def schedule_step(character, data, seconds, scale \\ 1) do
    case Map.get(character, :pid) do
      pid when is_pid(pid) ->
        event = %Event{
          from_pid: self(),
          topic: @step_topic,
          data: Map.put(data, :scale, scale)
        }

        Process.send_after(pid, event, delay_ms(seconds, scale))

      _ ->
        :noop
    end
  end

  @doc "玩家侧 call_out 回调（由 Character.Events 路由）。"
  def step(conn, %{data: data}) when is_map(data) do
    character = current(conn)

    if valid_step?(character, data) do
      advance(conn, character, data)
    else
      conn
    end
  end

  def step(conn, _event), do: conn

  # ---------- 演示链 ----------

  defp advance(conn, character, data) do
    lv = Map.get(data, :lv, 300)
    demo_index = Map.get(data, :demo_index) || :rand.uniform(length(@demo_texts))
    demo = Enum.at(@demo_texts, rem(demo_index - 1, length(@demo_texts)))

    conn =
      conn
      |> reply(render_private(demo <> @demo_tail, data))

    vitals = Map.get(character.meta, :vitals) || Vitals.new()
    qi = Map.get(vitals, :qi, 0) || 0
    threshold = max(1400 - lv, 0)

    if qi <= threshold do
      knock_out(conn, character)
    else
      vitals =
        vitals
        |> Vitals.wound(:qi, threshold)
        |> Map.put(:neili, max(0, (Map.get(vitals, :neili, 0) || 0) - max(1600 - lv, 0)))

      character = %{character | meta: %{character.meta | vitals: vitals}}
      conn = put_character(conn, character)
      Records.save(character)
      conn = reply(conn, status_text(qi_ratio(vitals), true))

      j = Map.get(data, :j, 0) + 1
      target = Map.get(data, :target) || 6 + :rand.uniform(2) - 1

      if j >= target do
        finish(conn, character, data, j, lv)
      else
        schedule_step(character, Map.put(data, :j, j), 3, Map.get(data, :scale, 1))
        conn
      end
    end
  end

  defp finish(conn, character, data, j, lv) do
    _ = j

    conn =
      conn
      |> reply(render_private(@final_a, data))
      |> reply(render_private(@final_b, data))

    # LPC `random(10) > 7`：0..9 中只有 8/9 失败，折算为 uniform(10)-1 > 7。
    success? =
      case Map.get(data, :final_success) do
        flag when is_boolean(flag) -> flag
        _ -> :rand.uniform(10) - 1 <= 7
      end

    if not success? do
      conn
    else
      stats = character.meta.stats

      stats =
        Enum.reduce(["force", "dodge", "parry", "martial-cognize"], stats, fn skill, acc ->
          if Stats.available_potential(acc) >= LearnGate.learn_cost() do
            case LearnGate.improve_skill(acc, skill) do
              {new_stats, true} -> Stats.spend_potential(new_stats, LearnGate.learn_cost())
              {_stats, false} -> acc
            end
          else
            acc
          end
        end)

      stats =
        stats
        |> Map.update!(:skills, &Map.delete(&1, "pixie-jian"))
        |> Stats.set_skill("kuihua-mogong", 250 + div(lv - @pixie_min, 2))

      character =
        character
        |> Map.put(:meta, %{character.meta | stats: stats, temp: clear_teach_temp(character)})

      Records.save(character)

      conn
      |> put_character(character)
      |> reply(render_private(@success_text, data))
      |> reply(render_private(@learned_text, data))
    end
  end

  # ---------- 通用 helper ----------

  defp valid_step?(character, data) do
    Map.get(data, :token) != nil and
      Map.get(data, :token) == teach_token(character) and
      Map.get(data, :npc_room_id) == Map.get(character, :room_id)
  end

  defp stats_of(%{meta: %{stats: stats}}) when not is_nil(stats), do: stats
  defp stats_of(_character), do: %{}

  defp teaching?(character) do
    Map.get(temp_of(character), @lpc_teach_temp) in [true, 1, "1"] or
      not is_nil(teach_token(character))
  end

  defp teach_token(character) do
    Map.get(temp_of(character), @teach_token) || Map.get(temp_of(character), :"dongfang/teach_kh")
  end

  defp put_teach_temp(character, token) do
    temp =
      temp_of(character)
      |> Map.put(@lpc_teach_temp, true)
      |> Map.put(@teach_token, token)

    %{character | meta: %{character.meta | temp: temp}}
  end

  defp clear_teach_temp(character) do
    temp_of(character)
    |> Map.delete(@lpc_teach_temp)
    |> Map.delete(:teach_kh)
    |> Map.delete(@teach_token)
    |> Map.delete(:"dongfang/teach_kh")
  end

  defp temp_of(%{meta: meta}) when is_map(meta) do
    case Map.get(meta, :temp) || Map.get(meta, "temp") do
      temp when is_map(temp) -> temp
      _ -> %{}
    end
  end

  defp temp_of(_character), do: %{}

  defp hostile?(character, config) do
    case Map.get(config, "hostile_gender") do
      gender when is_binary(gender) and byte_size(gender) > 0 ->
        not bypassed?(character, Map.get(config, "gender_bypass_skill")) and
          gender_of(character) != gender

      _ ->
        false
    end
  end

  defp bypassed?(_character, nil), do: false

  defp bypassed?(character, skill) when is_binary(skill) do
    SpecialSkills.owned?(Map.get(character, :attributes) || %{}, skill) or
      SpecialSkills.owned?(temp_of(character), skill)
  end

  defp gender_of(character) do
    env = Map.get(character.meta || %{}, :env) || %{}

    Map.get(env, :gender) || Map.get(env, "gender") ||
      Map.get(character.meta || %{}, :gender) || "男性"
  end

  defp npc_emote(conn, emote, data) when is_binary(emote) and byte_size(emote) > 0 do
    rendered = SectMasterGrant.render_emote(Map.get(data, :npc_name) || "东方不败", emote)

    case Map.get(data, :npc_room_id) do
      room_id when is_binary(room_id) -> Helpers.broadcast(conn, room_id, rendered)
      _ -> conn
    end
  end

  defp npc_emote(conn, _emote, _data), do: conn

  defp attack(conn, character, data) do
    npc = %{
      id: Map.get(data, :npc_id),
      pid: Map.get(data, :npc_pid),
      name: Map.get(data, :npc_name),
      room_id: Map.get(data, :npc_room_id)
    }

    player = %{
      id: character.id,
      pid: self(),
      name: character.name,
      room_id: character.room_id
    }

    NpcAttack.kill_ob(npc, player)
    conn
  end

  defp knock_out(conn, character) do
    updated =
      try do
        case Damage.unconcious(character) do
          {:ok, updated} when is_map(updated) -> updated
          _ -> character
        end
      rescue
        _ -> character
      end

    put_character(conn, updated)
  end

  defp qi_ratio(vitals) do
    max_qi = Map.get(vitals, :max_qi, 1) || 1
    div((Map.get(vitals, :qi, 0) || 0) * 100, max(max_qi, 1))
  end

  defp status_text(ratio, leading_space?) do
    prefix = if leading_space?, do: "( 你", else: "(你"
    prefix <> Messages.eff_status_msg(ratio) <> ")\n\n"
  end

  defp reply(conn, text) do
    text
    |> to_string()
    |> ensure_lf()
    |> then(fn body ->
      conn
      |> render(CommandView, "text", %{text: body})
      |> prompt(CommandView, "prompt", %{})
    end)
  end

  defp ensure_lf(text) do
    if String.ends_with?(text, "\n"), do: text, else: text <> "\n"
  end

  defp delay_ms(seconds, scale), do: max(0, trunc(seconds * 1000 * scale))

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character
end
