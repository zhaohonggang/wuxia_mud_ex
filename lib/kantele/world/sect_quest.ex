defmodule Kantele.World.SectQuest do
  @moduledoc """
  师门任务接受派发与查看（阶段 B）—— 完整移植 LPC `adm/daemons/questd.c:474-799`
  的 `ask_quest(me, who)` 与 `cmds/usr/quest.c:55-83` 的师门任务状态段。

  ## 门序（与 LPC `questd.c:474-598` 逐条对齐）

  1. 门派门：`(!myfam and fam != "侠客盟") or (myfam and myfam != fam)`；
  2. `quest_gift` 待答门：`answer Y|N`；
  3. 已有 `quest` mapping：`freequest > 0` / `master_id` 非本师 / `kill`|`letter` 催交；
  4. NPC 重伤门：`eff_qi*2 < max_qi or qi*2 < max_qi`；
  5. 玩家 `combat_exp < 10000`；
  6. `quest/assist` 协助门；
  7. `combat_exp < 100000` → **书信分支**（`receiver.c` + `letter` + `quest/info` + `quest/type="letter"`）；
  8. `combat_exp >= 100000` → **追杀分支**（`killed.c` / `killed_super.c` 动态目标 + `quest/*` 全字段）。

  ## 与阶段 A `QuestTargetNPC` 的分工

  本模块只做**纯函数**状态推演：判门、算文案、生成 `quest/*` 字段与
  `spawn_opts`；调用方（`QuestCommand`）拿到 `:ok` 后执行
  `QuestTargetNPC.spawn/1` 并把 `quest/*` 写入玩家 `meta.env`（`TreeMap`），
  成功后 `rideto npc` 即可消费 `quest/id` 定位目标。

  `quest/limit` 用 LPC `ONE_DAY = 86400 / DATE_SCALE(60) = 1440` 秒，
  `chinese_monthday` 复用 `Kantele.World.GameTime.Calendar` + `ChineseNumber`。
  """

  alias Kantele.Util.ChineseNumber
  alias Kantele.Util.TreeMap
  alias Kantele.World.GameTime.Calendar
  alias Kantele.World.QuestTargetNPC

  @one_day 1440
  @max_quest_level 3

  # LPC questd.c:557-559 书信分支的落位地点集合
  @letter_places [
    "大理一带",
    "关外",
    "星宿海",
    "天山",
    "终南山",
    "西域",
    "凌霄城附近",
    "五毒教附近"
  ]

  @doc "LPC `ONE_DAY = 86400 / DATE_SCALE(60)` = 1440 秒。"
  def one_day, do: @one_day

  @doc """
  LPC `adm/daemons/questd.c:786-787` 任务截止 Unix 秒：
  `(now / ONE_DAY + (place == "西域" ? 3 : 2)) * ONE_DAY - 1`。
  """
  def quest_limit(now, place) do
    days = if place == "西域", do: 3, else: 2
    (div(now, @one_day) + days) * @one_day - 1
  end

  @doc "LPC `chinesed.c:204-211 chinese_monthday`：`<中文月>月<中文日>日`。"
  def chinese_monthday(real_now) do
    %{month: month, day: day} = Calendar.localtime(real_now)
    "#{ChineseNumber.to_chinese(month)}月#{ChineseNumber.to_chinese(day)}日"
  end

  @doc """
  LPC `cmds/usr/quest.c:55-83` 裸 `quest` 的「= 师门任务 =」段。
  从玩家 `meta.env[:quest]` 读 `quest/*`，没有任务时返回「你现在没有领任何任务！\\n」。
  """
  def status(player, _opts \\ []) do
    env = env(player)
    quest_count = TreeMap.query(env, [:quest_count]) || 0

    header =
      if is_integer(quest_count) and quest_count > 0 do
        "\n= 师门任务 =\n师长交给你的任务，你已经连续完成了 #{quest_count} 个。\n"
      else
        "\n= 师门任务 =\n"
      end

    body =
      case TreeMap.query(env, [:quest, :type]) do
        "kill" ->
          name = TreeMap.query(env, [:quest, :name]) || "某人"
          id = TreeMap.query(env, [:quest, :id]) || ""
          family = TreeMap.query(env, [:quest, :family]) || "师门"
          place = TreeMap.query(env, [:quest, :place]) || "附近"
          limit = TreeMap.query(env, [:quest, :limit]) || 0
          master = TreeMap.query(env, [:quest, :master_name]) || "师父"

          "#{master}吩咐你在#{chinese_monthday(limit)}之前割下#{name}(#{id})的人头，回#{family}交差。\n" <>
            "据说此人前不久曾经在#{place}出没。\n"

        "letter" ->
          name = TreeMap.query(env, [:quest, :name]) || "某人"
          id = TreeMap.query(env, [:quest, :id]) || ""
          place = TreeMap.query(env, [:quest, :place]) || "附近"
          limit = TreeMap.query(env, [:quest, :limit]) || 0
          master = TreeMap.query(env, [:quest, :master_name]) || "师父"

          "#{master}吩咐你在#{chinese_monthday(limit)}之前把信件送到#{name}(#{id})手中，取回执交差。\n" <>
            "据说此人前不久曾经在#{place}出没。\n"

        _ ->
          "你现在没有领任何任务！\n"
      end

    header <> body
  end

  @doc """
  LPC `adm/daemons/questd.c:474-799 ask_quest(me, who)`。

  `player` 为 `%Kalevala.Character{}`，`master` 为 NPC 快照 map：
  `%{id:, name:, family:, shen:, shen_type:, qi:, eff_qi:, max_qi:, busy?:, fighting?:, can_speak?:}`。
  `opts` 可注入 `now`、`rng`、`name_rng`、`placement`（书信分支）、`spawn`（测试禁用生成）。

  成功返回 `{:ok, %{type:, quest:, text:, vision:, spawn_opts:, spec:}}`；
  任一门拦截返回 `{:error, reason, text}`。
  """
  def accept(player, master, opts \\ []) do
    opts = Enum.into(opts, %{})
    now = Map.get(opts, :now) || System.system_time(:second)
    rng = Map.get(opts, :rng, &:rand.uniform/1)
    env = env(player)
    temp = (player.meta && Map.get(player.meta, :temp, %{})) || %{}
    fam = Map.get(master, :family)
    myfam = TreeMap.query(env, [:family, :family_name])
    exp = stat(player, :combat_exp)
    score = stat(player, :score)
    quest = TreeMap.query(env, [:quest])

    cond do
      # questd.c:488-494 门派门
      (is_nil(myfam) or myfam == "") and fam != "侠客盟" ->
        {:error, :not_same_family, "#{master_name(master)}瞪大眼睛看着你，道：你又不是我们#{fam || ""}的，来捣什么乱？\n"}

      not is_nil(myfam) and myfam != fam ->
        {:error, :not_same_family, "#{master_name(master)}瞪大眼睛看着你，道：你又不是我们#{fam || ""}的，来捣什么乱？\n"}

      # questd.c:496-502 quest_gift 待答门
      Map.get(temp, "quest_gift") ->
        {:error, :quest_gift_pending,
         "#{master_name(master)}对你皱眉道：我问你话呢，那东西你到底要(answer Y|N)还是不要？\n"}

      # questd.c:504-538 已有 quest mapping
      is_map(quest) and map_size(quest) > 0 ->
        existing_quest(quest, master, now)

      # questd.c:540-547 NPC 重伤门
      npc_wounded?(master) ->
        {:error, :master_wounded, "#{master_name(master)}捂着胸口，一副非常痛苦的样子，对你的话显然没有听进去。\n"}

      # questd.c:550-555 经验门
      exp < 10_000 ->
        {:error, :exp_too_low, "#{master_name(master)}叹了一口气，对$n道：就你那点水平，我实在没法给你派任务。\n"}

      # questd.c:557-564 quest/assist 协助门
      Map.get(temp, "quest/assist") ->
        {:error, :assisting, "#{master_name(master)}看了看$n，道：我听说你不是帮别人去了么？先办妥了再说吧！\n"}

      exp < 100_000 ->
        letter_branch(player, master, score, opts, rng)

      true ->
        kill_branch(player, master, exp, now, rng, opts)
    end
  end

  defp existing_quest(quest, master, now) do
    name = master_name(master)

    cond do
      (Map.get(quest, :freequest) || Map.get(quest, "freequest") || 0) > 0 ->
        {:error, :freequest,
         "#{name}说道：我这里暂时也没什么事情，你还是自己锻炼一段时间吧。\n" <>
           "你突然想到：现在江湖正值动乱，何不四处走访，也许可提高自己的经验阅历。\n"}

      (Map.get(quest, :master_id) || Map.get(quest, "master_id")) not in [
        nil,
        "",
        Map.get(master, :id)
      ] ->
        {:error, :other_master, "#{name}看了看$n，哼了一声，没有理会$n。\n"}

      true ->
        qtype = Map.get(quest, :type) || Map.get(quest, "type")
        limit = Map.get(quest, :limit) || Map.get(quest, "limit") || 0
        qname = Map.get(quest, :name) || Map.get(quest, "name") || ""

        text =
          case qtype do
            "kill" ->
              "#{name}一脸怒容对$n道：我不是让你#{chinese_monthday(limit)}之前杀了#{qname}吗？" <>
                "现在是#{chinese_monthday(now)}，那家伙的人头呢？\n"

            "letter" ->
              "#{name}一脸怒容对$n道：我不是让你#{chinese_monthday(limit)}之前把信送到#{qname}那里吗？" <>
                "现在是#{chinese_monthday(now)}，他的回执呢？\n"

            _ ->
              ""
          end

        {:error, :quest_exists, text}
    end
  end

  # LPC questd.c:566-601：exp < 100000 书信任务（receiver.c + letter）
  defp letter_branch(player, master, score, opts, rng) do
    if score < 20 do
      {:error, :score_too_low, "#{master_name(master)}摇摇头，对$n道：可惜你的江湖阅历太差，不然我还可以让你帮我送封信。\n"}
    else
      placement =
        Map.get(opts, :placement) ||
          case QuestTargetNPC.place_npc(
                 allowed_places: @letter_places,
                 not_place: Map.get(opts, :not_place, []),
                 rng: rng
               ) do
            {:ok, p} -> p
            :error -> :error
          end

      case placement do
        :error ->
          {:error, :no_placement, ""}

        %{place: place, room_id: room_id} ->
          # LPC receiver.c 随机姓名；书信任务目标也登记到 QuestTarget 供 rideto npc 追踪
          name_rng = Map.get(opts, :name_rng, &:rand.uniform/1)

          receiver_name =
            Map.get(opts, :name) || elem(Kantele.NameGenerator.random_name("男性", name_rng), 0)

          target_id =
            "quest_receiver_" <> Base.encode16(:crypto.strong_rand_bytes(6), case: :lower)

          now = Map.get(opts, :now) || System.system_time(:second)
          limit = quest_limit(now, place)

          quest = %{
            family: Map.get(master, :family),
            master_name: master_name(master),
            master_id: Map.get(master, :id),
            name: receiver_name,
            id: target_id,
            type: "letter",
            level: 0,
            place: place,
            time: now,
            limit: limit,
            info: "letter_for_" <> target_id
          }

          text =
            "#{master_name(master)}对$n道：这封信你帮我交到#{receiver_name}手中，" <>
              "他现在应该在#{place}，然后把回执带回来给我！\n"

          spawn_opts = %{
            id: target_id,
            name: receiver_name,
            room_id: room_id,
            place: place,
            quester: player.id,
            combat_exp: Map.get(opts, :combat_exp, stat(player, :combat_exp)),
            now: now,
            rng: rng,
            name_rng: name_rng
          }

          {:ok,
           %{
             type: "letter",
             quest: quest,
             text: text,
             vision: text,
             spawn_opts: spawn_opts,
             spec: nil
           }}
      end
    end
  end

  # LPC questd.c:615-799：exp >= 100000 追杀任务（killed.c / killed_super.c）
  defp kill_branch(player, master, exp, now, rng, opts) do
    fam = Map.get(master, :family)

    cond do
      # questd.c:618-625 本门外出历练门
      not is_nil(fam) and TreeMap.query(env(player), [:out_family]) in [nil, false, 0] ->
        {:error, :need_lilian,
         "#{master_name(master)}摆摆手，对$n道：我现在这里倒是有一些事情，" <>
           "不过待你外出历练段时间后再说吧！\n"}

      # questd.c:627-633 score < 100 门
      stat(player, :score) < 100 ->
        {:error, :score_too_low,
         "#{master_name(master)}叹了一口气，对$n道：你还是在江湖上多历练历练，增进些阅历再说吧！\n" <>
           "看来还是先加强自己的江湖阅历才行。\n"}

      # questd.c:635-649 正邪冲突门
      player_bad?(player) and master_good?(master) ->
        {:error, :alignment_conflict, "#{master_name(master)}大怒道：岂有此理！你居然已经误入歧途，还敢来见我！\n"}

      player_good?(player) and master_bad?(master) ->
        {:error, :alignment_conflict, "#{master_name(master)}大怒道：岂有此理！才几天不见，你居然也学起假仁假义来了，快给我滚！\n"}

      true ->
        dispatch_kill(player, master, exp, now, rng, opts)
    end
  end

  defp dispatch_kill(player, master, exp, now, rng, opts) do
    env = env(player)
    temp = (player.meta && Map.get(player.meta, :temp, %{})) || %{}
    reborn = TreeMap.query(env, [:reborn, :count]) || 0
    next_level = Map.get(temp, "quest/next_level") || 0

    base_level = if next_level < 0 or next_level > @max_quest_level, do: 0, else: next_level
    level = base_level + reborn

    shen_align =
      cond do
        master_good?(master) -> :good
        master_bad?(master) -> :bad
        true -> :neutral
      end

    spawn_opts = %{
      quester: player.id,
      combat_exp: exp,
      level: level,
      reborn: reborn,
      shen_align: shen_align,
      now: now,
      rng: rng,
      name_rng: Map.get(opts, :name_rng, &:rand.uniform/1)
    }

    case Map.get(opts, :placement) || spawn_placement_only(spawn_opts) do
      :error ->
        {:error, :no_placement, ""}

      %{room_id: _room_id} = placement ->
        build_kill_result(player, master, exp, now, rng, opts, level, placement, shen_align)
    end
  end

  defp build_kill_result(player, master, exp, now, rng, opts, level, placement, shen_align) do
    name_rng = Map.get(opts, :name_rng, &:rand.uniform/1)

    spawn_opts =
      Map.merge(
        %{
          quester: player.id,
          combat_exp: exp,
          level: level,
          reborn: TreeMap.query(env(player), [:reborn, :count]) || 0,
          shen_align: shen_align,
          now: now,
          rng: rng,
          name_rng: name_rng,
          placement: placement
        },
        Map.take(opts, [:name, :rng, :name_rng])
      )

    spec =
      if Map.get(opts, :spawn) == false do
        QuestTargetNPC.build_spec(spawn_opts)
      else
        nil
      end

    spec = spec || QuestTargetNPC.build_spec(spawn_opts)

    case spec do
      :error ->
        {:error, :no_placement, ""}

      %{id: target_id, name: target_name, place: place, room_id: room_id} = spec ->
        gender = if spec.gender == "女性", do: "她", else: "他"
        limit = quest_limit(now, place)
        master_fam = Map.get(master, :family)
        master_id = Map.get(master, :id)
        master = master_name(master)

        quest = %{
          family: master_fam,
          master_name: master,
          master_id: master_id,
          name: target_name,
          id: target_id,
          type: "kill",
          level: level,
          place: place,
          time: now,
          limit: limit
        }

        # questd.c:682-713 正/邪/中立对白（tell_object，仅玩家可见）
        tell =
          case shen_align do
            :good ->
              if master_fam == "少林派" do
                "#{master}对你道：虽然我们出家人以慈悲为怀，但是对于大凶大恶之徒也不能放过。\n" <>
                  "最近#{target_name}在#{place}作恶多端，你去把#{gender}除了，提头来见。\n"
              else
                "#{master}对你道：#{target_name}这个败类打家劫舍，无恶不作，听说#{gender}" <>
                  "最近在#{place}，你去除掉#{gender}，提头来见我！\n"
              end

            :bad ->
              "#{master}对你道：#{target_name}这个所谓大侠屡次和我派作对，听说#{gender}" <>
                "最近在#{place}，你去宰了#{gender}，提头来见！\n"

            _ ->
              "#{master}对你说道：我早就看#{target_name}不顺眼，听说#{gender}最近在#{place}，" <>
                "你去做了#{gender}，带#{gender}的人头来交差！\n"
          end

        # questd.c:682 旁人 vision
        whisper = "#{master}小声的对$n吩咐着什么，$n一边听，一边不住的点头。\n"

        # questd.c:715-736 等级附加对白
        level_text =
          case level do
            0 ->
              "#{master}顿了顿，又对$n道：这个事情容易办得很，你要是还办不成那可不象话。\n"

            1 ->
              ""

            2 ->
              "#{master}看了看$n又道：这个事情很是有些难办，你要是不行我就另找人吧。\n"

            _ ->
              "#{master}叹了口气，郑重的对$n道：这次任务凶险得紧，你不要勉强自己，不行就算了。\n"
          end

        # questd.c:738-768 逃逸重定位（level > 0 && random(10) == 1）
        {flee_text, flee_placement} =
          if level > 0 and rng.(10) == 1 do
            flee_msg =
              case rng.(3) do
                1 -> "听说$N听到了江湖上有人追杀的风声，已经躲到PLACE去了。"
                2 -> "有人说$N就在咱们这地界呢，但是也有人说在PLACE，不知道是真是假。"
                _ -> "不知道……哦？好像听人说过是在PLACE。"
              end

            new_placement =
              Map.get(opts, :flee_placement) ||
                case QuestTargetNPC.place_npc(
                       allowed_places: QuestTargetNPC.allowed_places(exp),
                       rng: rng
                     ) do
                  {:ok, p} -> p
                  :error -> placement
                end

            {
              ("\n话音刚落，突然一人匆忙赶了过来，喊道：不好了，不好了。听说那个叫" <>
                 "#{target_name}的家伙在#{place}失踪了，现在也不知道去了哪里。\n\n" <>
                 "#{master}呆了半晌，这才对$n叹道：这事麻烦了，看来只有靠你自己努力了。\n" <>
                 String.replace(flee_msg, "$N", target_name))
              |> String.replace("PLACE", new_placement.place),
              new_placement
            }
          else
            {"", nil}
          end

        final_place = if flee_placement, do: flee_placement.place, else: place
        final_room = if flee_placement, do: flee_placement.room_id, else: room_id
        quest = %{quest | place: final_place, limit: quest_limit(now, final_place)}

        # questd.c:789 截止日期提示
        deadline = "#{master}在你耳边悄声说道：你务必要在#{chinese_monthday(quest.limit)}之前完成！\n"

        text = tell <> level_text <> flee_text <> deadline

        {:ok,
         %{
           type: "kill",
           quest: quest,
           text: text,
           vision: whisper <> level_text <> flee_text,
           spawn_opts:
             Map.put(spawn_opts, :placement, %{place: final_place, room_id: final_room}),
           spec: spec
         }}
    end
  end

  # 供纯函数测试/调用方只取落点（不启动角色进程）
  @doc "只推演落点（不启动角色进程），对应 `NPC_D->place_npc` 的 `combat_exp` 分档。"
  def spawn_placement_only(opts) do
    exp = Map.get(opts, :combat_exp, 0) || 0
    rng = Map.get(opts, :rng, &:rand.uniform/1)

    case QuestTargetNPC.place_npc(allowed_places: QuestTargetNPC.allowed_places(exp), rng: rng) do
      {:ok, p} -> p
      :error -> :error
    end
  end

  # ==================== 阶段 C：交付 / 取消 / 过期生命周期 ====================

  @doc """
  LPC `killed.c:505-510 die()`：`qob->set("quest/notice", "die")`。
  仅当玩家 `quest/id == target_id` 时打标，返回更新后的玩家；否则原样返回。
  """
  def on_target_killed(player, target_id) when is_binary(target_id) do
    env = env(player)

    if TreeMap.query(env, [:quest, :id]) == target_id do
      env = TreeMap.set(env, [:quest, :notice], "die")
      %{player | meta: %{player.meta | env: env}}
    else
      player
    end
  end

  def on_target_killed(player, _), do: player

  @doc """
  LPC `adm/daemons/questd.c:803-1270 accept_object` + `killed.c:481-640 die()` 的交付结算。
  仅当 `quest/notice == "die"`（目标已击杀）且 `quest/master_id == master.id` 时交付：
  按 `quest/level` 缩放 exp/potential/weiwang/score，附加 gongxian，
  递增 `quest_count`、写 `quest/next_level`、清 `meta.env[:quest]`。

  返回 `{:ok, %{rewards:, quest_count:, next_level:, text:}}`；否则
  `{:error, reason, text}`。调用方负责发放奖励与 `QuestTargetNPC.despawn/1`。
  """
  def deliver(player, master, opts \\ []) do
    opts = Enum.into(opts, %{})
    env = env(player)
    quest = TreeMap.query(env, [:quest])
    rng = Map.get(opts, :rng, &:rand.uniform/1)

    cond do
      not is_map(quest) or map_size(quest) == 0 ->
        {:error, :no_quest, "我没给你什么任务啊？\n"}

      TreeMap.query(env, [:quest, :master_id]) != Map.get(master, :id) ->
        {:error, :other_master, "我没给你什么任务啊？\n"}

      TreeMap.query(env, [:quest, :notice]) != "die" ->
        {:error, :not_killed, "那人还没除掉呢，提头来见我！\n"}

      true ->
        level = TreeMap.query(env, [:quest, :level]) || 0
        qname = TreeMap.query(env, [:quest, :name]) || "那人"
        master_name = master_name(master)

        # LPC killed.c:573-590：基础奖励 + level 缩放
        exp = 15 + rng.(10) - 1
        pot = 9 + rng.(5) - 1
        weiwang = 8 + rng.(6) - 1
        score = 9 + rng.(6) - 1

        {exp, pot, weiwang, score} =
          case level do
            1 -> {exp, pot, weiwang, score}
            2 -> {div(exp * 3, 2), div(pot * 3, 2), div(weiwang * 3, 2), div(score * 3, 2)}
            3 -> {exp * 2, pot * 2, weiwang * 2, score * 2}
            _ -> {div(exp, 2) + 1, div(pot, 2) + 1, div(weiwang, 2) + 1, div(score, 2) + 1}
          end

        rewards = %{
          exp: exp,
          potential: pot,
          weiwang: weiwang,
          score: score,
          gongxian: 1
        }

        quest_count = (TreeMap.query(env, [:quest_count]) || 0) + 1
        # LPC questd.c：连续任务等级递增，封顶 MAX_QUEST_LEVEL
        next_level = min(level + 1, @max_quest_level)

        text =
          "#{master_name}接过人头，仔细看了看，满意的点头道：很好。\n" <>
            "你除去#{qname}，得经验 #{exp}、潜能 #{pot}、威望 #{weiwang}、阅历 #{score}、门派贡献 1。\n"

        {:ok,
         %{
           rewards: rewards,
           quest_count: quest_count,
           next_level: next_level,
           text: text
         }}
    end
  end

  @doc """
  LPC `adm/daemons/questd.c:1271-1385 cancel_quest`：校验 `quest/master_id`，
  按 `quest/notice == "die"` 区分「已击杀」与「放弃」文案，清 `meta.env[:quest]`。
  调用方负责 `QuestTargetNPC.despawn/1`。
  """
  def cancel(player, master, _opts \\ []) do
    env = env(player)
    quest = TreeMap.query(env, [:quest])

    cond do
      not is_map(quest) or map_size(quest) == 0 ->
        {:error, :no_quest, "我没给你什么任务啊？\n"}

      TreeMap.query(env, [:quest, :master_id]) != Map.get(master, :id) ->
        {:error, :other_master, "我没给你什么任务啊？\n"}

      TreeMap.query(env, [:quest, :notice]) == "die" ->
        {:ok, %{text: "#{master_name(master)}点点头，对$n道：算了，听说这人已经被杀了，你不用再辛苦了。\n"}}

      true ->
        {:ok, %{text: "#{master_name(master)}摆摆手，对$n道：你干不了就算了，让别人做吧！\n"}}
    end
  end

  @doc "检查师门任务是否过期（`quest/limit < now`）；过期返回目标 id 供注销。"
  def check_timeout(player, now) when is_integer(now) do
    env = env(player)
    limit = TreeMap.query(env, [:quest, :limit])

    if is_integer(limit) and limit < now do
      {:expired, TreeMap.query(env, [:quest, :id])}
    else
      :ok
    end
  end

  @doc "清理 `meta.env` 中的 `quest` 映射（保留其余 env 键）。"
  def clear_quest_env(player) do
    env = player.meta.env || %{}

    env =
      case Map.fetch(env, :quest) do
        {:ok, _} -> Map.delete(env, :quest)
        :error -> Map.delete(env, "quest")
      end

    %{player | meta: %{player.meta | env: env}}
  end

  defp npc_wounded?(master) do
    max_qi = Map.get(master, :max_qi, 0) || 0

    if max_qi <= 0 do
      false
    else
      (Map.get(master, :eff_qi, max_qi) || max_qi) * 2 < max_qi or
        (Map.get(master, :qi, max_qi) || max_qi) * 2 < max_qi
    end
  end

  defp master_good?(master) do
    (Map.get(master, :shen, 0) || 0) > 500 or Map.get(master, :shen_type, 0) == 1
  end

  defp master_bad?(master) do
    (Map.get(master, :shen, 0) || 0) < -500 or Map.get(master, :shen_type, 0) == -1
  end

  defp player_good?(player) do
    (stat(player, :shen) || 0) > 500 or TreeMap.query(env(player), [:shen_type]) == 1
  end

  defp player_bad?(player) do
    (stat(player, :shen) || 0) < -500 or TreeMap.query(env(player), [:shen_type]) == -1
  end

  defp master_name(master), do: Map.get(master, :name) || "某人"

  defp env(%{meta: %{env: env}}) when is_map(env), do: env
  defp env(_), do: %{}

  defp stat(player, key) do
    case Map.get(player.meta || %{}, :stats) do
      stats when is_map(stats) -> Map.get(stats, key) || 0
      _ -> 0
    end
  end
end
