defmodule Kantele.World.LandscapeEvent do
  @moduledoc """
  景观事件纯函数层（对应 LPC `adm/daemons/eventd.c` + `adm/daemons/event/*.c`）。

  本模块只做时间键换算、事件登记与触发结果计算，不碰进程/IO，便于定向测试。
  调度与副作用投递由 `Kantele.World.LandscapeEventDaemon` 负责；玩家侧写入由
  `Kantele.Character.LandscapeRewardEvent` 在角色进程中完成。

  ## 时间键

  LPC `localtime.h` 的 `LT_MON` 是 C `localtime` 的 0–11；而 EX
  `GameTime.Calendar.localtime/1` 的 `month` 是 1–12。所有换算都先转成 LPC
  形态再计算，且**不归一化月份/日期溢出**，保留 LPC 的数值键跨年语义。

  `at_after(now, {year, month, day, hour})`：负数=绝对值（取相反数），
  非负数=相对当前字段相加，与 LPC `eventd.c:118-139` 完全一致。

  ## `improve_skill` 语义

  LPC `improve_skill(skill, N)` 的 N 是技能经验点，单次调用最多 +1 级
  （`feature/skill.c:287-343`）。本模块只输出 `{:lpc_improve_skill, skill}`
  意图，由玩家进程用 `LearnGate.improve_skill/2` 先过 can_improve 门再 +1。
  """

  @hir "\e[1;31m"
  @hig "\e[1;32m"
  @hiy "\e[1;33m"
  @hic "\e[1;36m"
  @hiw "\e[1;37m"
  @him "\e[1;35m"
  @red "\e[31m"
  @wht "\e[37m"
  @nor "\e[0m"

  @type schedule :: %{
          event: atom(),
          at: {integer(), integer(), integer(), integer()},
          para: term()
        }

  # STATUS_* 对应 qiantang.c 的宏。
  @status_prompt 1
  @status_start 2
  @status_end 3

  @doc "LPC EVENT_DIR 下五个事件脚本（顺序与 get_dir 排序无关，固定即可）"
  def event_names, do: [:emei, :huanggs, :qiantang, :tianchi, :wuliang]

  @doc "事件对应的 EX 房间 ID（已逐一核对 data/world/*.ucl）"
  def room_id(:emei), do: "emei:jinding"
  def room_id(:huanggs), do: "dali:huanggs"
  def room_id(:qiantang), do: "hangzhou:qiantang"
  def room_id(:tianchi), do: "guanwai:tianchi1"
  def room_id(:wuliang), do: "wanjiegu:wlhoushan"
  def room_id(_), do: nil

  @doc "把 EX 的 1-based month 本地时间转成 LPC 的 0-based month 形态"
  def to_lpc_localtime(%{year: year, month: month, day: day, hour: hour})
      when is_integer(month) and month >= 1,
      do: %{year: year, month: month - 1, day: day, hour: hour}

  def to_lpc_localtime(%{year: year, month: month, day: day, hour: hour}),
    do: %{year: year, month: month, day: day, hour: hour}

  @doc "LPC `eventd.c:53-56` 的 tnow"
  def current_time_key(%{year: year, month: month, day: day, hour: hour}),
    do: time_key({year, month, day, hour})

  @doc "事件键：year*1000000 + month*10000 + day*100 + hour"
  def time_key({year, month, day, hour}),
    do: year * 1_000_000 + month * 10_000 + day * 100 + hour

  @doc """
  LPC `at_after/5`：负数参数为绝对值，非负数相对当前时间相加。

  不做进位/归一化，与 LPC 原样一致（跨年靠数值键比较自然触发）。
  """
  def at_after(%{year: year, month: month, day: day, hour: hour}, {ay, am, ad, ah}) do
    {
      absolute_or_add(ay, year),
      absolute_or_add(am, month),
      absolute_or_add(ad, day),
      absolute_or_add(ah, hour)
    }
  end

  defp absolute_or_add(value, _base) when value < 0, do: -value
  defp absolute_or_add(value, base), do: base + value

  @doc "事件首次登记（对应五个脚本的 `create_event/0`）"
  def create_event(:emei, now), do: schedule(:emei, now, {0, 0, 1, -5}, nil)
  def create_event(:huanggs, now), do: schedule(:huanggs, now, {0, 0, 1, -5}, nil)

  def create_event(:qiantang, now),
    do: schedule(:qiantang, now, {1, -7, -17, -12}, @status_prompt)

  def create_event(:tianchi, now), do: schedule(:tianchi, now, {0, 0, 1, -1}, nil)
  def create_event(:wuliang, now), do: schedule(:wuliang, now, {0, 0, -15, -23}, nil)

  def create_event(name, _now),
    do: raise(ArgumentError, "unknown landscape event: #{inspect(name)}")

  @doc "触发后重新登记（qiantang 由状态机决定 para，其余事件回到 create_event）"
  def next_schedule(:qiantang, @status_prompt, now),
    do: schedule(:qiantang, now, {0, 0, 1, -18}, @status_start)

  def next_schedule(:qiantang, @status_start, now),
    do: schedule(:qiantang, now, {0, 0, 0, 1}, @status_end)

  def next_schedule(:qiantang, @status_end, now), do: create_event(:qiantang, now)
  def next_schedule(name, _para, now), do: create_event(name, now)

  @doc "显式按上一状态计算下一次登记（与 `next_schedule/3` 同义）"
  def create_event_for(name, now, para), do: next_schedule(name, para, now)

  defp schedule(event, now, offset, para),
    do: %{event: event, at: at_after(now, offset), para: para}

  @doc """
  计算一次触发的全部动作与下一次登记。

  `opts`：
    - `:targets` 房间内候选玩家（守护进程已按 playerp/living 过滤）；
    - `rng`: `(max -> 0..max-1)`，默认 `:rand.uniform(max)-1`。

  返回 `%{actions: [...], next: schedule}`。action 形态：
  - `{:channel, channel, text}`
  - `{:player, target, %{text:, private_texts:, effects:}}`
  """
  def trigger(name, para, now, opts \\ []) do
    targets = Keyword.get(opts, :targets, [])
    rng = Keyword.get(opts, :rng, &__MODULE__.default_rng/1)

    {actions, para} =
      case name do
        :emei -> trigger_emei(targets, rng)
        :huanggs -> trigger_huanggs(targets, rng)
        :qiantang -> trigger_qiantang(para, targets, now, rng)
        :tianchi -> trigger_tianchi(targets, rng)
        :wuliang -> trigger_wuliang(targets, rng)
      end

    %{actions: actions, next: next_schedule(name, para, now)}
  end

  @doc "模拟 LPC `random(max)`"
  def default_rng(max) when max > 0, do: :rand.uniform(max) - 1
  def default_rng(_), do: 0

  # ---------- 峨嵋金顶日出 ----------

  defp trigger_emei(targets, rng) do
    case rng.(365) do
      0 ->
        msg =
          @hir <>
            "只见太阳一点一点的升了起来，倏的眼前一亮，只见一道光晕出现在云际，\n" <>
            "朦朦胧胧似乎有一个人影立在当中，令人叹羡不已。\n" <>
            @nor <>
            @hig <>
            "你冥冥中仿佛得到了佛主的指示，登时有茅塞顿开的感觉。\n" <> @nor

        effects = [
          {:add_potential, 5000},
          {:set_skill_if_at_least, "buddhism", 50},
          {:set_skill_if_at_least, "mahayana", 50},
          {:set_skill_if_at_least, "lamaism", 50},
          {:record_rumor, "峨嵋佛光", query_detail("峨嵋佛光")}
        ]

        {
          player_actions(targets, msg, effects) ++
            [
              {:channel, "rumor", "听说峨嵋金顶佛光出现，令人叹为观止，赞叹不已。"}
            ],
          nil
        }

      r when r < 250 ->
        base =
          case rng.(3) do
            0 ->
              @hiy <>
                "一轮红日跃出天际，映射得层峦叠翠分外妖娆，茫茫云海，尽披红妆。\n" <> @nor

            1 ->
              @hiy <>
                "忽然间一轮红日跃了上来，天地之间登时辉煌无比，只射得你眼睛都无法睁开。\n" <> @nor

            _ ->
              @hiy <> "蓦然眼前金光四射，一轮红日冉冉升起。\n" <> @nor
          end

        msg = base <> @hig <> "你心头闪过一道灵光，似乎受到了某种启迪。\n" <> @nor

        effects = [
          {:improve_potential, 1000 + rng.(100)},
          {:record_rumor, "峨嵋日出", query_detail("峨嵋日出")}
        ]

        {player_actions(targets, msg, effects), nil}

      _ ->
        base =
          case rng.(3) do
            0 ->
              @wht <>
                "眼见太阳朦朦胧胧的就要升上来，却见一片乌云飘过，遮了个严严实实。\n" <> @nor

            1 ->
              @wht <> "你眼前越来越亮，但是雾气好重，让你什么都看不清楚。\n" <> @nor

            _ ->
              @wht <>
                "天边渐渐的发白，但是一层一层的云气将日头压得光芒一丝都看不见。\n" <> @nor
          end

        msg = base <> @hig <> "你心中连叹：“太可惜了！”\n" <> @nor
        {player_actions(targets, msg, []), nil}
    end
  end

  # ---------- 黄果树瀑流 ----------

  defp trigger_huanggs(targets, rng) do
    case rng.(365) do
      0 ->
        msg =
          @hir <>
            "只听轰隆隆声音大做，发耳欲聩，令人心神俱摇！你抬头看去，只见\n" <>
            "晨曦中黄果树瀑布笼罩着层层雾气，分外要人。水流飞泻，气势惊人！\n" <>
            @nor <>
            @hig <>
            "你望着湍急的瀑布飞练，为这世间美景惊叹不已，从中不禁领悟到了武学的道理。\n" <>
            @nor

        effects = [
          {:add_combat_exp, 5000},
          {:add_potential, 3000},
          {:record_rumor, "黄果树激流", query_detail("黄果树激流")}
        ]

        {
          player_actions(targets, msg, effects) ++
            [
              {:channel, "rumor", "听说黄果树激流澎湃，奇景非凡，无数游人叹羡不已。"}
            ],
          nil
        }

      r when r < 250 ->
        base =
          @hiy <>
            "一阵轰隆轰隆的声音传来，你抬头一看，只见晨曦中瀑布腾起层层雾气。\n" <> @nor

        extra =
          case rng.(3) do
            0 ->
              @hiy <>
                "看着这壮丽的瀑流，你不禁感叹，正所谓「飞流直下三千尺，疑是银河落九天」啊。\n" <>
                @nor

            1 ->
              @hiy <> "瀑流就像一席倒挂的白帘，气势如虹，天地都不禁为之失色。\n" <> @nor

            _ ->
              @hiy <> "瀑流直如水银泄地一般，水花四溅。\n" <> @nor
          end

        msg =
          base <>
            extra <>
            @hig <>
            "观赏着飞流直下的水瀑，你不由得感叹自然造化的奇妙，隐隐然对武学也有了一点领会。\n" <>
            @nor

        effects = [
          {:improve_potential, 1000 + rng.(100)},
          {:add_combat_exp, 2000 + rng.(200)},
          {:record_rumor, "黄果树瀑布", query_detail("黄果树瀑布")}
        ]

        {player_actions(targets, msg, effects), nil}

      _ ->
        base =
          case rng.(3) do
            0 -> @wht <> "瀑流渐渐缓了下来。\n" <> @nor
            1 -> @wht <> "瀑流总是不见有增强的趋势。\n" <> @nor
            _ -> @wht <> "瀑流有如小桥流水，叮叮咚咚，离你所期望的相差甚远。\n" <> @nor
          end

        msg = base <> @hig <> "你心中大感失望。\n" <> @nor
        {player_actions(targets, msg, []), nil}
    end
  end

  # ---------- 钱塘江潮信（三态状态机） ----------

  defp trigger_qiantang(@status_prompt, _targets, _now, _rng) do
    {
      [
        {:channel, "rumor", "八月十八又要到了，听说不少人前往钱塘江观潮。"}
      ],
      @status_prompt
    }
  end

  defp trigger_qiantang(@status_start, targets, _now, rng) do
    msg =
      @hic <>
        "只听“隆隆”一阵雷鸣响过，潮水如涌一般的向岸边卷来。\n" <>
        "刹那间，漫江沸腾，波涛万顷，潮高丈馀，万马奔腾，真有\n" <>
        "“涛来势转雄，猎猎驾长风。雷震云霓里，山飞霜雪中”的\n" <>
        "壮丽气势！正所谓“远若素练横江，声如金鼓；近则亘如山\n" <>
        "岳，奋如雷霆”。一时间你不禁沉浸当中，天地万物都已然\n" <>
        "忘怀了。\n" <> @nor

    names = targets |> Enum.take(4) |> Enum.map(&name_of/1) |> Enum.join("、")

    actions = [
      {:channel, "rumor", "听说八月十八#{names}等人在钱塘江观潮。"}
    ]

    qualified = Enum.filter(targets, fn target -> combat_exp_of(target) >= 10_000 end)

    reward_text = @hig <> "你望着汹涌的潮水，若有所悟，对武功又有了新的体会。\n" <> @nor

    effects = [
      {:add_combat_exp, 5000 + rng.(5000)},
      {:improve_potential, 3000 + rng.(500)},
      {:lpc_improve_skill, "force"},
      {:record_rumor, "钱塘江潮信", query_detail("钱塘江潮信")}
    ]

    # LPC 先对 obs 全体 message，再广播传闻，最后才筛 combat_exp 发奖励。
    actions =
      player_actions(targets, msg, []) ++
        actions ++ player_actions(qualified, reward_text, effects)

    {actions, @status_start}
  end

  defp trigger_qiantang(@status_end, targets, _now, _rng) do
    msg = "潮水渐渐的退了下去，你这才仿佛从梦中醒了过来。\n"
    {player_actions(targets, msg, []), @status_end}
  end

  defp trigger_qiantang(unknown, _targets, _now, _rng), do: {[], unknown}

  # ---------- 长白山天池夜陨 ----------

  defp trigger_tianchi(targets, rng) do
    case rng.(365) do
      0 ->
        msg =
          @hir <>
            "只听天空骤然传来一阵刺耳的摩擦声，你仰望上苍，发现穹苍里已豁然出现\n" <>
            "无数颗流星。夜陨如雨飞坠，锋芒划空，尔落入天池之中，又再激起万股七\n" <>
            "色浪涛，漆黑夜穹竟犹如白昼一般。你不禁感叹，大自然之威，当真神鬼莫\n" <>
            "测。\n" <>
            @nor <>
            @hic <>
            "你仔细的观察了流星雨的全过程，发现其中竟有很多奥秘可以融于武学。\n" <> @nor

        effects = [
          {:add_potential, 3000},
          {:add_combat_exp, 5000},
          {:lpc_improve_skill, "dodge"},
          {:lpc_improve_skill, "throwing"},
          {:learn_perform_if, "mantian-xing", 80, "can_perform/mantian-xing/xing",
           "mantian-xing/xing", @him <> "你心中一动，登时有所感悟，领悟了满天星中穹外飞星这一绝技！\n" <> @nor},
          {:record_rumor, "天池流星雨", query_detail("天池流星雨")}
        ]

        {
          player_actions(targets, msg, effects) ++
            [
              {:channel, "rumor", "听说长白山天池上夜空竟现流星雨，五彩缤纷，煞为壮观。"}
            ],
          nil
        }

      r when r < 40 ->
        msg =
          @red <>
            "只听远处一阵刺耳的摩擦声，举目望去，发现竟有流星从天边划过，怎奈距\n" <>
            "隔委实太远，根本无法看清。\n" <>
            @nor <>
            @hic <>
            "你观罢流星，隐隐的对暗器功夫有了一丝体会。\n" <> @nor

        effects = [
          {:lpc_improve_skill, "throwing"},
          {:record_rumor, "夜空流星", query_detail("夜空流星")}
        ]

        {player_actions(targets, msg, effects), nil}

      _ ->
        base =
          case rng.(2) do
            0 ->
              @wht <>
                "眼见天边一片明亮，知是流星雨将至，可怎奈间隔遥且云层厚，却无缘得见。\n" <> @nor

            _ ->
              @wht <>
                "眼见天边一片明亮，但是水气，雾气和云层交杂，让你什么都看不清楚。\n" <> @nor
          end

        msg = base <> @hig <> "你心中连叹：“太可惜了！”\n" <> @nor
        {player_actions(targets, msg, []), nil}
    end
  end

  # ---------- 无量山玉壁剑舞 ----------

  defp trigger_wuliang(targets, rng) do
    case rng.(100) do
      0 ->
        msg =
          @hiw <>
            "只见皎洁的月光下，两个飘逸绝伦的身影倒映在对面山壁之上，持剑翩翩起\n" <>
            "舞，剑光顿挫，仙影回翔。你不由惊叹：寰宇之中，竟有如此绝奥之技，今\n" <>
            "日有缘得见仙人之姿，实在是福分非浅。\n" <> @nor

        actions =
          targets
          |> Enum.map(fn target ->
            effects =
              [{:add_potential, 3000}, {:add_combat_exp, 10000}] ++
                wuliang_skill_effects(target) ++
                [{:record_rumor, "无量山玉壁剑舞", query_detail("无量山玉壁剑舞")}]

            player_action(target, msg, effects)
          end)

        {
          actions ++
            [
              {:channel, "rumor", "听说大理无量山又出仙人剑舞，仙影玄奇，令人匪夷所思。"}
            ],
          nil
        }

      r when r < 60 ->
        base =
          case rng.(3) do
            0 ->
              @hiy <>
                "只见对面无量山玉壁上仙影一闪即过，身形之敏捷，令你根本无法捕捉。\n" <> @nor

            1 ->
              @hiy <>
                "只见无量山玉壁上闪过几道仙影，似乎是施展一种奇妙无比的武功绝学。\n" <> @nor

            _ ->
              @hiy <>
                "忽然间两个飘逸绝伦的身影显映在对面山上，但仙影转瞬即逝，你根本无法看清。\n" <> @nor
          end

        msg = base <> @hig <> "你受到了仙影的感悟，武学方面又有了一些体会。\n" <> @nor

        effects = [
          {:improve_experience, 2000 + rng.(500)},
          {:record_rumor, "无量山玉壁仙影", query_detail("无量山玉壁仙影")}
        ]

        {player_actions(targets, msg, effects), nil}

      _ ->
        base =
          case rng.(3) do
            0 ->
              @wht <>
                "眼见皎洁的月光升起，可是一团云飘过，遮盖了月光，你眼前顿时一片漆黑。\n" <> @nor

            1 ->
              @wht <>
                "你目不转睛的注视着对面的玉壁，可刹那间雷声轰鸣，山风卷云，将月光遮了个严实。\n" <> @nor

            _ ->
              @wht <>
                "夜晚已至，可一团团浓厚的云层却笼罩着天空，你连对面的山头都无法看清。\n" <> @nor
          end

        msg = base <> @hig <> "你不禁叹息道：“怎奈缘分未至，无缘窥视仙影！”\n" <> @nor
        {player_actions(targets, msg, []), nil}
    end
  end

  defp wuliang_skill_effects(target) do
    if combat_exp_of(target) > 2_000_000 do
      [{:text, @hig <> "你心中暗自掂量，这二人当真是世上高手，不过自己似乎也可办到。\n" <> @nor}]
    else
      [
        {:lpc_improve_skill, "sword"},
        {:lpc_improve_skill, "dodge"},
        {:lpc_improve_skill, "martial-cognize"},
        {:text, @hig <> "你对仙人的剑舞颇有所感，武学上顿时有了新的领悟。\n" <> @nor}
      ]
    end
  end

  # ---------- 地图册传闻 query_detail ----------

  @doc "LPC 各事件 `query_detail/1` 的逐字文本"
  def query_detail("峨嵋佛光"),
    do:
      "峨嵋佛光是峨嵋山独特的景观，你能在远处天边的光晕中" <>
        "看到你自己的身影，非常的奇妙。\n"

  def query_detail("峨嵋日出"),
    do: "在峨嵋山上欣赏日出令人心旷神怡，格外领略峨嵋山的隽秀险奇。\n"

  def query_detail("黄果树激流"),
    do: "黄果树瀑布水流湍急，时有激流澎湃，乃是罕见的景观。\n"

  def query_detail("黄果树瀑布"),
    do: "大理的黄果树瀑布自然风光迷人，瀑流美丽壮观。\n"

  def query_detail("钱塘江潮信"),
    do:
      "每年八月十八钱塘江涨潮，非常准时，故称之为潮信。每次潮水来临" <>
        "时波涛汹涌，气势逼人，十分壮观。\n"

  def query_detail("天池流星雨"), do: "长白山天池夜空能见流星雨，煞为壮观。\n"
  def query_detail("夜空流星"), do: "夜空常有流星陨落，颇为美丽。\n"

  def query_detail("无量山玉壁剑舞"),
    do:
      "皎洁的月光下，无量山壁上有仙人偏偏起舞，神姿仙态" <>
        "平生难得一见。\n"

  def query_detail("无量山玉壁仙影"),
    do:
      "皎洁的月光下，壁上能隐隐约约倒影出仙人之姿。实乃" <>
        "世间仅有。\n"

  def query_detail(_), do: nil

  @doc "所有可被地图册记录的 topic（用于测试与文档）"
  def rumor_topics do
    [
      "峨嵋佛光",
      "峨嵋日出",
      "黄果树激流",
      "黄果树瀑布",
      "钱塘江潮信",
      "天池流星雨",
      "夜空流星",
      "无量山玉壁剑舞",
      "无量山玉壁仙影"
    ]
  end

  # ---------- helpers ----------

  defp player_actions(targets, text, effects),
    do: Enum.map(targets, &player_action(&1, text, effects))

  defp player_action(target, text, effects),
    do: {:player, target, %{text: text, private_texts: [], effects: effects}}

  defp name_of(target),
    do: to_string(Map.get(target, :name) || Map.get(target, "name") || "")

  defp combat_exp_of(target) do
    value =
      get_in(target, [:meta, :stats, :combat_exp]) ||
        get_in(target, [:stats, :combat_exp]) ||
        Map.get(target, :combat_exp) ||
        0

    if is_integer(value), do: value, else: 0
  end
end
