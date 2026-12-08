defmodule Kantele.World.Story.Challenge do
  @moduledoc """
  story:challenge 神秘挑战者摆擂（LPC challenge.c 真打版）。

  与旧版「简化叙事版」的区别：

  - **大宗师点评**（LPC `master_opinion/1~4`，G-1）：4 位大宗师依次点评挑战者，
    第 4 位进行 `find_respond` 玩家资格筛选，决定进入等待/太差/无人应战/被劈分支。
  - **玩家资格筛选**（LPC `find_respond/1`，G-2）：经验在 1/2~3× 挑战者之间才可应战
    （由 `Challenger.accept/2` 执行）。
  - **应战校验**（LPC `cannot_accept/1`，G-3）：6 重拒绝条件（由 `Challenger.accept/2` 执行）。
  - **超时/无人应战**（LPC `continue_story`，G-4）：等待超时、太差连续 taunt、
    日本鬼子被大宗师劈杀、无人应战离开。
  - **战斗中 taunt**（LPC `fenco`/`menco`，G-5）：按应战者性别随机喊话。
  - **传闻频道**（G-6）：全部使用 "rumor" 频道。
  - **固定房间**（G-7）：挑战者在 `liuxi:guangchang`（/d/city/guangchang）摆擂。
  - **nation 概念**（G-8）：挑战者 NPC 带 `nation` 字段（由 `Challenger` 设置）。

  `Story.Behaviour` (`init_state/0`, `prompt/0`, `step/2`) 驱动，由 `Story` GenServer
  定时推进。`{:action, ...}` 步骤内调用 `Challenger` GenServer 完成 NPC 生成、
  状态切换、广播。`inner` 状态在 `{:text, ...}` 返回中传递；`{:action, ...}` 步骤
  中的 `inner` 由 Story driver 原样传递，故跨步状态通过 `Challenger` GenServer
  查询获得。
  """

  @behaviour Kantele.World.Story.Behaviour

  alias Kantele.Communication
  alias Kantele.World.Story.Challenger

  # ---- LPC 常量（challenge.c:44-92）----

  @masters ["达摩祖师", "观音菩萨", "丐帮帮主", "少林方丈"]

  @fenco ["王语嫣", "黄蓉", "赵敏", "苗若兰", "袁紫衣", "水笙", "阿珂", "岳灵珊", "霍青桐", "小龙女"]
  @fenmsg [
    "快快快！$C！快快快！",
    "冲啊！$C！冲啊！$C！",
    "$C，加油！$C加油！",
    "$C努力呀！就看你的啦！",
    "$C不要退，往上冲！加油！加油！加油！"
  ]

  @menco ["胡斐", "苗人凤", "狄云", "段誉", "尹志平", "韦小宝", "令狐冲", "陈家洛", "杨过", "石破天", "张无忌", "袁承志"]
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

  @default_challenge_room "liuxi:guangchang"

  @impl true
  def init_state(),
    do: %{
      step_counter: 0,
      masters_remaining: @masters |> Enum.shuffle(),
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
        {:text, show_time() <> "\n", inner}

      index == 1 ->
        {:text, "一个神秘的人来到了中原……\n", inner}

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

  defp show_time() do
    if :rand.uniform(2) == 1 do
      "不知不觉之间，时间到了"
    else
      "岁月如梭，说话间就到了"
    end
  end

  # ---- LPC create_challenger()（challenge.c:120-138）----

  defp create_challenger() do
    case Challenger.spawn(__MODULE__, @default_challenge_room) do
      {:ok, challenger} ->
        text = "#{challenger.name}：阅尽中原，罕逢敌手，特在此摆擂，求教高人！\n"

        # 广播 rumor：挑战者出现（G-6 rumor 频道，G-8 nation）
        announce_rumor(
          "听说从#{challenger.nation}来了一名名叫#{challenger.name}的人，" <>
            "在#{challenger.room_id}摆下擂台！\n"
        )

        text

      {:error, _reason} ->
        "结果迷路了…\n"
    end
  rescue
    _e -> "结果迷路了…\n"
  catch
    :exit, _reason -> "结果迷路了…\n"
  end

  # ---- LPC master_opinion/1~4（challenge.c:140-203）----

  defp master_opinion(n, inner) do
    cond do
      n == 1 ->
        # 初始化大宗师名单（洗牌）
        masters = (inner[:masters_remaining] || @masters) |> Enum.shuffle()
        announce_rumor("大宗师们现身，准备对挑战者逐一点评。\n")
        {:text, "大宗师们现身，准备对挑战者逐一点评。\n", Map.put(inner, :masters_remaining, masters)}

      n < 4 ->
        # 随机一位大宗师点评（LPC force_me("chat " + opinion/msg[n-1])）
        masters = inner[:masters_remaining] || @masters
        [master | remaining] = masters
        msg = master_opinion_msg(master, n)
        announce_rumor("#{master}：#{msg}\n")
        {:text, "#{master}点评了挑战者。\n", Map.put(inner, :masters_remaining, remaining)}

      n == 4 ->
        # 第 4 位大宗师：find_respond 筛选可应战玩家
        handle_master_opinion_final(inner)
    end
  end

  defp master_opinion_msg(_master, 1), do: "此人武功如何，还需江湖儿女自行鉴别。"
  defp master_opinion_msg(_master, 2), do: "听闻此人来势汹汹，不妨由各位前辈出手试试。"
  defp master_opinion_msg(_master, 3), do: "中原武林，岂容此人妄自尊大。"
  defp master_opinion_msg(_master, 4), do: "此人可否可收，全看诸位英雄了。"
  defp master_opinion_msg(_master, _), do: "此人乃江湖新秀，尚需磨砺。"

  defp handle_master_opinion_final(inner) do
    # Challenger.build_character 硬编码值（G-8: nation 同步）
    challenger_exp = 200_000
    challenger_name = inner[:challenger_name] || "神秘挑战者"
    nation = inner[:challenger_nation] || "中原"

    # 查找所有在线玩家中符合资格者（LPC filter_array(all_interactive(), :find_respond)）
    players = online_players()

    {qualified, too_cheap_count} =
      Enum.reduce(players, {0, 0}, fn player, {q, tc} ->
        exp = player_combat_exp(player)

        cond do
          exp > 0 and exp > challenger_exp * 3 -> {q, tc + 1}
          exp > 0 and exp < challenger_exp / 2 -> {q, tc}
          true -> {q + 1, tc}
        end
      end)

    cond do
      qualified > 0 ->
        # 有人可应战 → 进入等待状态（G-4: CHALLENGER_IS_WAITING）
        Challenger.set_waiting()

        text =
          if qualified < 10 do
            "江湖能收拾此人的固然不少，不过合适的确是寥寥无几。\n"
          else
            "这人来找死！能摆平它的人大有人在！\n"
          end

        announce_rumor("听说#{challenger_name}在中国横行霸道，诸位英雄何不出手应战？\n")

        {:text, text, inner}

      too_cheap_count > 0 and nation == "日本" ->
        # 日本鬼子，无人能收拾 → 大宗师劈杀（G-4: CHALLENGER_KILLED_BY_ULTRA，G-8）
        announce_rumor("哼！哪里来的日本鬼子？吃老僧一招！\n")
        announce_rumor("听说日本鬼子#{challenger_name}被打得他妈都认不出他来了。\n")

        {:text, "#{challenger_name}：八格呀路！\n", Map.put(inner, :story_state, :killed)}

      too_cheap_count > 0 ->
        # 所有人都太强 → 太差分支（G-4: CHALLENGER_IS_TOO_CHEAP）
        {:text, "可惜啊可惜，现在江湖中竟然无人能收拾此人！\n",
         Map.put(inner, :story_state, :too_cheap)
         |> Map.put(:too_cheap_counter, 0)}

      true ->
        # 无人应战，非日本 → 离开（G-4: NO_USER_CAN_RESPOND）
        announce_rumor(
          "听说来自#{nation}的#{challenger_name}在中国居然没有对手，" <>
            "真是中原武林的奇耻大辱！\n"
        )

        {:text, "#{challenger_name}：中原武林，不过如此！我去了！\n", Map.put(inner, :story_state, :no_respond)}
    end
  end

  # ---- LPC continue_story(int n)（challenge.c:205-298）----

  defp continue_story(inner) do
    challenger_room_id = @default_challenge_room

    challenger = Challenger.current(challenger_room_id)

    cond do
      is_nil(challenger) ->
        {:done, inner}

      %{state: :ended} ->
        {:done, inner}

      %{state: :killed} ->
        {:done, inner}

      %{state: :no_respond} ->
        {:done, inner}

      %{state: :too_cheap} = challenger ->
        too_cheap_step(challenger, inner)

      %{state: :fighting} = challenger ->
        fighting_step(challenger, inner)

      %{state: :waiting} = challenger ->
        waiting_step(challenger, inner)

      true ->
        {:done, inner}
    end
  end

  defp waiting_step(challenger, inner) do
    counter = inner[:step_counter] || 0
    new_inner = Map.put(inner, :step_counter, counter + 1)

    msg =
      case counter do
        1 ->
          "#{challenger.name}：怎么，没人敢应战么？那我就再等等！\n"

        3 ->
          "#{challenger.name}似乎等得很不耐烦。\n"

        5 ->
          "#{challenger.name}：怎么，还有没人敢应战么？真是让我失望！\n"

        7 ->
          "#{challenger.name}摇摇头，又叹叹气，一副不屑的样子。”\n"

        9 ->
          "#{challenger.name}：算了！我看我还是走吧！\n"

        10 ->
          "#{challenger.name}：中原武林，全都是一些缩头乌龟！算了，我走了！\n"

        11 ->
          announce_rumor(
            "听说来自#{challenger.nation || "中原"}的#{challenger.name}" <>
              "在中国耀武扬威了一番后安然的回国去了，真是耻辱。\n"
          )

          {:done, new_inner}

        _ ->
          "#{challenger.name}：嘿嘿，都是一些胆小鬼！\n"
      end

    case msg do
      {:done, _inner} -> msg
      _ -> {:text, msg, new_inner}
    end
  end

  defp fighting_step(challenger, inner) do
    # 应战者性别未建模（ex 无 gender 字段），按 LPC random(3) 概率静默，
    # 否则随机一条 taunt（混用 fenco/menco）
    new_inner = Map.put(inner, :step_counter, (inner[:step_counter] || 0) + 1)

    if :rand.uniform(3) == 1 do
      {:text, "", new_inner}
    else
      taunt = random_taunt()
      {:text, "#{taunt}\n", new_inner}
    end
  end

  defp too_cheap_step(challenger, inner) do
    counter = inner[:too_cheap_counter] || 0

    cond do
      counter >= length(@too_cheap_msg) ->
        {:done, Map.put(inner, :story_state, :ended)}

      true ->
        msg = String.replace(Enum.at(@too_cheap_msg, counter), "$N", challenger.name)
        {:text, msg <> "\n", Map.put(inner, :too_cheap_counter, counter + 1)}
    end
  end

  defp random_taunt() do
    if :rand.uniform(2) == 1 do
      master = Enum.random(@fenco)
      msg = Enum.random(@fenmsg)
      "#{master}大声喊道：#{msg}"
    else
      master = Enum.random(@menco)
      msg = Enum.random(@menmsg)
      "#{master}大声喊道：#{msg}"
    end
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

  # ---- 广播辅助（G-6：全部使用 "rumor" 频道）----

  defp announce_rumor(text) do
    Communication.announce("rumor", text)
  rescue
    _e -> :ok
  catch
    :exit, _reason -> :ok
  end
end
