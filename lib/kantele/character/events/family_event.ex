defmodule Kantele.Character.FamilyEvent do
  @moduledoc """
  拜师结果处理（A11/N5 v0，玩家侧）

  NPC 应允后**玩家侧**用 `SectMaster.recruit_gate?` 复核收徒门槛（shen/exp/
  心法，以及少林达摩祖师的 11 项门槛），通过才写入 meta.family（含 class 继承）
  并落盘；门槛不过或 NPC 拒绝则展示原因（玩家侧校验）。

  ## 达摩祖师成功后的 LPC 行为（`kungfu/class/shaolin/da-mo.c`）

  `command("char 老衲又得一可塑之才，真是大畅老怀 !")` +
  `新法名 = "渡" + name[1..1]` + NAME_D 改名 + `command("say 从今以后你的法名叫做...")`
  + `command("recruit <id>")`。当 UCL apprentice 段带 `rename_prefix` /
  `rename_index` 时按此落地；`min_int < 阈值` 的**不 return** 语义由
  `recruit_gate?/3` 以 `{:ok, warning}` 返回，此处先显示提示再照常收徒。
  """

  use Kalevala.Character.Event

  import Kalevala.Character.Conn

  alias ExVenture.Characters
  # PlayerMeta 是 `Kantele.Character.PlayerMeta`，不是不存在的 `Kantele.Character`；
  # 旧 alias 会让 `PlayerMeta.put_temp/3`、`put_mark/3` 在运行时 UndefinedFunctionError。
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.CommandView
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.SectMaster
  alias Kantele.World.NameD
  alias Kantele.World.NpcActions.Helpers, as: NpcHelpers
  alias Kantele.World.NpcActions.NpcAttack
  alias Kantele.World.RoomActions.Helpers, as: RoomHelpers
  alias Kantele.World.ShaolinApprenticeDialogue

  # #808 珍珑 pass_zhenlong 分支：仅当 NPC 为「无崖子」且玩家持有
  # temp["pass_zhenlong"] 时触发。依据 LPC wuyazi.c:143-180，该分支在
  # 破珍珑后直接 recruit 并 return，绕过 permit_recruit 与常规数值门；
  # 本文件仅保留 LPC 同分支显式检查的 betrayer/times 门。
  def result(conn, %{data: %{ok: true} = data}) do
    character = conn.character
    apprentice = Map.get(data, :apprentice) || %{}

    cond do
      wuyazi_pass_zhenlong?(character, data) ->
        handle_pass_zhenlong(conn, character, data, apprentice)

      # #744 华山岳不群/岳夫人 `attempt_apprentice`：
      #   `if (query("apprentice_available")) { if (find_call_out("do_recruit") != -1)
      #      say 慢著，一个一个来; else call_out("do_recruit", 2, ob); } else say <已收三个>`
      # LPC 的 `add("apprentice_availavble", -1)` 拼写错误（原文如此），计数从不递减，
      # 故名额分支实际不可达；仍按原文读 `apprentice_available` 并保留拒绝文案。
      true ->
        case recruit_delay_result(conn, character, data, apprentice) do
          nil ->
            gate_result = SectMaster.recruit_gate?(nil, character, apprentice)

            case pending_recruit_result(conn, character, data, apprentice, gate_result) do
              nil -> handle_recruit_gate_result(conn, character, data, apprentice, gate_result)
              handled -> handled
            end

          handled ->
            handled
        end
    end
  end

  def result(conn, %{data: %{ok: false, reason: reason}}), do: reject(conn, reason)

  def result(conn, _event), do: conn

  # #744 延迟收徒（LPC `call_out("do_recruit", 2, ob)`）：未配置 `recruit_delay_ms`
  # 的 NPC 恒返回 nil，原流程零影响。
  defp recruit_delay_result(conn, character, data, apprentice) do
    case recruit_delay_ms(apprentice) do
      nil ->
        nil

      0 ->
        nil

      delay ->
        cond do
          Map.get(data, :recruit_delayed) == true ->
            nil

          Kantele.Character.PlayerMeta.get_temp(character.meta, "pending/recruit_delay") not in [
            nil,
            false,
            0,
            ""
          ] ->
            say_text = Map.get(apprentice, :busy_say) || "慢著，一个一个来。"

            conn
            |> maybe_broadcast_say(character.room_id, npc_name(data, character), say_text)
            |> prompt(CommandView, "prompt", %{})

          apprentice_available(apprentice) == 0 ->
            say_text = Map.get(apprentice, :quota_deny) || "老夫今天已经收了三个弟子，不想再收徒了。"

            conn
            |> maybe_broadcast_say(character.room_id, npc_name(data, character), say_text)
            |> prompt(CommandView, "prompt", %{})

          true ->
            meta =
              Kantele.Character.PlayerMeta.put_temp(
                character.meta,
                "pending/recruit_delay",
                1
              )

            updated = %{character | meta: meta}

            if is_pid(character.pid) do
              Process.send_after(
                character.pid,
                %Kalevala.Event{
                  from_pid: self(),
                  topic: "family/recruit-delayed",
                  data: Map.put(data, :recruit_delayed, true)
                },
                delay
              )
            end

            put_character(conn, updated)
        end
    end
  end

  # `family/recruit-delayed`：LPC call_out 到期后执行 do_recruit（门槛复核 + 收徒）。
  def recruit_delayed(conn, %{data: data}) do
    character = conn.character
    meta = Kantele.Character.PlayerMeta.delete_temp(character.meta, "pending/recruit_delay")

    # result/2 读 conn.character（不读 private.update_character），故直接改角色字段，
    # 否则旧 temp 会被后续 put_character 覆盖回来。
    conn = %{conn | character: %{character | meta: meta}}
    result(conn, %{data: data})
  end

  defp recruit_delay_ms(apprentice) do
    case Map.get(apprentice, :recruit_delay_ms) do
      ms when is_integer(ms) and ms >= 0 -> ms
      _ -> nil
    end
  end

  # LPC `set("apprentice_available", 3)`；缺省 nil 视为不限（老配置零影响）。
  defp apprentice_available(apprentice) do
    case Map.get(apprentice, :apprentice_available) do
      n when is_integer(n) -> n
      _ -> nil
    end
  end

  defp npc_name(data, character) do
    Map.get(data, :master_name) || "#{character.name}"
  end

  # #812 丁春秋 flatter：数字门通过后不直接 recruit，先落 `pending/flatter`
  # 并播「我星宿老仙…」+ 等人拍马 vision；玩家随后执行 flatter 才由
  # `Kantele.World.NpcActions.XingxiuFlatter` 完成 recruit。
  # 未配置 pending_recruit 的 NPC 恒返回 nil → 原流程零影响。
  defp pending_recruit_result(conn, character, data, apprentice, gate_result) do
    case pending_recruit_key(apprentice) do
      nil ->
        nil

      key ->
        pending_recruit_result(conn, character, data, apprentice, key, gate_result)
    end
  end

  defp pending_recruit_result(conn, character, data, apprentice, key, :ok),
    do: maybe_defer_recruit(conn, character, data, apprentice, key)

  defp pending_recruit_result(conn, character, data, apprentice, key, {:ok, _warning}),
    do: maybe_defer_recruit(conn, character, data, apprentice, key)

  defp pending_recruit_result(
         conn,
         character,
         data,
         apprentice,
         key,
         {:ok_with_mark, _warning, mark}
       ) do
    character = put_character_mark(character, mark)
    Records.save(character)
    maybe_defer_recruit(put_character(conn, character), character, data, apprentice, key)
  end

  defp pending_recruit_result(_conn, _character, _data, _apprentice, _key, _gate_result), do: nil

  defp pending_recruit_key(apprentice) do
    case Map.get(apprentice, :pending_recruit) do
      verb when is_binary(verb) and byte_size(verb) > 0 -> "pending/#{verb}"
      _ -> nil
    end
  end

  defp maybe_defer_recruit(conn, character, data, apprentice, key) do
    meta = character.meta || %Kantele.Character.PlayerMeta{}
    room_id = character.room_id
    master_name = Map.get(data, :master_name) || "#{conn.character.name}"

    if truthy_temp?(meta, key) do
      # LPC `if (me->query_temp("pending/flatter")) command("say ..."); return;`
      deny = pending_text(apprentice, :pending_recruit_deny, "你如此不把老仙放在眼里，老仙怎会收你？")

      conn
      |> maybe_broadcast_say(room_id, master_name, deny)
      |> prompt(CommandView, "prompt", %{})
    else
      prompt_text = pending_text(apprentice, :pending_recruit_msg, "我星宿老仙比起古往今来的圣人怎么样啊？")

      emote =
        pending_text(
          apprentice,
          :pending_recruit_emote,
          "星宿老怪微闭双眼，手捻长须，一副等人拍马(flatter)的样子。"
        )

      updated = %{character | meta: Kantele.Character.PlayerMeta.put_temp(meta, key, 1)}

      conn
      |> put_character(updated)
      |> maybe_broadcast_say(room_id, master_name, prompt_text)
      |> maybe_broadcast_emote(room_id, emote)
      |> prompt(CommandView, "prompt", %{})
    end
  end

  defp pending_text(apprentice, key, default) do
    case Map.get(apprentice, key) do
      text when is_binary(text) and byte_size(text) > 0 -> text
      _ -> default
    end
  end

  defp truthy_temp?(meta, key) do
    case Kantele.Character.PlayerMeta.get_temp(meta || %Kantele.Character.PlayerMeta{}, key) do
      nil -> false
      false -> false
      0 -> false
      "" -> false
      _ -> true
    end
  end

  defp maybe_broadcast_emote(conn, room_id, emote) when is_binary(emote) do
    if is_binary(room_id) do
      RoomHelpers.broadcast_vision(conn, room_id, emote <> "\n")
    else
      conn
    end
  end

  defp maybe_broadcast_emote(conn, _room_id, _emote), do: conn

  # 提取既有 case 体，供 pass_zhenlong 分支在执行完传功后复用常规门控分支。
  defp handle_recruit_gate_result(conn, _character, _data, _apprentice, {:error, reason}) do
    reject(conn, reason)
  end

  # 血刀门 class 门：LPC 在拒绝前 `set_temp("pending/join_bonze", 1)`。
  # 只落地 temp，再走普通拒绝文案；不进入收徒成功路径。
  defp handle_recruit_gate_result(
         conn,
         character,
         _data,
         _apprentice,
         {:error_with_temp, reason, key, value}
       ) do
    meta = PlayerMeta.put_temp(character.meta, key, value)
    character = %{character | meta: meta}
    Records.save(character)
    conn = put_character(conn, character)
    reject(conn, reason)
  end

  # 宝象/胜谛 `shen > 0`：LPC 先 command("say ...")，再 this_object()->kill_ob(ob)。
  # 文案由 NPC 房间广播（玩家可见），不再私发一遍；随后向双方投递 combat/start。
  defp handle_recruit_gate_result(conn, character, data, _apprentice, {:error_with_kill, reason}) do
    npc_name = npc_name(data, character)
    master_pid = Map.get(data, :master_pid)

    npc = %{
      id: Map.get(data, :master_id),
      pid: master_pid,
      name: npc_name,
      room_id: character.room_id
    }

    conn =
      maybe_broadcast_say(
        conn,
        character.room_id,
        npc_name,
        String.trim_trailing(reason)
      )

    if is_pid(master_pid) and is_binary(npc.id) do
      NpcAttack.kill_ob(npc, character)
    end

    prompt(conn, CommandView, "prompt", %{})
  end

  defp handle_recruit_gate_result(conn, character, data, apprentice, {:defer, reason, mark}) do
    {mark_key, mark_value} = normalize_defer_mark(mark)
    character = put_character_mark(character, mark_key, mark_value)
    character = maybe_defer_family(character, apprentice)
    Records.save(character)

    conn
    |> put_character(character)
    |> render(CommandView, "text", %{text: "#{reason}\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  defp handle_recruit_gate_result(
         conn,
         character,
         data,
         apprentice,
         {:error_with_mark, reason, mark}
       ) do
    character = put_character_mark(character, mark)
    Records.save(character)
    conn = put_character(conn, character)
    reject(conn, reason)
  end

  defp handle_recruit_gate_result(conn, character, data, apprentice, :ok) do
    accept(conn, character, data, apprentice, "")
  end

  defp handle_recruit_gate_result(conn, character, data, apprentice, {:ok, warning}) do
    accept(conn, character, data, apprentice, warning)
  end

  defp handle_recruit_gate_result(
         conn,
         character,
         data,
         apprentice,
         {:ok_with_mark, warning, mark}
       ) do
    character = put_character_mark(character, mark)
    Records.save(character)
    conn = put_character(conn, character)
    accept(conn, character, data, apprentice, warning)
  end

  # #808 珍珑 pass_zhenlong 分支：无崖子命中后直接 recruit 并 return，
  # 跳过 permit_recruit 与常规数值门；依据 LPC wuyazi.c:143-180。
  defp wuyazi_pass_zhenlong?(character, data) do
    Map.get(data, :master_name) == "无崖子" and
      Kantele.Character.PlayerMeta.get_temp(character.meta, "pass_zhenlong")
  end

  defp handle_pass_zhenlong(conn, character, data, apprentice) do
    # 1. delete_temp("pass_zhenlong")
    character = %{
      character
      | meta: Kantele.Character.PlayerMeta.delete_temp(character.meta, "pass_zhenlong")
    }

    # 2. 检查 betrayer/times：>0 时叹息+告白拒绝（优先于 recruit_gate?/3）
    env = Map.get(character.meta, :env) || %{}
    betrayer = Map.get(env, :betrayer) || Map.get(env, "betrayer") || %{}

    btimes =
      case betrayer do
        %{times: t} when is_integer(t) -> t
        %{"times" => t} when is_integer(t) -> t
        _ -> 0
      end

    cond do
      is_integer(btimes) and btimes > 0 ->
        room_id = character.room_id
        conn = maybe_broadcast_sigh(conn, room_id, data.master_name)
        conn = maybe_broadcast_say(conn, room_id, data.master_name, "你背叛过师门，我不收你。")

        reject(conn, "无崖子说道：「你背叛过师门，我不收你。」\n")

      true ->
        # LPC wuyazi.c:157-159：`command("haha")` + `command("say 你破了珍珑…")`。
        room_id = character.room_id
        master_name = Map.get(data, :master_name) || "无崖子"

        conn =
          conn
          |> maybe_broadcast_emote(room_id, "#{master_name}哈哈大笑。")
          |> maybe_broadcast_say(
            room_id,
            master_name,
            "你破了珍珑，和我是有缘人，我一定要收你为徒！"
          )

        # 3. set("betryer/times", btimes) —— 拼写保留，与 LPC typo 对齐
        env =
          Map.put(
            env,
            "betryer",
            Map.put(Map.get(env, "betryer") || %{}, :times, btimes)
          )

        character = %{character | meta: %{character.meta | env: env}}

        # 4. max_neili < 500 时传功：内力上限 + 随机[500,600)，force/bei ming shengong 提至 50+random(10)
        vitals = Map.get(character.meta, :vitals) || %{}
        max_neili = Map.get(vitals, :max_neili) || 0

        character =
          if max_neili < 500 do
            new_max_neili = 500 + :rand.uniform(100)
            vitals = %{vitals | max_neili: new_max_neili}
            character = %{character | meta: %{character.meta | vitals: vitals}}

            stats = Map.get(character.meta, :stats) || %Stats{}

            stats =
              maybe_set_force(stats)
              |> maybe_set_beiming_shengong()

            character = %{character | meta: %{character.meta | stats: stats}}

            room_id = character.room_id

            conn =
              if is_binary(room_id) do
                RoomHelpers.broadcast_vision(
                  conn,
                  room_id,
                  "$N对$n道：「你内力修为不足，老朽传你一股内力助你一臂之力。」\n"
                )
              else
                conn
              end

            {character, conn}
          else
            {character, conn}
          end

        {character, conn} = character

        # LPC wuyazi.c:161-179：珍珑分支已 `command("recruit ...")` 后直接 return，
        # 不再调用 permit_recruit，也不再检查 force/dodge/int/exp 等常规门。
        # 常规 accept_msg（"想不到在这世上竟然还有人可以继承…"）属于 LPC 第 218-220 行
        # 的非珍珑分支，珍珑分支的台词已在上面按 LPC 原文广播，故此处清空避免私发错文案。
        Records.save(character)

        accept(
          conn,
          character,
          data,
          Map.put(apprentice, :accept_msg, ""),
          ""
        )
    end
  end

  # force < 50 时提至 50+random(10)
  defp maybe_set_force(%Stats{} = stats) do
    if (Map.get(stats.skills, "force") || 0) < 50 do
      Stats.set_skill(stats, "force", 50 + :rand.uniform(10))
    else
      stats
    end
  end

  defp maybe_set_force(stats), do: stats

  # beiming-shengong < 50 时提至 50+random(10)
  defp maybe_set_beiming_shengong(%Stats{} = stats) do
    if (Map.get(stats.skills, "beiming-shengong") || 0) < 50 do
      Stats.set_skill(stats, "beiming-shengong", 50 + :rand.uniform(10))
    else
      stats
    end
  end

  defp maybe_set_beiming_shengong(stats), do: stats

  # LPC command("sigh")：向房间广播叹息动作（不包含行动者自己，对应 {me} 排除）
  defp maybe_broadcast_sigh(conn, room_id, _master_name) do
    if is_binary(room_id) do
      RoomHelpers.broadcast_vision(
        conn,
        room_id,
        "$N叹了口气。\n",
        exclude_actor: true
      )
    else
      conn
    end
  end

  # LPC command("say ...")：向房间广播说话（含行动者自己）
  defp maybe_broadcast_say(conn, room_id, master_name, text) do
    if is_binary(room_id) do
      RoomHelpers.broadcast_vision(
        conn,
        room_id,
        "#{master_name}说道：#{text}\n"
      )
    else
      conn
    end
  end

  defp reject(conn, reason) do
    reason =
      if is_binary(reason) do
        String.replace(reason, "%respect%", NpcHelpers.respect(conn.character))
      else
        reason
      end

    conn
    |> render(CommandView, "text", %{text: "#{reason}\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  defp accept(conn, character, data, apprentice, warning) do
    old_name = character.name
    student_generation = get_in(character.meta.family || %{}, [:generation])

    family =
      %{name: data.family, master_id: data.master_id, master_name: data.master_name}
      |> put_class(apprentice)
      |> put_generation(apprentice)
      |> put_recruit_family_title(apprentice)

    meta =
      character.meta
      |> Map.put(:family, family)
      |> Map.put(:stats, init_gongxian(character.meta.stats))
      |> put_recruit_title(apprentice)
      |> delete_promotion_flags(apprentice)
      |> delete_mark_on_accept(apprentice)

    character =
      character
      |> Map.put(:meta, meta)
      |> maybe_rename(apprentice, data)

    Records.save(character)

    conn =
      conn
      |> put_character(character)
      |> maybe_broadcast_recruit_emote(character, data, apprentice)
      |> announce_tonsure(character, apprentice, data, student_generation, old_name)

    text =
      case Map.get(apprentice, :accept_msg) do
        msg when is_binary(msg) and byte_size(msg) > 0 ->
          custom =
            msg
            |> String.replace("%new_name%", character.name)
            # 昆仑 RANK_D->query_respect(me) 以显式占位落地；完整动态敬称见缺口 #758。
            |> String.replace("%respect%", NpcHelpers.respect(character))
            |> ensure_lf()

          warning <> custom

        _ ->
          warning <>
            "#{data.master_name}捋须点头：「好，从今日起你便是#{data.family}门下弟子，好生修炼，莫堕了师门名声。」\n"
      end

    conn
    |> render(CommandView, "text", %{text: text})
    |> maybe_post_recruit(character, data, apprentice)
    |> prompt(CommandView, "prompt", %{})
  end

  # GAP #980 LPC 收徒成功 `command("nod"/"smile"/...)`：中文动作广播。
  defp maybe_broadcast_recruit_emote(conn, character, data, apprentice) do
    case Map.get(apprentice, :recruit_emote) do
      emote when is_binary(emote) and byte_size(emote) > 0 ->
        master_name = Map.get(data, :master_name) || ""
        maybe_broadcast_emote(conn, character.room_id, "#{master_name}#{emote}")

      _ ->
        conn
    end
  end

  # GAP #981 LPC 五毒教 attempt_apprentice `ob->set("title", ...)`。
  defp put_recruit_title(meta, apprentice) do
    case Map.get(apprentice, :recruit_title) do
      title when is_binary(title) and byte_size(title) > 0 -> Map.put(meta, :title, title)
      _ -> meta
    end
  end

  # #1452 LPC `assign_apprentice(title, privs)`：收徒时把称号写入 family 标题，
  # 供 `meta.family.title` 持久化（serialize_family/restore_family 已配套）。默认 "弟子"。
  defp put_recruit_family_title(family, apprentice) do
    case Map.get(apprentice, :recruit_title) do
      title when is_binary(title) and byte_size(title) > 0 ->
        Map.put(family, :title, title)

      _ ->
        Map.put(family, :title, "弟子")
    end
  end

  # #964 LPC ouyangke.c:151-159：`message_vision` + `recruit` 之后，若玩家尚未
  # 拥有 `special/shenshe`，NPC 先 say 提示、再 whisper 口诀、最后 set 标记。
  # 仅配置 post_recruit_* 的师父启用；未配置门派零影响。
  defp maybe_post_recruit(conn, character, data, apprentice) do
    configured? =
      is_binary(Map.get(apprentice, :post_recruit_say)) or
        is_binary(Map.get(apprentice, :post_recruit_whisper)) or
        is_binary(Map.get(apprentice, :post_recruit_env_key))

    if configured? and post_recruit_allowed?(character, apprentice) do
      character = maybe_set_post_recruit_env(character, apprentice)
      conn = put_character(conn, character)

      if is_binary(Map.get(apprentice, :post_recruit_env_key)) do
        Records.save(character)
      end

      conn
      |> maybe_post_recruit_say(character, data, apprentice)
      |> maybe_post_recruit_whisper(character, data, apprentice)
    else
      conn
    end
  end

  defp post_recruit_allowed?(character, apprentice) do
    case Map.get(apprentice, :post_recruit_if_missing) do
      key when is_binary(key) and byte_size(key) > 0 ->
        is_nil(env_value(character, key)) or env_value(character, key) == 0

      _ ->
        true
    end
  end

  defp maybe_set_post_recruit_env(character, apprentice) do
    case Map.get(apprentice, :post_recruit_env_key) do
      key when is_binary(key) and byte_size(key) > 0 ->
        env =
          Map.put(character.meta.env || %{}, key, Map.get(apprentice, :post_recruit_env_value, 1))

        %{character | meta: %{character.meta | env: env}}

      _ ->
        character
    end
  end

  defp maybe_post_recruit_say(conn, character, data, apprentice) do
    case Map.get(apprentice, :post_recruit_say) do
      text when is_binary(text) and byte_size(text) > 0 ->
        master_name = Map.get(data, :master_name) || character.name
        maybe_broadcast_say(conn, character.room_id, master_name, text)

      _ ->
        conn
    end
  end

  defp maybe_post_recruit_whisper(conn, character, data, apprentice) do
    case Map.get(apprentice, :post_recruit_whisper) do
      text when is_binary(text) and byte_size(text) > 0 ->
        master_name = Map.get(data, :master_name) || "师父"
        conn = render(conn, CommandView, "text", %{text: "#{master_name}在你耳边低声说道：#{text}\n"})

        if is_binary(character.room_id) and is_pid(Map.get(character, :pid)) do
          Kantele.World.Room.tell_room(
            %Kantele.World.Room{id: character.room_id},
            "#{master_name}对#{character.name}低声耳语。\n",
            character.pid
          )
        end

        conn

      _ ->
        conn
    end
  end

  defp env_value(character, key) do
    env = Map.get(character.meta || %{}, :env) || %{}
    Map.get(env, key) || Map.get(env, String.to_atom(key))
  end

  # #903 标记可带值：{mark_key, value}（黄药师指派弟子），裸字符串保持旧行为（值 1）。
  defp normalize_defer_mark({key, value}) when is_binary(key), do: {key, value}
  defp normalize_defer_mark(key), do: {key, 1}

  # #903 黄药师 `set("family/family_name", "桃花岛")` 但不 `recruit`。
  # 只在配置显式给出 defer_family 时写入，老配置零影响。
  defp maybe_defer_family(character, apprentice) do
    case Map.get(apprentice, :defer_family) do
      family when is_binary(family) and byte_size(family) > 0 ->
        meta = %{character.meta | family: Map.put(character.meta.family || %{}, :name, family)}
        %{character | meta: meta}

      _ ->
        character
    end
  end

  # #869 梅庄：黑白子/黄钟公收徒成功后 `delete("move_party/日月神教--梅庄")`。
  defp put_character_mark(character, mark, value)
       when is_binary(mark) and byte_size(mark) > 0 do
    %{character | meta: PlayerMeta.put_mark(character.meta, mark, value)}
  end

  defp put_character_mark(character, mark) when is_binary(mark),
    do: put_character_mark(character, mark, 1)

  defp put_character_mark(character, _mark), do: character

  # #869 收徒成功后删除 move_party 标记；未配置该字段的门派完全不变。
  defp delete_mark_on_accept(meta, apprentice) do
    case {Map.get(apprentice, :delete_mark_on_accept), Map.get(apprentice, :defer_mark)} do
      {true, mark} when is_binary(mark) and byte_size(mark) > 0 ->
        %{meta | marks: Map.delete(meta.marks || %{}, mark)}

      _ ->
        meta
    end
  end

  # LPC `new_name = "渡" + name[1..1]`（rename_index=1 → 第二字，0-based grapheme）。
  # NAME-D 流程（LPC `NAME_D->remove_name/map_name` 等价）：
  #   1. NameD.remove_name(old_name, id)   释放旧名
  #   2. NameD.change_name(...) 检查新名是否冲突
  #   3. NameD.map_name(new_name, id)      登记新名
  #   4. Characters.rename_by_name/2       同步落盘 DB 档案名
  defp maybe_rename(character, apprentice, _data) do
    case {Map.get(apprentice, :rename_surname_from), Map.get(apprentice, :rename_surname_to)} do
      {from, to}
      when is_binary(from) and byte_size(from) > 0 and is_binary(to) and byte_size(to) > 0 ->
        maybe_rename_surname(character, from, to)

      _ ->
        maybe_rename_prefix(character, apprentice)
    end
  end

  # 原少林「法名 = 前缀 + 第 index 字」分支，保持既有行为不变。
  defp maybe_rename_prefix(character, apprentice) do
    prefix = Map.get(apprentice, :rename_prefix)

    if is_binary(prefix) and byte_size(prefix) > 0 and is_binary(character.name) do
      index = Map.get(apprentice, :rename_index, 1)
      rest = character.name |> String.graphemes() |> Enum.at(index) || ""
      new_name = prefix <> rest
      if byte_size(new_name) > 0, do: rename_character(character, new_name), else: character
    else
      character
    end
  end

  # #745 绝情谷 chi.c:132-145：仅当弟子姓「公孙」时改姓为「裘」并同步改名。
  # ex 无独立 purename 字段，以 env.surname + character.name 的前 N 个 grapheme
  # 等价还原 `purename`；NAME_D / DB 改名走与少林法名同一条管线。
  defp maybe_rename_surname(character, from, to) do
    name = character.name

    if is_binary(name) and String.starts_with?(name, from) do
      graphemes = String.graphemes(name)
      count = String.graphemes(from) |> length()

      if length(graphemes) > count and env_surname(character) == from do
        new_name = to <> (Enum.drop(graphemes, count) |> Enum.join())
        character = rename_character(character, new_name)
        meta = character.meta || %{}
        env = Map.get(meta, :env) || %{}
        %{character | meta: Map.put(meta, :env, Map.put(env, :surname, to))}
      else
        character
      end
    else
      character
    end
  end

  defp env_surname(character) do
    env = Map.get(character.meta || %{}, :env) || %{}
    Map.get(env, :surname) || Map.get(env, "surname")
  end

  # 1. 释放旧名 → 2. 查重 → 3. 登记新名 → 4. DB 落盘；失败一律保留旧名。
  defp rename_character(character, new_name) do
    NameD.ensure!()
    old_name = character.name
    NameD.remove_name(old_name, character.id)

    case NameD.change_name(old_name, character.id, new_name, false) do
      {:ok, _new_name} ->
        NameD.map_name(new_name, character.id)

        case Characters.rename_by_name(old_name, new_name) do
          {:ok, _} ->
            %{character | name: new_name}

          {:error, :not_found} ->
            Logger.warn("name_d: 旧名 #{old_name} 未在 DB 中找到，保留旧名")
            character

          {:error, :invalid} ->
            Logger.warn("name_d: 新名 #{new_name} 不合法或已被占用，保留旧名")
            character

          {:error, :db_unavailable} ->
            Logger.warn("name_d: DB 不可用，#{old_name} 未落盘")
            character
        end

      {:error, reason} ->
        Logger.warn("name_d: #{old_name} -> #{new_name} 被拒绝：#{reason}，保留旧名")
        character
    end
  end

  # LPC `command("char ...")` / `command("say ...")`：各字辈 attempt_apprentice 文案不同，
  # 由 ShaolinApprenticeDialogue 按分支选行；ex 无 NPC 社交频道，统一按房间 vision 广播。
  defp announce_tonsure(conn, character, apprentice, data, student_generation, old_name) do
    room_id = character.room_id

    if is_binary(room_id) do
      master = data.master_name

      ShaolinApprenticeDialogue.lines(
        apprentice,
        master,
        old_name,
        character.name,
        student_generation
      )
      |> Enum.reduce(conn, fn {channel, text}, acc ->
        verb = if channel == :char, do: "大笑道", else: "说道"

        RoomHelpers.broadcast_vision(
          acc,
          room_id,
          "#{master}#{verb}：#{ensure_lf(text)}"
        )
      end)
    else
      conn
    end
  end

  defp ensure_lf(text) when is_binary(text) do
    if String.ends_with?(text, "\n"), do: text, else: text <> "\n"
  end

  # class 继承（LPC: if ob->query("class") != "taoist" ob->set("class", "taoist")）；
  # bonze/eunach 不传播（对齐 Family.recruit_apprentice 的 class_propagate? 判据）
  defp put_class(family, %{class: class}) when class not in [nil, "bonze", "eunach"],
    do: Map.put(family, :class, class)

  defp put_class(family, _apprentice), do: family

  # LPC recruit_apprentice(): family["generation"] = my_family["generation"] + 1。
  # 只有 UCL 显式配置 master_generation 的师父才写，避免改变其它门派既有存档形状。
  defp put_generation(family, %{master_generation: master_gen}) when is_integer(master_gen),
    do: Map.put(family, :generation, master_gen + 1)

  defp put_generation(family, _apprentice), do: family

  # cheng/hui/dao/xuan/du.h 在越级收徒成功后 delete_temp("have_letter") /
  # delete_temp("apprentice_ok")。只在配置了 delete_flags_on_rename 时执行，
  # 与 rename_prefix 同批配置，避免误清其它门派的临时标记。
  defp delete_promotion_flags(meta, apprentice) do
    if Map.get(apprentice, :delete_flags_on_rename) == true do
      meta
      |> Kantele.Character.PlayerMeta.delete_temp("have_letter")
      |> Kantele.Character.PlayerMeta.delete_temp("apprentice_ok")
    else
      meta
    end
  end

  defp init_gongxian(%{gongxian: nil} = stats), do: %{stats | gongxian: 0}
  defp init_gongxian(stats), do: stats
end
