defmodule Kantele.Character.VoteCommand do
  @moduledoc """
  投票命令：`vote`（LPC `cmds/std/vote.c` + `cmds/std/vote/{chblk,unchblk}.c`）。

  用法：

      vote <动议> <某人>       # LPC 原序
      vote <某人> <动议>       # LPC 的 sscanf 失败后交换重试，同样支持
      vote                    # EX 扩展：列进行中的动议 + LPC 帮助

  门控顺序与 LPC 一致：年龄 → 投票权剥夺 → 参数解析 → 找在线目标 →
  巫师目标 → 动议文件 → act 内自投/动议互斥/频道状态/一人一票。

  所有跨角色副作用（受害者 condition、chblk_on、公决广播）都在这里发起：
  受害者侧写 env 走 `Kantele.Character.VoteEvent`，条件走既有的
  `condition/apply` 事件路由。
  """

  use Kalevala.Character.Command

  alias Kalevala.Event
  alias Kantele.Admin.Access
  alias Kantele.Character.Age
  alias Kantele.Character.CommandView
  alias Kantele.Character.Presence
  alias Kantele.Character.Records
  alias Kantele.Character.Vote
  alias Kantele.Character.VoteRules
  alias Kantele.Communication

  # LPC `apply_condition("vote_clear", 10)`：LPC 心跳 5..14s，10 跳均值 95s；
  # EX condition/tick 固定 1s，故用 95 跳补偿（见移植计划 §9.8）。
  @vote_clear_ticks 95

  # ---- 入口 ----

  def run(conn, %{"rest" => rest}) when is_binary(rest) do
    Vote.ensure!()
    args = rest |> String.trim() |> String.split(~r/\s+/, trim: true)

    character = conn.character

    cond do
      VoteRules.underage?(character) ->
        fail(conn, "民主不是儿戏！小孩子一边玩去！\n")

      true ->
        case VoteRules.check_deprived(character) do
          {:error, :deprived} ->
            fail(conn, "你想起当初玩弄民主、被剥夺投票权的事，追悔莫及。\n")

          {:ok, character} ->
            conn = persist(conn, character)
            run_vote(conn, character, args)
        end
    end
  end

  def run(conn, _params) do
    Vote.ensure!()
    show_status(conn)
  end

  # ---- LPC vote.c:32-52 参数 / 目标 / 动议 ----

  defp run_vote(conn, character, [act_name, victim_name | _]) do
    case resolve_target(act_name, victim_name) do
      {:error, message} ->
        fail(conn, message)

      {:ok, victim, act, resolved_name} ->
        if Access.wizardp(victim) do
          fail(conn, "你要投巫师的票？\n")
        else
          handle_vote(conn, character, act, victim, resolved_name)
        end
    end
  end

  defp run_vote(conn, _character, _args) do
    fail(conn, "这神圣的一票，要想清楚了才能投。\n")
  end

  # LPC 先查第二词，找不到就交换两个词再查；动议名有效性在找到目标之后才查。
  defp resolve_target(act_name, victim_name) do
    case find_player(victim_name) do
      nil ->
        case find_player(act_name) do
          nil -> {:error, "你要投谁的票？\n"}
          victim -> resolve_act(victim, victim_name, act_name)
        end

      victim ->
        resolve_act(victim, act_name, victim_name)
    end
  end

  defp resolve_act(victim, act, victim_name) do
    if VoteRules.act?(act) do
      {:ok, victim, act, victim_name}
    else
      {:error, "你要投票干什么？\n"}
    end
  end

  # LPC `find_player()` 只找在线玩家；EX 会话 id 是随机 hex，故用名字匹配。
  defp find_player(name) when is_binary(name) do
    downcased = String.downcase(name)

    Presence.characters()
    |> Enum.find(fn character ->
      character.name == name or String.downcase(character.name) == downcased
    end)
  end

  # ---- 两个 act 文件 ----

  defp handle_vote(conn, voter, "chblk", victim, victim_name) do
    self? = voter.name == victim.name

    cond do
      self? ->
        abuse_fail(conn, voter, "你不是开玩笑吧？当心被剥夺表决权！\n")

      other_motion?(victim, "chblk") ->
        fail(conn, "要把当前的表决完成以后才可以提新的动议。\n")

      VoteRules.channel_blocked?(victim) ->
        fail(conn, "#{victim.name}的频道已经是关闭的了。\n")

      true ->
        threshold = VoteRules.threshold("chblk", VoteRules.valid_voters(), Age.mud_age(victim))

        case Vote.cast(voter.name, "chblk", victim.name, threshold) do
          {:error, :already_voted} ->
            abuse_fail(conn, voter, "一人一票！滥用表决权是要受惩罚的！\n")

          {:error, :another_motion} ->
            fail(conn, "要把当前的表决完成以后才可以提新的动议。\n")

          {:ok, result} ->
            apply_vote_result(conn, "chblk", voter, victim, victim_name, result)
        end
    end
  end

  defp handle_vote(conn, voter, "unchblk", victim, _victim_name) do
    # LPC unchblk.c 没有自投禁令：v_name 为「自己」，且不记 abuse。
    v_name = if voter.name == victim.name, do: "自己", else: victim.name

    cond do
      other_motion?(victim, "unchblk") ->
        fail(conn, "要把当前的表决完成以后才可以提新的动议。\n")

      not VoteRules.channel_blocked?(victim) ->
        fail(conn, "#{victim.name}的频道已经是打开的了。\n")

      true ->
        threshold = VoteRules.threshold("unchblk", VoteRules.valid_voters(), Age.mud_age(victim))

        case Vote.cast(voter.name, "unchblk", victim.name, threshold) do
          {:error, :already_voted} ->
            abuse_fail(conn, voter, "一人一票！滥用表决权是要受惩罚的！\n")

          {:error, :another_motion} ->
            fail(conn, "要把当前的表决完成以后才可以提新的动议。\n")

          {:ok, result} ->
            apply_vote_result(conn, "unchblk", voter, victim, v_name, result)
        end
    end
  end

  defp other_motion?(victim, act) do
    case Vote.pending(victim.name) do
      %{reason: reason} when reason != nil and reason != act -> true
      _ -> false
    end
  end

  # ---- 提案落地 / 广播 ----

  defp apply_vote_result(conn, act, voter, victim, target_name, %{passed: false, remaining: df}) do
    text =
      case act do
        "chblk" ->
          "【人民公决】#{voter.name}投票关闭#{target_name}的交谈频道，还差#{df}票。\n"

        "unchblk" ->
          "【人民公决】#{voter.name}投票打开#{target_name}的频道，还差#{df}票。\n"
      end

    announce(text)
    apply_vote_clear(victim, act)

    # 提案本身在 LPC 里没有回显（只有 all_interactive 的 vision 广播），
    # 此处给发起人一个轻量确认，避免 EX 客户端「点了没反应」。
    render(conn, CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp apply_vote_result(conn, act, voter, victim, target_name, %{passed: true}) do
    text =
      case {act, target_name} do
        {"chblk", name} ->
          "【人民公决】#{voter.name}投票关闭#{name}的交谈频道。" <>
            "#{name}的交谈频道被关闭了！\n"

        {"unchblk", "自己"} ->
          "【人民公决】#{voter.name}投票打开自己的频道。" <>
            "#{voter.name}的频道被打开了！\n"

        {"unchblk", name} ->
          "【人民公决】#{voter.name}投票打开#{name}的频道。" <>
            "#{name}的频道被打开了！\n"
      end

    announce(text)

    # LPC chblk.c:94 / unchblk.c:98：投票路径只改 chblk_on，不写/删 chblk_by。
    # 条件在下一 tick 因动议已清而静默到期（见 VoteClear）。
    topic = if act == "chblk", do: "vote/block", else: "vote/unblock"

    send(victim.pid, %Event{
      from_pid: self(),
      topic: topic,
      data: %{by: nil, clear_by: false}
    })

    render(conn, CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp apply_vote_clear(victim, act) do
    send(victim.pid, %Event{
      from_pid: self(),
      topic: "condition/apply",
      data: %{
        name: "vote_clear",
        info: %{
          "duration" => @vote_clear_ticks,
          "victim" => victim.name,
          "reason" => act
        }
      }
    })
  end

  defp announce(text) do
    Communication.announce("general", text)
  end

  # ---- 滥用 / 提示 ----

  defp abuse_fail(conn, character, message) do
    {character, result} = VoteRules.add_abuse(character)
    conn = persist(conn, character)

    text =
      if result == :deprived do
        message <> "你因为胡乱投票，投票权被暂时剥夺24小时！\n"
      else
        message
      end

    fail(conn, text)
  end

  defp persist(conn, character) do
    Records.save(character)
    put_character(conn, character)
  end

  defp fail(conn, text) do
    render(conn, CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  # ---- bare vote：EX 扩展展示 + LPC 帮助 ----

  defp show_status(conn) do
    votes = Vote.query_all_votes()

    vote_list =
      if votes == [] do
        "  （暂无进行中的投票动议）"
      else
        Enum.map(votes, fn vote ->
          "  #{vote.reason} #{vote.initiator} -> #{vote.threshold} 票中已投 #{vote.count} 票"
        end)
        |> Enum.join("\n")
      end

    text =
      "=== 投票动议列表 ===\n#{vote_list}\n" <>
        "指令格式 : vote <动议> <某人>\n\n" <>
        "chblk:   关闭某人频道，需三票以上，十个人同意或是简单多数同意，如果\n" <>
        "                       被表决的玩家14岁，那么只需要三人同意即可。\n" <>
        "unchblk: 打开某人频道，需三票以上，十五个人同意或是简单多数同意。\n"

    render(conn, CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end
end
