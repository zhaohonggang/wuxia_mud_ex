defmodule Kantele.World.Story.Challenge do
  @moduledoc """
  story:challenge 神秘挑战者摆擂（LPC `adm/daemons/story/challenge.c` 385 行逐项移植）。

  本模块按 `Story.Behaviour` 推进：

  - `story[]` 七步：`show_time` → 开场 → `create_challenger` → `master_opinion/1~4`；
  - 后续由 `continue_story/1` 按 `Challenger` 的状态继续：等待喊话、太差 taunt、
    日本挑战者被大宗师劈杀、无人应战离开、战斗中性别化 taunt；
  - LPC `force_me("chat ...")` 在 ex 无 chat 频道，使用 "general" 频道保留文案；
    LPC `CHANNEL_D->do_channel(..., "rumor", ...)` 使用 "rumor" 频道；
  - `message("vision", ...)` 按可用通道落为房间频道广播或玩家私发，文案逐字保留。

  ## 已知保真差异（不影响文案/阈值/判定顺序）

  - LPC 的 `NPC_D->create_challenger()` 会生成日/天竺/西洋姓名与门派技能；ex 仍使用
    固定名 `神秘挑战者` + 固定技能表，但**国籍概率、`challenge()` 与 `opinion/msg`
    文案全部按 LPC 模板移植**，日本分支因此可达。
  - ex 无 `NATURE_D->game_time()` 对应的独立世界时间对象，`show_time/2` 走
    `Kantele.World.GameTime` + `Kantele.Util.ChineseNumber`，格式与 LPC 一致。
  """

  @behaviour Kantele.World.Story.Behaviour

  alias Kantele.Communication
  alias Kantele.Util.ChineseNumber
  alias Kantele.World.GameTime
  alias Kantele.World.GameTime.Calendar
  alias Kantele.World.Story.{ChallengeNameGenerator, Challenger, PlayerEffect}

  # ---- LPC 常量（challenge.c:44-92）----

  @fenco [
    "王语嫣",
    "黄蓉",
    "赵敏",
    "苗若兰",
    "袁紫衣",
    "水笙",
    "阿珂",
    "岳灵珊",
    "霍青桐",
    "小龙女"
  ]

  @fenmsg [
    "快快快！$C！快快快！",
    "冲啊！$C！冲啊！$C！",
    "$C，加油！$C加油！",
    "$C努力呀！就看你的啦！",
    "$C不要退，往上冲！加油！加油！加油！"
  ]

  @menco [
    "胡斐",
    "苗人凤",
    "狄云",
    "段誉",
    "尹志平",
    "韦小宝",
    "令狐冲",
    "陈家洛",
    "杨过",
    "石破天",
    "张无忌",
    "袁承志"
  ]

  @menmsg [
    "$N，不要怕，往上攻！",
    "$N！攻他上身，他拳脚功夫不行！",
    "$N！攻他下三路，他下盘不稳！",
    "$N快攻他正手，他正手反应慢！",
    "$N还不快攻他反手，他反手力道不行！"
  ]

  @too_cheap_msg [
    "$N怒道：谁敢这么说？你算是什么人？",
    "“砰”的一声，$N被打得飞了出去，眼看是活不成了。",
    "达摩祖师：罪过！罪过！"
  ]

  # LPC npcd.c:412-423 的国籍权重：日本 3/10，其余各 1/10。
  @challenge_nations [
    "日本",
    "日本",
    "日本",
    "天竺",
    "英吉利",
    "法兰西",
    "西班牙",
    "葡萄牙",
    "比利时",
    "荷兰"
  ]

  # LPC kungfu/class/generate/{japanese,indian,english,european}.c::challenge()
  # 的 opinion/msg 与 challenge() 文案。`{name}`/`{nation}` 为渲染占位符。
  @challenge_profiles %{
    "日本" => %{
      opinion: [
        [
          "此人来自东洋扶桑，据说那里的东洋刀法极其怪异。",
          "东洋扶桑远在东海之外，那里的武士擅长使用窄刃长刀。"
        ],
        ["是啊，东洋忍术也是诡秘得很。", "没错，不过东洋刀造型奇特，配合忍术还是颇有威力。"],
        [
          "哼！此人气焰如此嚣张，实为习武者大忌！",
          "此人可谓鼠目寸光，须知武道无穷，一丝也马虎不得！"
        ]
      ],
      challenge: [
        "我！大和武士{name}，来向你们中原武人挑战！谁敢出来迎战？",
        "我就是东洋扶桑国的{name}，你们中原有没有人是我的对手？",
        "我{name}代表大和武士来向你们挑战，有种的就给我滚出来！"
      ]
    },
    "天竺" => %{
      opinion: [
        ["此人来头不小，当年达摩祖师便是来自天竺。", "这是天竺高手，和少林派乃是同源。"],
        ["去天竺路途遥远，十分凶险，来到中原大是不易。", "天竺瑜珈术奥妙无穷，少林绝学易筋经便是由此化来。"],
        [
          "当初达摩祖师来到中原，带来了十二项绝技，实在是非同小可。",
          "少林绝技博大精深，天竺武学实在不可小视啊！"
        ]
      ],
      challenge: [
        "我乃{nation}人士，不远万里来到中原，特地向诸位高手请教武学。",
        "我是{nation}的{name}，还望中原诸位武林高手赐教。"
      ]
    },
    "英吉利" => %{
      opinion: [
        [
          "此人佩带着圣骑士勋章，想必是由英吉利女皇亲自颁发。",
          "此人身着重铠，手持长戟，想必应是英吉利的皇家骑士。"
        ],
        [
          "不错，英吉利皇家骑士团向来以勇猛著称，善于冲锋陷阵。",
          "传说他们那里有个叫「龙枪」的勇士，其枪术已称得上是出神入化。"
        ],
        [
          "从如此遥远的地方远度而来，也真是够难为他的了！",
          "嗯，长矛虽利于冲刺，但是变化略少，近身作战更见其弊。"
        ]
      ],
      challenge: [
        "我来自{nation}，听说你们中原武术高明，特地前来切磋切磋！",
        "我是{nation}皇家骑士团的{name}，中原有谁愿意和我一较高低？"
      ]
    }
  }

  @default_challenge_room "liuxi:guangchang"

  @impl true
  def init_state(),
    do: %{
      step_counter: 0,
      masters_remaining: Challenger.master_profiles() |> Enum.shuffle(),
      challenger_name: nil,
      challenger_nation: nil
    }

  @impl true
  def prompt(), do: "{color foreground=\"red\"}【 挑  战 】{/color}"

  @impl true
  def step(index, inner) do
    cond do
      # ---- LPC story[] 数组（challenge.c:19-27）----
      index == 0 ->
        {:text, show_time(), inner}

      index == 1 ->
        {:text, "一个神秘的人来到了中原……", inner}

      index == 2 ->
        {:action, fn -> create_challenger() end, inner}

      index == 3 ->
        {:action, fn -> master_opinion(1, inner) end, inner}

      index == 4 ->
        {:action, fn -> master_opinion(2, inner) end, inner}

      index == 5 ->
        {:action, fn -> master_opinion(3, inner) end, inner}

      index == 6 ->
        {:action, fn -> master_opinion(4, inner) end, inner}

      # ---- LPC continue_story（challenge.c:205-298）----
      true ->
        continue_story(inner)
    end
  end

  # ---- LPC show_time()（challenge.c:114-118）----
  # LPC `NATURE_D->game_time()` → `chinese_number(年) + 季 + chinese_number(月+1)
  # + chinese_number(日) + chinese_number(时)`（natured.c:316-334）。

  @doc false
  def show_time(branch \\ :rand.uniform(2), time_text \\ nil)

  def show_time(branch, time_text) when branch in [1, 2] do
    prefix =
      case branch do
        1 -> "不知不觉之间，时间到了"
        2 -> "岁月如梭，说话间就到了"
      end

    prefix <> (time_text || game_time_text()) <> "。"
  end

  def show_time(_branch, time_text), do: show_time(:rand.uniform(2), time_text)

  @doc false
  def game_time_text() do
    lt = game_localtime()

    season = season_text(Map.get(lt, :season))

    ChineseNumber.to_chinese(Map.get(lt, :year, 0)) <>
      "年" <>
      season <>
      ChineseNumber.to_chinese(Map.get(lt, :month, 1)) <>
      "月" <>
      ChineseNumber.to_chinese(Map.get(lt, :day, 1)) <>
      "日" <>
      ChineseNumber.to_chinese(Map.get(lt, :hour, 0)) <> "时"
  end

  # ---- LPC 国籍/文案常量（供纯函数测试与 Challenger 复用）----

  @doc false
  def challenge_nations(), do: @challenge_nations

  @doc false
  def random_nation(),
    do: Enum.at(@challenge_nations, :rand.uniform(length(@challenge_nations)) - 1)

  @doc false
  def challenge_profile(nation),
    do: Map.get(@challenge_profiles, nation, @challenge_profiles["天竺"])

  @doc false
  def opinion_lines(nation), do: challenge_profile(nation).opinion

  @doc false
  def challenge_lines(name, nation) do
    profile = challenge_profile(nation)

    Enum.map(profile.challenge, fn template ->
      template
      |> String.replace("{name}", to_string(name))
      |> String.replace("{nation}", to_string(nation))
    end)
  end

  @doc false
  def too_cheap_lines(), do: @too_cheap_msg

  @doc false
  def too_cheap_line(name, n) when is_integer(n) and n >= 0 do
    case Enum.at(@too_cheap_msg, n) do
      nil -> nil
      text -> String.replace(text, "$N", to_string(name))
    end
  end

  # LPC `random(3)` 为真时静默（2/3），为假时喊话（1/3）；
  # `:rand.uniform(3)` 返回 1..3，把 1 映射为 LPC 的 0。
  @doc false
  def fighting_silence?(roll \\ :rand.uniform(3)), do: roll != 1

  @doc false
  def taunt_line(
        gender,
        actor_name,
        respect_title,
        fan_roll \\ :rand.uniform(2),
        msg_roll \\ :rand.uniform(5)
      ) do
    {pool, msgs} =
      if gender == "男性",
        do: {@fenco, @fenmsg},
        else: {@menco, @menmsg}

    fan = Enum.at(pool, rem(max(fan_roll, 1) - 1, length(pool)))
    msg = Enum.at(msgs, rem(max(msg_roll, 1) - 1, length(msgs)))

    (fan <> "大声喊道：" <> msg)
    |> String.replace("$N", to_string(actor_name))
    |> String.replace("$C", to_string(respect_title))
  end

  @doc false
  def waiting_line(name, n, roll \\ :rand.uniform(2)) do
    case n do
      0 ->
        nil

      1 ->
        name <> if(roll == 1, do: "：怎么，没人敢应战么？那我就再等等！", else: "：嘿嘿，都是一些胆小鬼！")

      2 ->
        nil

      3 ->
        name <> if(roll == 1, do: "似乎等得很不耐烦。", else: "一会儿看看天空，一会儿望望地面，看起来很是悠闲。")

      4 ->
        nil

      5 ->
        name <> if(roll == 1, do: "：怎么，还有没人敢应战么？真是让我失望！", else: "：说什么中土武学博大精深，原来都是谣传。")

      6 ->
        nil

      7 ->
        name <> if(roll == 1, do: "摇摇头，又叹叹气，一副不屑的样子。”", else: "哼了一声，满脸尽是不屑。")

      8 ->
        nil

      9 ->
        name <> if(roll == 1, do: "：算了！我看我还是走吧！", else: "：我也算是来过了，看来还是不要在这浪费时间了。")

      10 ->
        name <>
          if(roll == 1,
            do: "：中原武林，全都是一些缩头乌龟！算了，我走了！",
            else: "：哈哈哈哈！什么武术？都是一些骗人的东西！我走了！"
          )

      _ ->
        nil
    end
  end

  # LPC `RANK_D->query_self(ob)`（rankd.c:923-992），只用到 4 位大宗师的档案。
  @doc false
  def self_title(%{gender: "女性", class: "bonze", age: age}) when is_integer(age) and age < 50,
    do: "贫尼"

  def self_title(%{gender: "女性", class: "bonze"}), do: "老尼"
  def self_title(%{gender: "女性", class: "taoist"}), do: "贫道"
  def self_title(%{gender: "女性", age: age}) when is_integer(age) and age < 20, do: "小女子"
  def self_title(%{gender: "女性", age: age}) when is_integer(age) and age > 50, do: "老身"
  def self_title(%{gender: "女性"}), do: "妾身"
  def self_title(%{class: "bonze", age: age}) when is_integer(age) and age < 18, do: "小衲"
  def self_title(%{class: "bonze", age: age}) when is_integer(age) and age < 40, do: "贫僧"
  def self_title(%{class: "bonze"}), do: "老衲"
  def self_title(%{class: "taoist", age: age}) when is_integer(age) and age < 18, do: "小道"
  def self_title(%{class: "taoist", age: age}) when is_integer(age) and age < 30, do: "贫道"
  def self_title(%{class: "taoist"}), do: "老道"
  def self_title(%{class: "scholar", age: age}) when is_integer(age) and age < 30, do: "晚生"
  def self_title(%{class: "scholar"}), do: "不才"
  def self_title(%{age: age}) when is_integer(age) and age < 50, do: "在下"
  def self_title(_master), do: "老头子"

  # ---- LPC create_challenger()（challenge.c:120-138）----

  defp create_challenger() do
    nation = random_nation()
    name = ChallengeNameGenerator.generate_name(nation)
    opinion = opinion_lines(nation) |> Enum.map(&Enum.random/1)
    challenge_line = Enum.random(challenge_lines(name, nation))

    opts = [nation: nation, name: name, opinion: opinion, challenge_line: challenge_line]

    case Challenger.spawn(__MODULE__, @default_challenge_room, opts) do
      {:ok, challenger} ->
        Challenger.broadcast_vision(
          challenger.room_id,
          "#{challenger.name}大摇大摆的走了过来，当街一立！\n"
        )

        announce_rumor("听说从#{challenger.nation}来了一个名叫#{challenger.name}的人。")
        challenger.name <> "：" <> challenger.challenge_line

      {:error, _reason} ->
        "结果迷路了…"
    end
  rescue
    _e -> "结果迷路了…"
  catch
    :exit, _reason -> "结果迷路了…"
  end

  # ---- LPC master_opinion/1~4（challenge.c:140-203）----

  defp master_opinion(n, _inner) do
    case Challenger.current(@default_challenge_room) do
      nil ->
        "怎么人突然吭都不吭一声就溜走了？"

      challenger ->
        cond do
          n == 1 ->
            Challenger.reset_masters(Challenger.master_profiles())
            nil

          n < 4 ->
            master = Challenger.take_master()
            announce_chat("#{master.name}说道：#{Enum.at(challenger.opinion || [], n - 1)}")
            nil

          n == 4 ->
            handle_master_opinion_final(challenger)
        end
    end
  end

  defp handle_master_opinion_final(challenger) do
    challenger_exp = challenger.combat_exp || 200_000
    master = Challenger.take_master()

    {qualified, too_cheap_count} =
      Enum.reduce(online_players(), {0, 0}, fn player, {q, tc} ->
        exp = player_combat_exp(player)

        cond do
          exp > challenger_exp * 3 -> {q, tc + 1}
          exp > 0 and exp < div(challenger_exp, 2) -> {q, tc}
          true -> {q + 1, tc}
        end
      end)

    cond do
      qualified > 0 ->
        if qualified < 10 do
          announce_chat("#{master.name}叹了口气说道：江湖能收拾此人的固然不少，不过合适的确是寥寥无几。")
        else
          announce_chat("#{master.name}哼了一声说道：这人来找死！能摆平它的人大有人在！")
        end

        notify_respondents(online_players(), master.name)
        Challenger.set_state(:waiting)
        nil

      too_cheap_count == 0 ->
        announce_chat("#{master.name}说道：可惜啊可惜，现在江湖中竟然无人能收拾此人！")
        Challenger.set_state(:no_respond)
        nil

      challenger.nation == "日本" ->
        self = self_title(master)
        announce_chat("#{master.name}说道：哼！哪里来的日本鬼子？吃#{self}一招！")
        Challenger.set_state(:killed)
        nil

      true ->
        announce_chat("#{master.name}说道：哈哈！中原能收拾你的人多了！你武功太差，不值得让人出手，滚吧！")
        Challenger.set_state(:too_cheap)
        nil
    end
  end

  # ---- LPC continue_story(int n)（challenge.c:205-298）----

  defp continue_story(inner) do
    challenger = Challenger.current(@default_challenge_room)

    case challenger do
      nil ->
        {:done, inner}

      %{state: state} when state in [:ended, :spawned] ->
        {:done, inner}

      %{state: :killed} ->
        killed_by_ultra(challenger, inner)

      %{state: :no_respond} ->
        announce_rumor(
          "听说来自#{challenger.nation}的#{challenger.name}在中国居然没有对手，" <>
            "真是中原武林的奇耻大辱！"
        )

        Challenger.set_state(:ended)
        {:text, "#{challenger.name}：中原武林，不过如此！我去了！", inner}

      %{state: :too_cheap} ->
        too_cheap_step(challenger, inner)

      %{state: :fighting} ->
        fighting_step(challenger, inner)

      %{state: :waiting} ->
        waiting_step(challenger, inner)

      _ ->
        {:done, inner}
    end
  end

  defp waiting_step(challenger, inner) do
    n = inner[:step_counter] || 0
    new_inner = Map.put(inner, :step_counter, n + 1)

    cond do
      n == 11 ->
        announce_rumor(
          "听说来自#{challenger.nation}的#{challenger.name}" <>
            "在中国耀武扬威了一番后安然的回国去了，真是耻辱。"
        )

        Challenger.set_state(:ended)
        {:done, new_inner}

      true ->
        case waiting_line(challenger.name, n) do
          nil -> {:action, fn -> :ok end, new_inner}
          text -> {:text, text, new_inner}
        end
    end
  end

  defp fighting_step(challenger, inner) do
    counter = inner[:step_counter] || 0
    new_inner = Map.put(inner, :step_counter, counter + 1)

    cond do
      escaped?(challenger) ->
        penalize_escape(challenger)

        announce_rumor(
          "听说#{challenger.accepted_name}在和#{challenger.nation}#{challenger.name}" <>
            "交手的时候临阵脱逃，使中原武林蒙羞！"
        )

        Challenger.set_state(:ended)
        {:text, "#{challenger.name}狂笑不止：懦夫！中国都是一些懦夫！哈哈！", new_inner}

      fighting_silence?() ->
        {:action, fn -> :ok end, new_inner}

      true ->
        taunt =
          taunt_line(
            challenger.accepted_gender,
            challenger.accepted_name,
            challenger.accepted_respect || "大侠"
          )

        {:text, taunt, new_inner}
    end
  end

  defp too_cheap_step(challenger, inner) do
    counter = inner[:step_counter] || 0
    new_inner = Map.put(inner, :step_counter, counter + 1)

    case too_cheap_line(challenger.name, counter) do
      nil ->
        Challenger.set_state(:ended)
        {:done, new_inner}

      text ->
        {:text, text, new_inner}
    end
  end

  defp killed_by_ultra(challenger, inner) do
    announce_chat("#{challenger.name}说道：八格呀路！")

    announce_rumor("听说日本鬼子#{challenger.name}被打得他妈都认不出他来了。")

    Challenger.despawn_silent()
    {:done, inner}
  end

  defp escaped?(%{accepted_room_id: room_id, room_id: room_id})
       when is_binary(room_id),
       do: false

  defp escaped?(%{accepted_room_id: accepted, room_id: room_id})
       when is_binary(accepted) and is_binary(room_id),
       do: accepted != room_id

  defp escaped?(_challenger), do: false

  defp penalize_escape(challenger) do
    player_id = challenger.accepted_by

    if is_binary(player_id) do
      penalty = -div(challenger.accepted_weiwang || 0, 10)
      PlayerEffect.dispatch(player_id, [{:add, :weiwang, penalty}, {:duel_lost}])
    else
      :offline
    end
  end

  defp notify_respondents(players, master_name) do
    text = "#{master_name}告诉你：你何不出手应战(accept)？扬我中华武林威风！"

    Enum.each(players, fn player ->
      if is_binary(player.id), do: PlayerEffect.dispatch(player.id, [{:text, text}])
    end)
  end

  # ---- 在线玩家查找（供 find_respond 使用）----

  defp online_players() do
    Kantele.Character.Presence.characters()
  rescue
    ArgumentError -> []
  end

  defp player_combat_exp(%{combat_exp: exp}) when is_integer(exp) and exp > 0,
    do: exp

  defp player_combat_exp(%{stats: stats}) when is_map(stats) do
    case Map.get(stats, :combat_exp) do
      nil -> 0
      exp when is_integer(exp) and exp > 0 -> exp
      _ -> 0
    end
  end

  defp player_combat_exp(_), do: 0

  # ---- 频道/时间辅助 ----

  # LPC force_me("chat ...")：ex 无 chat 频道，按剧情既有 general 通道保留原文。
  defp announce_chat(text) do
    Communication.announce("general", text)
  rescue
    _e -> :ok
  catch
    :exit, _reason -> :ok
  end

  defp announce_rumor(text) do
    Communication.announce("rumor", text)
  rescue
    _e -> :ok
  catch
    :exit, _reason -> :ok
  end

  defp game_localtime() do
    GameTime.game_localtime()
  rescue
    _e -> fallback_localtime()
  catch
    :exit, _reason -> fallback_localtime()
  end

  defp fallback_localtime() do
    lt = Calendar.localtime(:os.system_time(:second))
    Map.put(lt, :season, Calendar.season(lt.month))
  end

  defp season_text(:winter), do: "冬"
  defp season_text(:spring), do: "春"
  defp season_text(:summer), do: "夏"
  defp season_text(:autumn), do: "秋"
  defp season_text(_), do: "冬"
end
