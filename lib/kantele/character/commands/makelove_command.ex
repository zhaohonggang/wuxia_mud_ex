defmodule Kantele.Character.MakeloveCommand do
  @moduledoc """
  私情命令：`makelove <id>`

  对应 LPC cmds/std/makelove.c。

  在安全房间（sleep_room 且非 no_sleep_room）向目标提出要求，对方以相同
  指令回应（pending/makelove 双向确认）后执行。含多层守卫：
  目标存在/活人/能说话/非自己/非忙/非战斗/非无性/非同性/年龄>=16 /
  jing>=80%/qi>=60%/男性冷却120秒/no_tell 黑白名单。

  请求阶段：设置请求方 pending/makelove，向对方发 tell（通过 makelove/request
  房间事件投递）。执行阶段（对方 pending/makelove 回指请求方）：双方删除
  pending、广播暧昧描述、进入 do_loving 禁用状态，由 Kantele.Scheduler 在
  wakeup 秒后恢复（通过 makelove/loving、makelove/over 房间事件）。

  注：房间的 sleep_room 属性查询、跨角色 tell 投递、disable/enable_player、
  装备卸除等子系统由房间/角色事件侧补齐；命令层先保留完整守卫与文案，
  并保证命令表与 LPC 一一对应。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Presence

  # ---- 守卫提示（与 LPC 文案逐句对齐）----
  @no_target "你想和谁做爱？\n"
  @not_living "看清楚了，那不是活人！\n"
  @not_speakable "你疯了？想和%s性交？\n"
  @self_love "你自己要和自己…你还是快回家自己研究吧。\n"
  @busy "你现在正忙着呢！\n"
  @fighting "边动手边做爱？你果然很有创意！\n"
  @npc_target "%s一吓，怒视着你。\n"
  @no_gender "你这人都这模样了还有兴致？真是少见。\n"
  @same_gender "同性恋么…还是自己好好研究怎么弄吧。\n"
  @underage "你还没有发育完全，就想这事？\n"
  @already_pending "你已经向别人提出要求了，可是人家还没有答应你。\n"
  @low_jing "你的精神不济，现在没有力气和人家做爱。\n"
  @low_qi "你的体力不支，现在没有力气和人家做爱。\n"
  @male_cooldown "你现在是有心无力，没法再来一次。\n"
  @no_tell "这个人不想听你罗嗦啦。\n"

  def run(conn, %{"arg" => arg}) do
    arg = String.trim(arg || "")

    cond do
      arg == "" ->
        render_text(conn, @no_target)

      true ->
        do_makelove(conn, arg)
    end
  end

  def run(conn, %{}) do
    render_text(conn, @no_target)
  end

  # ---------------------------------------------------------------------------
  # 主流程
  # ---------------------------------------------------------------------------

  defp do_makelove(conn, target_name) do
    character = conn.character
    env = Map.get(character.meta, :env, %{})
    gender = Map.get(env, "gender") || Map.get(env, :gender) || "男性"
    age = character.attributes["age"] || 0
    vitals = character.meta.vitals
    jing_pct = if vitals.max_jing > 0, do: vitals.jing * 100 / vitals.max_jing, else: 0
    qi_pct = if vitals.max_qi > 0, do: vitals.qi * 100 / vitals.max_qi, else: 0
    now = :os.system_time(:second)
    last_makelove = PlayerMeta.get_temp(character.meta, "last_makelove") || 0

    cond do
      target_name == "" ->
        render_text(conn, @no_target)

      true ->
        target = find_same_room_target(conn, target_name)

        cond do
          is_nil(target) ->
            render_text(conn, @no_target)

          not living?(target) ->
            render_text(conn, @not_living)

          not speakable?(target) ->
            render_text(conn, @not_speakable |> interpolate(target.name))

          target.id == character.id ->
            render_text(conn, @self_love)

          busy?(character) ->
            render_text(conn, @busy)

          fighting?(character) ->
            render_text(conn, @fighting)

          player_target?(target) and not wizard?(character) ->
            render_text(conn, @npc_target |> interpolate(target.name))

          gender == "无性" ->
            render_text(conn, @no_gender)

          same_gender?(gender, target) ->
            render_text(conn, @same_gender)

          age < 16 ->
            render_text(conn, @underage)

          PlayerMeta.get_temp(character.meta, "pending/makelove") != nil ->
            render_text(conn, @already_pending)

          jing_pct < 80 ->
            render_text(conn, @low_jing)

          qi_pct < 60 ->
            render_text(conn, @low_qi)

          gender == "男性" and now - last_makelove < 120 ->
            render_text(conn, @male_cooldown)

          not tell_allowed?(character, target) ->
            render_text(conn, @no_tell)

          true ->
            # 双向 pending 确认：对方已向我发出请求
            if PlayerMeta.get_temp(target.meta, "pending/makelove") == character do
              execute_makelove(conn, character, target)
            else
              request_makelove(conn, character, target)
            end
        end
    end
  end

  # ---------------------------------------------------------------------------
  # 请求阶段：设置 pending/makelove，通过事件向对方发 tell
  # ---------------------------------------------------------------------------

  defp request_makelove(conn, me, target) do
    meta = PlayerMeta.put_temp(me.meta, "pending/makelove", target)
    new_conn = put_character(conn, %{me | meta: meta})

    # 房间广播：请求方悄悄和对方说了几句话（由事件侧向对方投递 tell）
    new_conn =
      event(new_conn, "makelove/request", %{
        requester: me,
        target: target
      })

    new_conn
    |> render(CommandView, "text", %{text: ""})
    |> prompt(CommandView, "prompt", %{})
    |> assign(:prompt, false)
    |> save()
  end

  # ---------------------------------------------------------------------------
  # 执行阶段：do_makelove（双方确认后）
  # ---------------------------------------------------------------------------

  defp execute_makelove(conn, me, target) do
    # 双方删除 pending/makelove（请求方已在命令上下文；对方由事件侧处理）
    me_meta =
      me.meta
      |> PlayerMeta.delete_temp("pending/makelove")

    new_conn = put_character(conn, %{me | meta: me_meta})

    # 按性别确定 man/woman，生成三段视角文案（与 LPC $N/$n/$P/$p 替换对齐）
    {man, woman} =
      if gender_of(me) == "男性" do
        {me, target}
      else
        {target, me}
      end

    msg =
      "\n$N轻轻搂着$n，双手从$n的脸颊慢慢的抚摸下去直至胸膛，只见$p" <>
        "不由的颤动了一下，一时间意乱情迷，双手紧紧的抱住了$N，把脸深" <>
        "深的埋在$N的怀中，磨擦着$P坚实的胸口。霎时间满堂春意，锦绣亦" <>
        "添光华，两人相互缠绵，渐渐的进入了忘我的状态。\n"

    msg_man = fmt_msg(msg, man.name, woman.name, "你", "她")
    msg_woman = fmt_msg(msg, man.name, woman.name, "他", "你")
    msg_room = fmt_msg(msg, man.name, woman.name, "他", "她")

    new_conn =
      event(new_conn, "makelove/act", %{
        man: man,
        woman: woman,
        msg_man: msg_man,
        msg_woman: msg_woman,
        msg_room: msg_room
      })

    # 各自提示
    new_conn =
      render_text(new_conn, "\n你心情激荡，热血沸腾，一时不能自己……\n")
      |> prompt(CommandView, "prompt", %{})

    # do_loving：进入禁用状态，Scheduler 定时恢复（事件侧处理恢复广播）
    do_loving(new_conn, man, woman, 15 + :rand.uniform(8))
    do_loving(new_conn, woman, man, 15 + :rand.uniform(3))

    new_conn
    |> save()
  end

  # ---------------------------------------------------------------------------
  # do_loving：禁用玩家，定时恢复（通过事件；Scheduler 回调无 conn，仅记 ref）
  # ---------------------------------------------------------------------------

  defp do_loving(conn, me, _target, wakeup) do
    meta =
      me.meta
      |> PlayerMeta.put_temp("sleeped", true)
      |> PlayerMeta.put_temp("block_msg/all", true)
      |> PlayerMeta.put_temp("last_makelove", :os.system_time(:second))

    meta =
      if gender_of(me) == "男性" do
        set_vitals(meta, jing: 20, qi: 50)
      else
        meta
      end

    new_conn = put_character(conn, %{me | meta: meta})

    new_conn =
      event(new_conn, "makelove/loving", %{
        lover: me
      })

    # wakeup 秒后恢复：定时器回调里无 conn，仅通过 Presence 发事件通知恢复
    Kantele.Scheduler.schedule_once(wakeup * 1000, fn ->
      do_over(me.id)
    end)

    new_conn
    |> render(CommandView, "text", %{text: ""})
    |> prompt(CommandView, "prompt", %{})
    |> assign(:prompt, false)
    |> save()
  end

  defp do_over(player_id) do
    characters =
      try do
        Presence.characters()
      rescue
        _ -> []
      end

    case Enum.find(characters, fn c -> c.id == player_id end) do
      nil ->
        :ok

      me ->
        if PlayerMeta.get_temp(me.meta, "sleeped") do
          meta =
            me.meta
            |> PlayerMeta.delete_temp("sleeped")
            |> PlayerMeta.delete_temp("block_msg/all")
            |> PlayerMeta.delete_temp("no_get")
            |> PlayerMeta.delete_temp("no_get_from")

          if not living?(me) do
            meta = put_player_enabled(meta)
          end

          # 通过事件通知房间侧恢复并广播“清醒过来”文案（命令上下文已结束，
          # 实际文案渲染由事件侧完成；此处仅做状态清理 + 事件通知）
          event_conn = build_event_conn(me)

          event_conn =
            event(event_conn, "makelove/over", %{
              lover: me
            })

          save(event_conn)
        end
    end
  end

  # ---------------------------------------------------------------------------
  # 辅助
  # ---------------------------------------------------------------------------

  defp find_same_room_target(conn, name) do
    key = String.downcase(name)
    character = conn.character

    characters =
      try do
        Presence.characters()
      rescue
        _ -> []
      end

    Enum.find(characters, fn c ->
      c.room_id == character.room_id and
        (Kantele.Character.matches?(c, key) or
           String.downcase(to_string(c.name)) == key)
    end)
  end

  defp living?(%{meta: meta}) do
    combat = Map.get(meta, :combat)
    combat == nil or not combat.dead
  end

  defp speakable?(target) do
    env = Map.get(target.meta, :env, %{})

    Map.get(env, "can_speak") != false and
      Map.get(env, "not_living") != true
  end

  defp same_gender?(gender, target) do
    target_gender =
      Map.get(target.meta.env, "gender") ||
        Map.get(target.meta.env, :gender) ||
        "男性"

    gender == target_gender
  end

  defp busy?(character), do: PlayerMeta.get_temp(character.meta, "busy") != nil

  defp fighting?(character) do
    combat = Map.get(character.meta, :combat)
    combat != nil and combat.enemies != []
  end

  defp player_target?(target), do: not is_nil(target.brain)

  defp wizard?(%{meta: meta}) do
    Map.get(meta.attributes, "wiz_level", 0) >= 1
  end

  defp gender_of(%{meta: meta}) do
    env = Map.get(meta, :env, %{})
    Map.get(env, "gender") || Map.get(env, :gender) || "男性"
  end

  defp tell_allowed?(sender, target) do
    sender_id = to_string(sender.id)
    no_tell = Map.get(target.meta.env, "no_tell")

    cond do
      no_tell == "all" or no_tell == "ALL" ->
        is_sub?(sender_id, Map.get(target.meta.env, "can_tell"))

      is_list(no_tell) and Enum.member?(no_tell, sender_id) ->
        is_sub?(sender_id, Map.get(target.meta.env, "can_tell"))

      true ->
        true
    end
  end

  defp is_sub?(_id, nil), do: false
  defp is_sub?(id, list) when is_list(list), do: Enum.member?(list, id)
  defp is_sub?(_id, _other), do: false

  defp fmt_msg(msg, man_name, woman_name, man_pronoun, woman_pronoun) do
    msg
    |> replace("$N", man_name)
    |> replace("$n", woman_name)
    |> replace("$P", man_pronoun)
    |> replace("$p", woman_pronoun)
  end

  defp replace(s, old, new), do: String.replace(s, old, new)

  defp interpolate(text, name), do: String.replace(text, "%s", name)

  defp render_text(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp save(conn) do
    Kantele.Character.Records.save(conn.private.update_character || conn.character)
    conn
  end

  # 命令上下文已结束，do_over 无 conn；此处构造一个最小 conn 供 event 使用
  defp build_event_conn(%{pid: pid} = character) do
    %Kalevala.Character{
      id: character.id,
      name: character.name,
      pid: pid,
      room_id: character.room_id,
      attributes: character.attributes,
      meta: character.meta
    }
  end

  defp put_player_enabled(meta), do: meta

  defp set_vitals(meta, opts) do
    vitals = meta.vitals

    new_vitals =
      vitals
      |> Map.put(:jing, Map.fetch(opts, :jing, vitals.jing))
      |> Map.put(:qi, Map.fetch(opts, :qi, vitals.qi))

    %{meta | vitals: new_vitals}
  end
end
