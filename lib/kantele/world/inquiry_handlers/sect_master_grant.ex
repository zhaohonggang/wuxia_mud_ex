defmodule Kantele.World.InquiryHandlers.SectMasterGrant do
  @moduledoc """
  门派师父授绝招（`kind = "sect_master_grant"`），镜像 LPC
  `kungfu/class/gaibang/li.c` 的 `ask_skill1` / `ask_skill2`（黎生「五丁开山」、
  「绝命一踢」）。

  门控走 `SectMaster.inquiry_grant/3`（纯函数宿主），成功后 `Stats.learn_perform/2`
  习得绝招、扣除贡献、`Records.save/1` 落盘，并把问询键（中文绝招名）作为
  `perform_name` 渲染回给玩家。

  UCL 配置（`inquiries` 的 map 值）：

      value = {
        kind = "sect_master_grant"
        perform_id = "tongchui-zhang/kai"   # 授予的绝招 id
        skill = "tongchui-zhang"             # 必修技能（< 1 即拒）
        min_levels = { tongchui-zhang = 80, force = 90 }  # 额外技能门槛
        min_gongxian = 100                   # 贡献下限
        min_shen = 1000                      # 杀气下限
        cost_gongxian = 100                  # 授予后扣除贡献
        family = "丐帮"                      # 限门派；缺省不拦
        family_deny = "..."                  # 非本门文案（自动加敬称由 inquiry_grant 回填）
        require_master_id = true             # #852 风陵师太：仅本师亲传弟子
        master_id_deny = "..."               # 非直传弟子文案
        skill_deny = "..."                   # 必修技能未学文案
        gongxian_deny = "..."                # 贡献不足文案
        shen_deny = "..."                    # 杀气不足文案
        level_deny = { tongchui-zhang = "..." }  # 各技能单独文案
        maxed = "这招我不是已经教会你了吗？"  # 已习得文案（inquiry_grant 返回错误时使用）
        learned = "你学会了「五丁开山」。"     # 学会文案（缺省用 perform_name）
        msg_one = "$N微微点了点头……"   # LPC msg1 演示文案，向房间广播（UCL 标识符不能含数字）
        emotes = "bored"                  # LPC command("bored") / command("nod") —— NPC 动作广播
        emotes = ["nod", "heihei"]        # #1634 东方不败：多条 command() 按数组顺序广播
        npc_say = "好了，好了。"          # LPC command("say <text>") —— NPC 台词广播
        private_msg = "..."               # #1634 LPC tell_object(me, ...) —— 仅提问者可见
        no_default_msg = true             # #1634 跳过 masterd 默认演示文案广播（东方不败）
        hostile_gender = "无性"           # #1634 性别不符即 heng + kill_ob（guimai 可免）
        gender_bypass_skill = "guimai"
        hostile_emote = "哼了一声"
        gate_order = "lpc_masterd"       # 绝情谷：按 masterd.c 原顺序判门控
        level_order = [ "force", "tanqin-jifa", "kunlun-jian" ]  # 昆仑：逐条固定顺序
        requires_perform = "qiankun-jian/qian"  # 昆仑逆转乾坤的前置绝招
        improve_skills = [ "sword", "qiankun-jian", "martial-cognize" ]  # 昆仑：各 +1 级
      }

  门控顺序（严格按 `SectMaster.inquiry_grant/3`）：

  perform_id 缺失 → 已学会（maxed） → 非同门 → 必修技能 < 1 → 杀气上限 →
  贡献下限 → 杀气下限 → 技能等级 → 内力上限 → 通过。

  `gate_order = "lpc_masterd"`（绝情谷）改为 masterd.c 原顺序：
  同门 → 已学会 → 神 → 贡献 → 技能存在/等级 → 内力。

  `gate_order = "lpc_kunlun"`（昆仑内联 ask_skill*）改为：
  已学会 → 同门 → 必修技能存在 → 贡献 → 前置绝招 → `level_order` 有序门槛。
  `dex` / `max-neili` 以伪技能键出现在 `min_levels`，从而精确保留 LPC 的相对顺序。

  与 `npc_script_event.ex` 的 `perform_result/2` 同源：`stats_with_family/1` 把
  `meta.family` 门派名、`meta.family.master_id`（#852 风陵直传弟子门）和
  `meta.vitals.max_neili` 并入 stats map 后传给 `inquiry_grant`，供同门、直传弟子
  与内力门槛使用。NPC 侧 `data.npc_id` 一并进入 `npc_stats`，用于 `LPC
  query("family/master_id") != query("id")` 的精确比对。
  """

  import Kalevala.Character.Conn, only: [render: 4, prompt: 4, put_character: 2]

  alias Kantele.Character.CommandView
  alias Kantele.Character.Family
  alias Kantele.Character.LearnGate
  alias Kantele.Character.Records
  alias Kantele.Character.SpecialSkills
  alias Kantele.Character.Stats
  alias Kantele.SectMaster
  alias Kantele.World.NpcActions.{Helpers, NpcAttack}
  alias Kantele.Communication.Message

  def run(conn, config, data) when is_map(config) and is_map(data) do
    character = current(conn)

    cond do
      not is_binary(Map.get(config, "perform_id")) ->
        conn

      Map.get(data, :asker_id) != character.id ->
        conn

      true ->
        run_for(conn, character, config, data)
    end
  end

  def run(conn, _config, _data), do: conn

  defp run_for(conn, character, config, data) do
    npc_stats = %{family: Map.get(data, :npc_family), id: Map.get(data, :npc_id)}
    # #1004 LPC masterd.c:78 的 family_deny 含 `RANK_D->query_respect(who)`；
    # 拒绝路径也要拿到同一敬称，故在分派前回填，成功路径继续复用。
    data = Map.put(data, :respect_title, Helpers.respect(character))

    # #1634 东方不败 ask_skill1..5：`special_skill/guimai` 可免「无性」门，
    # 其余性别一概 `command("heng")` + `kill_ob`，不返回文本（LPC 直接 return 1）。
    if hostile_gender?(character, config) do
      hostile_attack(conn, character, config, data)
    else
      case SectMaster.inquiry_grant(stats_with_family(character), npc_stats, config) do
        {:error, msg} ->
          reply(conn, msg, data)

        {:ok, perform_id, cost} ->
          conn = broadcast_msg1(conn, config, data)
          conn = broadcast_emotes(conn, config, data)
          conn = broadcast_private_msg(conn, config, data)
          conn = broadcast_npc_say(conn, config, data)

          stats =
            character.meta.stats
            |> Stats.learn_perform(perform_id)
            |> improve_all(Map.get(config, "improve_skills") || [])
            |> deduct_gongxian(cost)

          character = %{character | meta: %{character.meta | stats: stats}}
          Records.save(character)

          perform_name = Map.get(data, :perform_name) || perform_id

          text = success_text(config, perform_name)

          conn
          |> put_character(character)
          |> render(CommandView, "text", %{text: text})
          |> prompt(CommandView, "prompt", %{})
      end
    end
  end

  # #748 LPC masterd.c:300-334 teach_pfm 成功文案：
  #   `msg2`（UCL）优先；其次 `learned`（既有 UCL 约定，等价 msg2）；
  #   lpc_masterd 且两者皆缺时按原文 `random(5)` 五句；其余走通用「你学会了「X」。」。
  defp success_text(config, perform_name) do
    cond do
      is_binary(Map.get(config, "msg2")) ->
        ensure_lf(Map.get(config, "msg2"))

      is_binary(Map.get(config, "learned")) ->
        Map.get(config, "learned")

      Map.get(config, "gate_order") == "lpc_masterd" ->
        Enum.random(SectMaster.masterd_success_variants()) <> "\n"

      true ->
        "你学会了「#{perform_name}」。\n"
    end
  end

  defp ensure_lf(text) do
    if String.ends_with?(text, "\n"), do: text, else: text <> "\n"
  end

  # ---- 与 `npc_script_event.ex perform_result/2` 同源的 stats 归一 ----

  defp stats_with_family(character) do
    base =
      case character.meta.stats do
        %Stats{} = stats -> Map.from_struct(stats)
        stats when is_map(stats) -> stats
        _ -> %{}
      end

    base
    |> put_family(character)
    |> put_master_id(character)
    |> put_beggarlvl(character)
    |> put_max_neili(character)
    |> put_marks(character)
    |> put_temp(character)
  end

  # #986 洪七公「天下无狗」LPC `query("family/beggarlvl") < 9`：从门派 map 带入
  # 袋数（无持久列时缺省 0，与 LPC 查询缺省一致）。不配置袋数的门派 stats 不变。
  defp put_beggarlvl(stats, character) do
    family = character.meta.family || %{}

    case Map.get(family, :beggarlvl) || Map.get(family, "beggarlvl") do
      lvl when is_integer(lvl) -> Map.put(stats, :beggarlvl, lvl)
      _ -> stats
    end
  end

  # #903 桃花岛九阴四招：LPC `can_learn/jiuyin-shengong/<perform>` 是 accept_object
  # 写入的 temp/mark。门控在 SectMaster 读 stats.marks，故此处必须显式带入。
  # marks 为空时不改变既有 map（老配置零影响）。
  defp put_marks(stats, character) do
    case Map.get(character.meta, :marks) do
      marks when is_map(marks) and map_size(marks) > 0 -> Map.put(stats, :marks, marks)
      _ -> stats
    end
  end

  # #1018 temp 门控：把 character.meta.temp 并入 stats map，供 inquiry_grant 的 temp_failing?/2 检查。
  defp put_temp(stats, character) do
    case Map.get(character.meta, :temp) do
      temp when is_map(temp) and map_size(temp) > 0 -> Map.put(stats, :temp, temp)
      _ -> stats
    end
  end

  defp put_family(stats, character) do
    case character.meta.family do
      family when is_map(family) and map_size(family) > 0 ->
        Map.put(stats, :family, Family.name(family))

      _ ->
        stats
    end
  end

  # #852 风陵师太 ask_skill1/2 的 `me->query("family/master_id") != query("id")`：
  # 门派名之外必须把 master_id 带给 inquiry_grant；仅有显式
  # `require_master_id = true` 的 grant 会消费它，其它配置零影响。
  defp put_master_id(stats, character) do
    family = character.meta.family || %{}

    case Map.get(family, :master_id) || Map.get(family, "master_id") do
      master_id when is_binary(master_id) -> Map.put(stats, :master_id, master_id)
      _ -> stats
    end
  end

  defp put_max_neili(stats, character) do
    case Map.get(character.meta.vitals || %{}, :max_neili) do
      neili when is_integer(neili) -> Map.put(stats, :max_neili, neili)
      _ -> stats
    end
  end

  # LPC masterd.c:214-261 `message_sort(HIY "\n" + msg1 + "\n\n" NOR, ob, who)`：
  # 私定演示文案时向房间广播；未配置时按 masterd.c:219-259 的 random(4)
  # 默认演示文案向房间广播；不在房间时静默跳过（老配置零影响）。
  defp broadcast_msg1(conn, config, data) do
    msg = Map.get(config, "msg_one") || Map.get(config, "msg1")

    cond do
      is_binary(msg) and byte_size(msg) > 0 and is_binary(Map.get(data, :npc_room_id)) ->
        Helpers.broadcast(conn, Map.get(data, :npc_room_id), render_msg1(msg, data))

      # #1634 东方不败的 `tell_object` 片段走 private_msg，不能套用 masterd 默认演示文案。
      no_default_msg?(config) ->
        conn

      is_binary(Map.get(data, :npc_room_id)) ->
        Helpers.broadcast(conn, Map.get(data, :npc_room_id), render_default_msg1(config, data))

      true ->
        conn
    end
  end

  defp no_default_msg?(config) do
    Map.get(config, "no_default_msg") in [true, "true"]
  end

  # LPC masterd.c:219-259 default 演示文案（random(4) 四分支）：
  # $N = NPC（师父），$n = 提问者（弟子），sk1 = 必修技能 ID（ex 无 e2c_dict，原样输出），
  # name = 绝招中文名（perform_name，缺省用 perform_id）。
  # 每次调用随机选一段，与 LPC `random(4)` 语义一致。
  defp render_default_msg1(config, data) do
    sk1 = Map.get(config, "skill") || ""
    name = Map.get(data, :perform_name) || Map.get(config, "perform_id") || ""

    msg =
      case :random.uniform(4) do
        1 ->
          "$N微微点了点头，伸手将$n招至身前，低声在$n耳畔讲述了半天，还不时伸手比划演示着什么，所讲全是" <>
            sk1 <> "的精微要诣。$n听后会心一笑，看来对$N的教导大有所悟。"

        2 ->
          "$N凝视了$n许久，方才微微点了点头，说道：“我给你演示一遍，可看清楚了。”$N话音刚落，随即起身而立拉开架势，慢慢的演示开" <>
            sk1 <> "的招式。$n只觉$N招式精奇，神妙非凡，实乃前所未闻，顿时大有感悟。"

        3 ->
          "$N看了看$n，颇为赞许的说道：“想不到你的" <>
            sk1 <>
            "进展如此神速，已达此般境界。不易，不易。今日我便传你这招，可记清楚了。”说完$N便将$n招至跟前，耐心讲述" <>
            name <> "的诸多精要，$n一边听一边不住的点头。"

        _ ->
          "$N哈哈一笑，对$n赞道：“不错，不错。依照你现在" <>
            sk1 <>
            "的造诣，我便传授你" <> name <> "又有何妨？”说完便只见$N从怀中摸出一本颇为古旧的小册子，指着其中一段对$n仔细讲解。$n听后沉思良久，若有所悟。"
      end

    render_msg1(msg, data)
  end

  # LPC `command("bored")` / `command("nod")`：向房间广播 NPC 动作。
  defp broadcast_emotes(conn, config, data) do
    case Map.get(config, "emotes") do
      emotes when is_list(emotes) ->
        Enum.reduce(emotes, conn, fn emote, acc -> broadcast_emote(acc, emote, data) end)

      emote ->
        broadcast_emote(conn, emote, data)
    end
  end

  defp broadcast_emote(conn, emote, data) when is_binary(emote) and byte_size(emote) > 0 do
    case {Map.get(data, :npc_room_id), Map.get(data, :npc_name)} do
      {room_id, npc_name} when is_binary(room_id) and is_binary(npc_name) ->
        Helpers.broadcast(conn, room_id, render_emote(npc_name, emote))

      _ ->
        conn
    end
  end

  defp broadcast_emote(conn, _emote, _data), do: conn

  @doc false
  # 中文（非 ASCII）动作文案直接原样拼接，不加 "ed"；ASCII 英文动词变过去时
  # （smile → waved）；感叹词（haha/hehe/lol）和 "nod" 保持原形。
  # sep 仅在 ASCII 且以字母开头时加空格，避免 "丘处机 owered。" 多出空格。
  @non_verb_emotes ~w(haha hehe lol nod nod2)

  def render_emote(npc_name, emote) when is_binary(npc_name) and is_binary(emote) do
    past =
      cond do
        emote in @non_verb_emotes -> emote
        # 非 ASCII（中文等）原样
        byte_size(emote) != String.length(emote) -> emote
        true -> to_past_tense(emote)
      end

    sep =
      if byte_size(past) == String.length(past) and Regex.match?(~r/^[A-Za-z]/, past),
        do: " ",
        else: ""

    "#{npc_name}#{sep}#{past}"
  end

  defp to_past_tense("nod"), do: "nod"

  defp to_past_tense(emote) when is_binary(emote) do
    if String.ends_with?(emote, "e") do
      emote <> "d"
    else
      emote <> "ed"
    end
  end

  @doc false
  def render_npc_say(text) when is_binary(text), do: String.replace(text, "{nl}", "\n")

  # LPC `command("say <text>")`：以 NPC 名向房间广播一句台词。
  defp broadcast_npc_say(conn, config, data) do
    case {Map.get(config, "npc_say"), Map.get(data, :npc_room_id), Map.get(data, :npc_name)} do
      {say, room_id, npc_name}
      when is_binary(say) and byte_size(say) > 0 and is_binary(room_id) and is_binary(npc_name) ->
        Helpers.say(conn, room_id, npc_name, render_npc_say(say))

      _ ->
        conn
    end
  end

  # #1634 LPC `tell_object(me, ...)`：只推给提问者，不走房间广播。
  # 与 render_msg1 同源处理 ANSI 色码 / {nl} / {respect}。
  defp broadcast_private_msg(conn, config, data) do
    case Map.get(config, "private_msg") do
      text when is_binary(text) and byte_size(text) > 0 ->
        render(conn, CommandView, "text", %{text: render_msg1(text, data)})

      _ ->
        conn
    end
  end

  # #1634 东方不败 ask_skill1..5 的「无性」门：转世特技 guimai 可免。
  # 命中后 LPC 只 `command("heng")` + `kill_ob` 并 return 1，不回文本。
  defp hostile_gender?(character, config) do
    case Map.get(config, "hostile_gender") do
      gender when is_binary(gender) and byte_size(gender) > 0 ->
        not gender_bypassed?(character, Map.get(config, "gender_bypass_skill")) and
          gender_of(character) != gender

      _ ->
        false
    end
  end

  defp gender_bypassed?(_character, nil), do: false

  defp gender_bypassed?(character, skill) when is_binary(skill) do
    SpecialSkills.owned?(character.attributes, skill) or
      SpecialSkills.owned?(character.meta || %{}, skill)
  end

  defp gender_of(character) do
    env = Map.get(character.meta || %{}, :env) || %{}

    Map.get(env, :gender) || Map.get(env, "gender") ||
      Map.get(character.meta || %{}, :gender) || "男性"
  end

  defp hostile_attack(conn, character, config, data) do
    room_id = Map.get(data, :npc_room_id)
    npc_name = Map.get(data, :npc_name) || "对方"
    emote = Map.get(config, "hostile_emote") || "哼了一声"

    conn =
      if is_binary(room_id) do
        Helpers.broadcast(conn, room_id, "#{npc_name}#{emote}。\n")
      else
        conn
      end

    npc = %{
      id: Map.get(data, :npc_id),
      pid: Map.get(data, :npc_pid),
      name: npc_name,
      room_id: room_id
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

  @doc """
  LPC `message_vision(msg1, me, this_object())` 占位符替换：`$n` = 提问者、`$N` = NPC。
  旧路径把 `$n` 原样广播（GAP #822），此处在广播前替换，保留逐字文案。

  同时处理 LPC ANSI 色码（{HIY}/{CYN}/{NOR}/{HIC}/{HIM}/{BOLD} 等）与 {respect} 敬称：
  - {HIY}/{CYN}/... → 实际 ANSI 转义序列（经 Kantele.Communication.Message.color_class/1）
  - {respect} → data[:respect_title]（由 run_for 中 Helpers.respect/1 回填）

  同时支持转换器归一化占位 `{npc}`（= NPC）与 `{name}`（= 提问者）——`data/world/*.ucl`
  的房间级文件不允许出现裸 `$n`/`$N`（见 `scripts/validate_ucl.py` 的 Chars 校验），
  故 2026-11-22 起 manually-authored 的 msg_one 一律写 `{npc}`/`{name}`，与
  `clone_lib.ucl` 的逐字归档（object_only，豁免）并存。

  此外还处理两类换行：
  - 字面 `\n`（UCL 字符串中的反斜杠+n）→ 真实换行；
  - `{nl}` → 真实换行（LPC `\n` 的统一归一化占位，见 `#926`）。
  """
  def render_msg1(msg, data) when is_binary(msg) and is_map(data) do
    respect_title = Map.get(data, :respect_title) || Helpers.respect(nil)

    msg
    |> replace_ansi_colors()
    |> String.replace("{respect}", respect_title)
    |> String.replace("$n", to_string(Map.get(data, :asker_name) || ""))
    |> String.replace("$N", to_string(Map.get(data, :npc_name) || ""))
    |> String.replace("{npc}", to_string(Map.get(data, :npc_name) || ""))
    |> String.replace("{name}", to_string(Map.get(data, :asker_name) || ""))
    # LPC 字面 `\n` 与 UCL 归一化占位 `{nl}` 都应落地为真实换行；
    # 置于占位替换之后，避免玩家/NPC 名中若含 `\n` 被误转。
    |> String.replace("\\n", "\n")
    |> String.replace("{nl}", "\n")
  end

  # 将 UCL 文案中的 {COLORNAME} 令牌替换为实际 ANSI 转义序列。
  # 与 MessageSort.replace_ansi_colors/1 同源，保持两处行为一致。
  defp replace_ansi_colors(text) when is_binary(text) do
    Enum.reduce(
      [
        {"{HIY}", "HIY"},
        {"{HIC}", "HIC"},
        {"{HIR}", "HIR"},
        {"{HIB}", "HIB"},
        {"{HIW}", "HIW"},
        {"{BOLD}", "BOLD"},
        {"{CYN}", "CYN"},
        {"{RED}", "RED"},
        {"{GRN}", "GRN"},
        {"{BLU}", "BLU"},
        {"{YEL}", "YEL"},
        {"{MAG}", "MAG"},
        {"{NOR}", "NOR"}
      ],
      text,
      fn {token, color_name}, acc ->
        case Message.color_class(color_name) do
          {pre, _post} ->
            String.replace(acc, token, pre)

          nil ->
            acc
        end
      end
    )
  end

  # ---- 消息渲染 ----

  # #1004 拒绝文案里的 `{respect}` 与 render_msg1 同源：只替换该占位，
  # 不动既有 deny 文案中的字面 `\n`/`%respect%` 等老约定（零回归）。
  defp reply(conn, text, data) when is_binary(text) do
    respect_title = Map.get(data, :respect_title) || Helpers.respect(nil)
    rendered = String.replace(text, "{respect}", respect_title)

    conn
    |> render(CommandView, "text", %{
      text: if(String.ends_with?(rendered, "\n"), do: rendered, else: rendered <> "\n")
    })
    |> prompt(CommandView, "prompt", %{})
  end

  defp reply(conn, _text, _data), do: conn

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character

  # ---- 门控细节（与 inquiry_grant 保持同源，供测试/扩展使用）----

  # 昆仑 LPC 每招成功后 `improve_skill(...,1500000)`：在本引擎中每次调用 = +1 级，
  # 并扣除 `LearnGate.learn_cost()/0` 点潜能（默认 2 点）。潜能不足时跳过该技能，
  # 既有配置中 `improve_skills` 为空数组时零影响。
  #
  # 重复调用语义：`improve_skills` 数组中重复出现的同一技能会被逐次提升，
  # 每次 +1 级并各自扣潜能，与 LPC `me->improve_skill(skill, 1500000)` 逐条调用一致。
  defp improve_all(stats, skills) when is_list(skills) do
    Enum.reduce(skills, stats, fn skill, acc ->
      case skill do
        name when is_binary(name) and byte_size(name) > 0 ->
          if Stats.available_potential(acc) >= LearnGate.learn_cost() do
            case LearnGate.improve_skill(acc, name) do
              {new_stats, true} ->
                Stats.spend_potential(new_stats, LearnGate.learn_cost())

              {_stats, false} ->
                # 提升失败（经验门/互斥等），保持不变，不扣潜能
                acc
            end
          else
            # 潜能不足，跳过该技能
            acc
          end

        _ ->
          acc
      end
    end)
  end

  defp improve_all(stats, _skills), do: stats

  defp deduct_gongxian(%Stats{} = stats, cost) when is_integer(cost) and cost > 0 do
    %{stats | gongxian: max((stats.gongxian || 0) - cost, 0)}
  end

  # #940 欧阳锋 ask_skill3 原文是 `me->add("gongxian",1000)`（增加而非扣除）。
  # 不改写 LPC 笔误；UCL 以负 cost_gongxian 表达，仅在显式负值时走此分支。
  defp deduct_gongxian(%Stats{} = stats, cost) when is_integer(cost) and cost < 0 do
    %{stats | gongxian: (stats.gongxian || 0) - cost}
  end

  defp deduct_gongxian(stats, _cost), do: stats
end
