defmodule Kantele.Character.ChannelCommand do
  @moduledoc """
  公共频道命令（LPC `adm/daemons/channeld.c::do_channel/4`，含 `verb*` 频道表情）。

  守卫序严格按 LPC 原文（channeld.c:252-438），拒绝文案逐字对齐：

  1. 频道未注册 → 返回 0（路由层不存在此问题：只有注册表里的 verb 被注册）
  2. `is_chatter()` → 「聊天魂魄目前不能使用各种频道。\\n」
     （EX 无 chatter 克隆对象，守卫按 player 恒假，见 `chatter?/1`）
  3. `is_player && !wizardp`：未 `registered` → 「你必须在注册以后才能够使用各种频道。\\n」；
     `ic` 年龄 < 18 → 「你必须成年以后才能使用<name>频道。\\n」；
     `rumor` 年龄 < 30 → 「等你三十岁以后再使用<name>频道吧。\\n」
  4. 空 arg → "..."（LPC: `!stringp(arg) || arg == "" || arg == " "`）
  5. ultrap：非 ultrap 用 `ultra` → 「等你成了大宗师再使用这个频道吧！\\n」
     （ultrap 的 `chat` 自动升格 ultra 且不用 `env/no_autoultra` 时，
     LPC 的 `!me->query("env/no_autoultra")` 是 C 的 `!0` 恒真怪癖——任何
     env 值都升格；EX 照 LPC 原样升格，不建模 no_autoultra）
  6. `rumor` 耗精：非巫师、`jing > 50` 扣 `random(36)`，否则
     「你已经没力气散播谣言了！\\n」（携带 rumor generator 的免耗，EX 无此物品，
     按未携带处理）
  7. `ban_say(1)` → 静默返回 0（无任何输出）
  8. `chblk_on` → 「你的频道被关闭了！\\n」
  9. `doing == "scheme"`：`jing < 100` → 「你现在的精神不济，等一会儿吧。\\n」，
     否则扣 50 精（EX 的 scheme 运行态在 `conn.private[:scheme]`）
  10. 4 秒防重复：`now - last_use_channel < 4` 且 `last_message == arg` →
      「不要在短期内使用频道发布重复的信息。\\n」（写在 `meta.temp`，会话态）
  11. `only` 族群门：wiz（静默 0）/ arch（静默 0，表中无此频道）/
      party·family·league 无身份拒绝 + 频道名动态拼装（见 `group_prefix/3`）
  12. `shout` 专用分支：非巫师 `neili < 500` →
      「你的内力太差，无法喊出那么大的声音。\\n」，否则扣 `300 + random(200)` 内力，
      全服广播 `<name>纵声长啸：<arg>`，自己额外回显「你纵声长啸：<arg>」
  13. 自动 tune：首次在本频道发言 → 加入 `meta.channels` 并输出
      「你打开了<name>频道。\\n」（rultra 例外走下一步拒绝语）
  14. `for_listen`（rultra）→ 「这个频道只能用来听取别人的交谈。\\n」返回 1

  发布：组装 `meta`（prefix 七字段 + who_kind + self_text）后 `publish_message/5`
  到目标频道（ultra 的消息子类是 `channel:chat`，EX 对应发布到 `chat` 频道；
  投递过滤在玩家进程 `ChannelEvent`）；LPC 的频道日志、QQ 同步与 intermud
  中继无 EX 对应基础设施，不建模（见 `Kantele.Character.Channels` moduledoc）。

  渲染分工：View 拼模板（模板常量不在注册表里复制，命令层按 LPC 原版动态
  拼好的 prefix 随 meta 传入）；发言者身份行（who）在命令层组装：
  - rumor 匿名：who = "某人"（对所有人一致，含自己——LPC 同样匿名）
  - 其它：`name <name_raw>` + （name == name(1) 时加 `[Id]`）+ 色码，
    然后 + msg_color（View 还原色码；本端口不输出 ansi 前缀串，
    见 ChannelView moduledoc 的色码说明）

  `general` 是 EX 既有兼容频道（非 LPC）：保留其原有行为（仅 chblk 门 +
  直接发布），不走上面 LPC 管道，避免破坏既有公告链。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.Age
  alias Kantele.Character.Channels
  alias Kantele.Character.CommandView
  alias Kantele.Character.Family
  alias Kantele.Character.Party
  alias Kantele.Character.Reborn
  alias Kantele.Character.VoteRules

  # ---- 通用入口（路由按 verb 分发到这里） ----

  def speak(conn, verb, arg), do: do_channel(conn, verb, arg, false)
  def emote(conn, verb, arg), do: do_channel(conn, verb, arg, true)

  # ---- 路由 verb 入口（commands.ex 的 parse 声明与此一一对应） ----
  # speak 版：params["text"]；emote 版：verb*；bare 版：空发言（LPC arg → "..."）。

  def chat(conn, params), do: speak(conn, "chat", params["text"])
  def chat_emote(conn, params), do: emote(conn, "chat", params["text"])
  def chat_bare(conn, _params), do: speak(conn, "chat", nil)

  def rumor(conn, params), do: speak(conn, "rumor", params["text"])
  def rumor_emote(conn, params), do: emote(conn, "rumor", params["text"])
  def rumor_bare(conn, _params), do: speak(conn, "rumor", nil)

  def sing(conn, params), do: speak(conn, "sing", params["text"])
  def sing_emote(conn, params), do: emote(conn, "sing", params["text"])
  def sing_bare(conn, _params), do: speak(conn, "sing", nil)

  def bill(conn, params), do: speak(conn, "bill", params["text"])
  def bill_bare(conn, _params), do: speak(conn, "bill", nil)

  def ic(conn, params), do: speak(conn, "ic", params["text"])
  def ic_emote(conn, params), do: emote(conn, "ic", params["text"])
  def ic_bare(conn, _params), do: speak(conn, "ic", nil)

  def party(conn, params), do: speak(conn, "party", params["text"])
  def party_emote(conn, params), do: emote(conn, "party", params["text"])
  def party_bare(conn, _params), do: speak(conn, "party", nil)

  def family(conn, params), do: speak(conn, "family", params["text"])
  def family_emote(conn, params), do: emote(conn, "family", params["text"])
  def family_bare(conn, _params), do: speak(conn, "family", nil)

  def ultra(conn, params), do: speak(conn, "ultra", params["text"])
  def ultra_emote(conn, params), do: emote(conn, "ultra", params["text"])
  def ultra_bare(conn, _params), do: speak(conn, "ultra", nil)

  def inter(conn, params), do: speak(conn, "inter", params["text"])
  def inter_emote(conn, params), do: emote(conn, "inter", params["text"])
  def inter_bare(conn, _params), do: speak(conn, "inter", nil)

  def sys(conn, params), do: speak(conn, "sys", params["text"])
  def sys_emote(conn, params), do: emote(conn, "sys", params["text"])
  def sys_bare(conn, _params), do: speak(conn, "sys", nil)

  def wiz(conn, params), do: speak(conn, "wiz", params["text"])
  def wiz_emote(conn, params), do: emote(conn, "wiz", params["text"])
  def wiz_bare(conn, _params), do: speak(conn, "wiz", nil)

  def debug(conn, params), do: speak(conn, "debug", params["text"])
  def debug_emote(conn, params), do: emote(conn, "debug", params["text"])
  def debug_bare(conn, _params), do: speak(conn, "debug", nil)

  def rultra(conn, params), do: speak(conn, "rultra", params["text"])
  def rultra_emote(conn, params), do: emote(conn, "rultra", params["text"])
  def rultra_bare(conn, _params), do: speak(conn, "rultra", nil)

  def shout(conn, params), do: speak(conn, "shout", params["text"])
  def shout_bare(conn, _params), do: speak(conn, "shout", nil)

  # ---- 兼容入口：既有 general 频道与测试 ----

  def general(conn, params) do
    if VoteRules.channel_blocked?(conn.character) do
      conn
      |> render(CommandView, "text", %{text: "你的频道被关闭了！\n"})
      |> prompt(CommandView, "prompt", %{})
      |> assign(:prompt, false)
    else
      conn
      |> publish_message("general", params["text"], [], &publish_error/2)
      |> assign(:prompt, false)
    end
  end

  # ---- do_channel 主体（LPC 顺序，逐条对应） ----

  defp do_channel(conn, verb, arg, emote?) do
    character = conn.character
    spec = Channels.get(verb)

    cond do
      is_nil(spec) ->
        # LPC: undefinedp(channels[verb]) → return 0
        conn

      chatter?(character) ->
        # LPC: is_chatter() → notify_fail
        reject(conn, "聊天魂魄目前不能使用各种频道。\n")

      not Access.wizardp(character) and not registered?(character) ->
        # LPC: is_player && !wizardp && !query("registered")
        reject(conn, "你必须在注册以后才能够使用各种频道。\n")

      true ->
        case age_gate_reject(character, verb, spec) do
          nil -> step_empty_arg(conn, spec, arg, emote?)
          text -> reject(conn, text)
        end
    end
  end

  # LPC 年龄门：仅 `is_player && !wizardp` 生效——巫师豁免必须在此判定
  # （do_channel 的 true 分支同时覆盖巫师与已注册玩家，不能依赖入口已过滤）。
  # ic < 18、rumor < 30，拒绝语逐字对齐。
  defp age_gate_reject(character, verb, spec) do
    cond do
      verb not in ["ic", "rumor"] -> nil
      Access.wizardp(character) -> nil
      verb == "ic" -> ic_age_reject(character, spec)
      true -> rumor_age_reject(character, spec)
    end
  end

  defp ic_age_reject(character, spec) do
    if Age.age(character) < 18, do: "你必须成年以后才能使用#{spec.name}频道。\n"
  end

  defp rumor_age_reject(character, spec) do
    if Age.age(character) < 30, do: "等你三十岁以后再使用#{spec.name}频道吧。\n"
  end

  # LPC: 空 arg → "..."；ultra 升格/拒绝；rumor 耗精
  # shout 空 arg 在 LPC 中提前拒绝「你想要大叫什么？\n」（channeld.c:401-402），
  # 须在 normalize_arg 之前检查，因为 normalize_arg 会把 nil/""/" " 统一成 "..."。
  defp step_empty_arg(conn, spec, arg, emote?) do
    if spec.verb == "shout" and shout_arg_empty?(arg) do
      reject(conn, "你想要大叫什么？\n")
    else
      step_empty_arg_rest(conn, spec, arg, emote?)
    end
  end

  defp step_empty_arg_rest(conn, spec, arg, emote?) do
    arg = normalize_arg(arg)
    verb = spec.verb
    character = conn.character

    if verb == "ultra" and not Reborn.ultrap?(character) do
      reject(conn, "等你成了大宗师再使用这个频道吧！\n")
    else
      verb = if verb == "chat" and Reborn.ultrap?(character), do: "ultra", else: verb
      spec = Channels.get(verb) || spec

      case rumor_cost(conn, verb) do
        {:ok, conn} -> step_ban_say(conn, spec, arg, emote?)
        {:error, conn} -> conn
      end
    end
  end

  defp shout_arg_empty?(arg), do: is_nil(arg) or arg in ["", " "]

  defp rumor_cost(conn, "rumor") do
    # 非巫师、携带 rumor generator 的免耗：EX 无此物品，按未携带处理
    if Access.wizardp(conn.character) do
      {:ok, conn}
    else
      pay_rumor_cost(conn)
    end
  end

  defp rumor_cost(conn, _verb), do: {:ok, conn}

  defp pay_rumor_cost(conn) do
    jing = vitals_jing(current(conn))

    if jing > 50 do
      cost = :rand.uniform(36) - 1
      {:ok, put_jing(conn, jing - cost)}
    else
      {:error, reject(conn, "你已经没力气散播谣言了！\n")}
    end
  end

  # LPC: ban_say(1) → return 0（静默）
  defp step_ban_say(conn, spec, arg, emote?) do
    if ban_say?(current(conn)) do
      conn |> assign(:prompt, false)
    else
      step_chblk(conn, spec, arg, emote?)
    end
  end

  # LPC: chblk_on → notify_fail
  defp step_chblk(conn, spec, arg, emote?) do
    if VoteRules.channel_blocked?(conn.character) do
      reject(conn, "你的频道被关闭了！\n")
    else
      step_scheme(conn, spec, arg, emote?)
    end
  end

  # LPC: doing == "scheme" 时 jing>=100 扣 50，否则拒绝
  defp step_scheme(conn, spec, arg, emote?) do
    # Private 是 struct、无 Access；按 SchemeStepEvent 约定读 Map.get
    if Map.get(conn.private, :scheme) do
      jing = vitals_jing(current(conn))

      if jing < 100 do
        reject(conn, "你现在的精神不济，等一会儿吧。\n")
      else
        conn
        |> put_jing(jing - 50)
        |> step_repeat(spec, arg, emote?)
      end
    else
      step_repeat(conn, spec, arg, emote?)
    end
  end

  # LPC: 4 秒内重复相同消息 → 拒绝（temp: last_message / last_use_channel）
  defp step_repeat(conn, spec, arg, emote?) do
    character = current(conn)
    meta = character.meta
    temp = (meta && Map.get(meta, :temp)) || %{}
    now = :os.system_time(:second)
    last_at = Map.get(temp, :last_use_channel, 0)
    within = now - last_at < 4 and last_at > 0

    if within and Map.get(temp, :last_message) == arg do
      reject(conn, "不要在短期内使用频道发布重复的信息。\n")
    else
      temp =
        temp
        |> Map.put(:last_message, arg)
        |> Map.put(:last_use_channel, if(within, do: last_at, else: now))

      # 以 current 为源写回，否则会把先前 step 的 put_character（如 rumor 扣精）覆盖掉
      conn
      |> put_character(%{character | meta: %{meta | temp: temp}})
      |> step_only(spec, arg, emote?)
    end
  end

  # LPC: switch（channels[verb]["only"]）—— 族群门 + 动态前缀拼装
  defp step_only(conn, spec, arg, emote?) do
    case spec.only do
      "wiz" -> wiz_gate(conn, spec, arg, emote?, 3)
      "arch" -> wiz_gate(conn, spec, arg, emote?, 4)
      "party" -> party_gate(conn, spec, arg, emote?)
      "family" -> family_gate(conn, spec, arg, emote?)
      "league" -> league_gate(conn, spec, arg, emote?)
      _ -> step_shout(conn, spec, arg, emote?, nil)
    end
  end

  # LPC: wiz_level < min（wiz 频道 3 / arch 频道 4）→ return 0（静默）。
  # arch 在表中无频道定义，此门仅备查（filter_listener 仍处理 arch）。
  defp wiz_gate(conn, spec, arg, emote?, min_level) do
    if Access.wiz_level(conn.character) < min_level do
      conn |> assign(:prompt, false)
    else
      step_shout(conn, spec, arg, emote?, nil)
    end
  end

  defp party_gate(conn, spec, arg, emote?) do
    case Party.name(conn.character) do
      nil -> reject(conn, "你还是先加入一个帮派再说吧。\n")
      party -> step_shout(conn, spec, arg, emote?, group_prefix(spec, party))
    end
  end

  defp family_gate(conn, spec, arg, emote?) do
    # meta.family 可为 nil（Family.name/1 不容 nil 入参）
    character = current(conn)
    family = character.meta && Map.get(character.meta, :family)

    case family && Family.name(family) do
      nil -> reject(conn, "你还是先加入一个门派再说吧。\n")
      name -> step_shout(conn, spec, arg, emote?, group_prefix(spec, name))
    end
  end

  defp league_gate(conn, spec, arg, emote?) do
    case league_name(conn.character) do
      nil -> reject(conn, "你还是先和别人结义同盟再说吧。\n")
      fname -> step_shout(conn, spec, arg, emote?, group_prefix(spec, fname))
    end
  end

  # LPC shout 专用分支（channeld.c:399-417）
  defp step_shout(conn, spec, arg, emote?, prefix) do
    if spec.verb == "shout" do
      shout_speak(conn, arg)
    else
      step_autotune(conn, spec, arg, emote?, prefix)
    end
  end

  defp shout_speak(conn, arg) do
    if Access.wizardp(current(conn)) do
      shout_publish(conn, current(conn), arg)
    else
      pay_shout_cost(conn, arg)
    end
  end

  # LPC: 非巫师 neili >= 500 先扣 300 + random(200)，不足则拒绝（扣费在判定之后，
  # 与 LPC `if (me->query("neili") < 500) fail; me->add("neili", -(300+random(200)))` 同序）
  defp pay_shout_cost(conn, arg) do
    neili = vitals_neili(current(conn))

    if neili < 500 do
      reject(conn, "你的内力太差，无法喊出那么大的声音。\n")
    else
      conn
      |> put_neili(neili - (300 + :rand.uniform(200) - 1))
      |> shout_publish(current(conn), arg)
    end
  end

  defp shout_publish(conn, character, arg) do
    # LPC: shout(msg) 全服广播（绕 tune 过滤、绕族群门）+ write 自	echo
    conn
    |> publish_message(
      "shout",
      arg,
      [
        type: "shout",
        meta: %{
          who: character.name,
          who_kind: "shout",
          character_id: character.id,
          self_text: "你纵声长啸：#{arg}\n"
        }
      ],
      &publish_error/2
    )
    |> assign(:prompt, false)
  end

  # LPC: 自动 tune（首次发言加入 channels）+ for_listen 拒绝
  defp step_autotune(conn, spec, arg, emote?, prefix) do
    tuned = tuned_channels(current(conn))

    if spec.for_listen do
      # LPC: for_listen 在自动 tune 之后拒绝并返回 1（频道已加入收听列表！）
      conn
      |> maybe_autotune(spec, tuned)
      |> render(CommandView, "text", %{text: "这个频道只能用来听取别人的交谈。\n"})
      |> prompt(CommandView, "prompt", %{})
      |> assign(:prompt, false)
    else
      conn
      |> maybe_autotune(spec, tuned)
      |> step_publish(spec, arg, emote?, prefix)
    end
  end

  defp maybe_autotune(conn, spec, tuned) do
    if spec.verb in tuned do
      conn
    else
      character = current(conn)
      meta = %{character.meta | channels: tuned ++ [spec.verb]}

      conn
      |> put_character(%{character | meta: meta})
      |> render(CommandView, "text", %{text: "你打开了#{spec.name}频道。\n"})
      |> subscribe(spec.verb, [], &publish_error/2)
    end
  end

  # LPC: 频道表情分支 + 身份行拼装 + 发布
  defp step_publish(conn, spec, arg, emote?, prefix) do
    if emote? do
      case channel_emote(conn, spec, arg) do
        {:ok, conn, text} -> publish_speak(conn, spec, text, true, prefix)
        {:error, conn} -> conn
      end
    else
      publish_speak(conn, spec, arg, false, prefix)
    end
  end

  # 对应 LPC emote 分支：无 msg_emote → 「这个频道不支持表情动词。」；
  # 表情不存在 → LPC tier 1/2 返回 nil 然后 `return 0` 静默（含 unknown 动词 tier 4 的
  # 「没有 X 这个表情动词」是 EMOTE_D 内部文案，channeld 未转发——照 LPC 不输出）。
  # 返回 {:ok, conn, text} | {:error, conn}，由 step_publish 按结果决定走 publish。
  defp channel_emote(conn, spec, arg) do
    if is_nil(spec.msg_emote) do
      {:error, reject(conn, "这个频道不支持表情动词。\n")}
    else
      [vb | rest] = String.split(arg, ~r/\s+/, parts: 2)
      emote_arg = List.first(rest) || ""
      tier = if spec.anonymous, do: 2, else: 1

      case emote_view(conn, vb, emote_arg, tier, spec) do
        {:ok, text} -> {:ok, conn, text}
        :error -> {:error, conn}
      end
    end
  end

  # LPC: EMOTE_D->do_emote(me, vb, arg, tier, local, msg_color)
  # tier 1（普通频道）用 others 视图；tier 2（rumor）用 others 视图并匿名化 local。
  # EX 的 Emotes 模板替换（$N/$P/$S/$s/$C/$c/$R/$r/$n/$p）见 emote_view_text/3。
  defp emote_view(conn, vb, emote_arg, tier, spec) do
    case Kantele.Character.Emotes.get_emote(vb) do
      :error -> :error
      {:ok, emote} -> {:ok, emote_view_text(conn, emote, emote_arg, tier, spec)}
    end
  end

  defp emote_view_text(conn, emote, emote_arg, tier, spec) do
    me = conn.character
    text0 = emote.others || emote.text || ""

    target = if emote_arg == "", do: nil, else: find_present_target(conn, emote_arg)
    target_name = if target, do: target.name, else: emote_arg

    subs = %{
      "N" => display_name(me, spec),
      "P" => target_name,
      "S" => pronoun(me),
      "s" => pronoun(me),
      "C" => display_name(me, spec),
      "c" => display_name(me, spec),
      "R" => "",
      "r" => "",
      "n" => target_name,
      "p" => target_name
    }

    text =
      if tier == 2 and spec.anonymous do
        String.replace(text0, display_name(me, spec), spec.anonymous)
      else
        text0
      end

    Enum.reduce(subs, text, fn {k, v}, acc ->
      String.replace(acc, "$" <> k, v)
    end)
  end

  defp pronoun(%{meta: meta}) do
    gender =
      (meta && Map.get(meta, :gender)) ||
        (meta && Map.get(meta.env || %{}, :gender)) || ""

    case gender do
      "female" -> "她"
      "male" -> "他"
      _ -> "他"
    end
  end

  defp pronoun(_), do: "他"

  defp find_present_target(_conn, _arg), do: nil

  # ---- 身份行 + 发布（LPC:492-557） ----

  defp publish_speak(conn, spec, arg, emote?, prefix) do
    character = current(conn)
    who_kind = if spec.anonymous, do: "anonymous", else: "named"
    who = speaker_display(character, spec)

    # LPC: message("channel:" + ((verb == "ultra") ? "chat" : verb), msg, obs)
    deliver_verb = if spec.verb == "ultra", do: "chat", else: spec.verb

    meta = %{
      who: who,
      who_kind: who_kind,
      prefix: prefix,
      listen_verb: spec.verb,
      emote: emote?,
      character_id: character.id
    }

    conn
    |> publish_message(deliver_verb, arg, [meta: meta], &publish_error/2)
    |> assign(:prompt, false)
  end

  # LPC 身份行（channeld.c:492-516）：
  # - anonymous（rumor）：who = "某人"（含自己；View 用 marker 渲染，不需另拼）
  # - 其它：me->name(name_raw)；who == me->name(1) 时 who += msg_color + "[Id]"；
  #         who += msg_color（之后 View 的 normalize 负责拼最终行）
  # 这里只产出 who 纯文本 + who_kind，色码/[Id] 拼装在 View（保持视图为
  # 唯一渲染层；见 ChannelView 的 "listen" 重写）。
  defp speaker_display(character, spec) do
    if spec.anonymous do
      spec.anonymous
    else
      display_name(character, spec)
    end
  end

  # LPC me->name(name_raw)：name_raw 为真时不加 id 后缀；为假时 name(属性) 
  # 在含 title/nickname 的角色上可能已经带 id（name(1) 的形态），
  # 这里与 LPC who == name(1) 的判定等价：当 name_raw 为假且角色有 title/nickname
  # 时视为「已带后缀」不再重复加——EX 的 CharacterView.name/1 已拼好
  # 「名字（ID）」形态，View 只处理 [Id] 判定，此处返回裸名+raw 标记由 View 组装。
  defp display_name(character, _spec), do: character.name

  # ---- 附属 helpers ----

  defp normalize_arg(arg) when is_binary(arg) do
    if arg in ["", " "], do: "...", else: arg
  end

  defp normalize_arg(_), do: "..."

  # LPC is_chatter()：EX 无 chatter 克隆对象体系，该守卫在 player 上恒假。
  # 按 look2 先例保留守卫形状（恒假），不引入新实体。
  defp chatter?(_character), do: false

  # LPC: is_player && !wizardp → query("registered")。
  # EX: env[:registered] 或 attributes["registered"]（SetupController 写入）。
  defp registered?(character) do
    env = (character.meta && Map.get(character.meta, :env)) || %{}
    attrs = Map.get(character, :attributes) || %{}

    Map.get(env, :registered) == true or Map.get(env, "registered") == true or
      Map.get(attrs, "registered") == true or Map.get(attrs, :registered) == true
  end

  defp ban_say?(character) do
    env = (character.meta && Map.get(character.meta, :env)) || %{}

    case Map.get(env, "ban_say") || Map.get(env, :ban_say) do
      true ->
        until = Map.get(env, "ban_say_until", 0) || 0
        until == 0 or until > :os.system_time(:second)

      _ ->
        false
    end
  end

  defp tuned_channels(character) do
    case character.meta && Map.get(character.meta, :channels) do
      list when is_list(list) -> Enum.map(list, &to_string/1)
      _ -> []
    end
  end

  defp league_name(character) do
    meta = character.meta

    case meta && Map.get(meta, :league) do
      %{league_name: name} when is_binary(name) -> name
      %{"league_name" => name} when is_binary(name) -> name
      _ -> nil
    end
  end

  # LPC 动态前缀拼装（channeld.c:339-396）：only 分支**覆盖** msg_speak/msg_emote
  # 全模板，注册表里的「【本帮话语】/【同门话语】」只是从未生效的样板：
  # - party/family：模板 = 「【」+ (3 字节名拆空格) + 「】%s：%s\n」。LPC strlen
  #   是字节数（中文 3 字 = 9 字节不触发），EX 按 grapheme == 3 拆（见下注）。
  # - league：2/3/4/5 的括号格式拼在模板头，>5 时 LPC 不进任何 case（模板头
  #   保持注册表「【同盟交谈】」——EX 对 >5 返回「【#{name}】」近似，见下）。
  defp group_prefix(spec, group_name) do
    case spec.only do
      "league" -> league_bracket(group_name)
      _ -> "【" <> spaced_name(group_name) <> "】"
    end
  end

  defp spaced_name(name) do
    if grapheme_len(name) == 3 do
      name
      |> String.graphemes()
      |> Enum.join(" ")
    else
      name
    end
  end

  defp league_bracket(name) do
    chars = String.graphemes(name)

    case length(chars) do
      2 -> "【 #{Enum.at(chars, 0)}  #{Enum.at(chars, 1)} 】"
      3 -> "【 #{name} 】"
      4 -> "【#{name}】"
      5 -> "【#{Enum.join(Enum.take(chars, 4))}】"
      _ -> "【#{name}】"
    end
  end

  defp grapheme_len(name), do: name |> String.graphemes() |> length()

  # ---- vitals 读写（jing/neili 扣费；照 Damage 的 put_character 惯例） ----

  defp vitals_jing(character), do: vitals_get(character, :jing)
  defp vitals_neili(character), do: vitals_get(character, :neili)

  defp vitals_get(character, key) do
    vitals = character.meta && Map.get(character.meta, :vitals)
    (vitals && Map.get(vitals, key)) || 0
  end

  defp put_jing(conn, jing) do
    put_vitals(conn, :jing, jing)
  end

  defp put_neili(conn, neili) do
    put_vitals(conn, :neili, neili)
  end

  defp put_vitals(conn, key, value) do
    # 以 current 为源：管道中多次 put_character 必须层层叠加，
    # 以 conn.character（旧快照）为源会把先前扣费/自动 tune 覆盖（本文件血泪教训）
    character = current(conn)
    meta = character.meta
    vitals = (meta && Map.get(meta, :vitals)) || %Kantele.Character.Vitals{}

    new_meta = %{meta | vitals: Map.put(vitals, key, value)}
    put_character(conn, %{character | meta: new_meta})
  end

  # 管道内「当前角色」：put_character 只写 private.update_character 不改
  # conn.character，后续 step 必须读 update_character 否则相互覆盖。
  defp current(conn), do: conn.private.update_character || conn.character

  # ---- 输出 ----

  defp reject(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
    |> assign(:prompt, false)
  end

  def publish_error(conn, _error), do: conn
end
