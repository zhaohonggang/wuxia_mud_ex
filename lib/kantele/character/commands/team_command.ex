defmodule Kantele.Character.TeamCommand do
  @moduledoc """
  队伍（cmds/std/team.c）：`team <子命令>` / `组队 <子命令>`

  子命令：with 邀请、accept 接受、refuse 拒绝、dismiss 解散/离开、kick 踢出、
  talk 队伍会话、list 名单、form 阵形、kill 全队攻击、swear 结义（LPC 全量）。

  Batch 6 在 Kantele 架构内的落地：
  - 队伍结构存 `meta.team`（运行态），成员间直接 pid 通信
  - `with`/`kill` 需要房间内解析目标 → 走 Room 事件
  - 队长移动自动带队员跟随（见 MoveEvent）
  - 击杀经验分享（见 CombatEvent.enemy_died 钩子）
  """

  use Kalevala.Character.Command

  alias Kalevala.Event
  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Presence
  alias Kantele.Character.Team

  def run(conn, %{"rest" => rest}) do
    rest = String.trim(rest || "")

    case parse_cmd(rest) do
      {:ok, "", nil} ->
        list_team(conn)

      {:ok, verb, arg} ->
        dispatch(conn, verb, arg)

      :error ->
        conn
        |> render(CommandView, "text", %{text: "你要发什么队伍命令？\n"})
        |> prompt(CommandView, "prompt", %{})
    end
  end

  def run(conn, _params), do: run(conn, %{"rest" => ""})

  defp parse_cmd("") do
    {:ok, "", nil}
  end

  defp parse_cmd(rest) do
    case String.split(rest, ~r/\s+/, parts: 2) do
      [verb, arg] -> {:ok, verb, arg}
      [verb] -> {:ok, verb, nil}
    end
  end

  defp dispatch(conn, verb, arg) do
    case verb do
      "with" ->
        invite(conn, arg)

      "accept" ->
        accept(conn)

      "refuse" ->
        refuse(conn)

      "dismiss" ->
        dismiss(conn)

      "kick" ->
        kick(conn, arg)

      "talk" ->
        talk(conn, arg)

      "say" ->
        talk(conn, arg)

      "list" ->
        list_team(conn)

      "form" ->
        form(conn, arg)

      "kill" ->
        kill(conn, arg)

      "swear" ->
        swear(conn, arg)

      _ ->
        conn
        |> render(CommandView, "text", %{text: "你要发什么队伍命令？\n"})
        |> prompt(CommandView, "prompt", %{})
    end
  end

  # ---- 邀请 / 接受 / 拒绝 ----

  # LPC team/with.c 守卫：
  #   1. arg 为空或目标不在同房间 / 非 living / 非角色 / 是自己 → "你想和谁成为伙伴？"
  #   2. 无队伍或是队伍领袖才能邀请；非领袖有队伍 → "只有队伍领袖可以邀请别人加入。"
  #   3. 队伍已达 12 人 → "你这个队伍里面的人实在是太多了，大家都照顾不过来了。"
  def invite(conn, target, online_fun) when is_binary(target) and target != "" do
    sender = conn.character
    online = online_fun.()

    target_char =
      Enum.find(online, fn c ->
        c.name == target && c.room_id == sender.room_id
      end)

    team = Map.get(sender.meta, :team)

    cond do
      is_nil(target_char) or target_char.id == sender.id ->
        render_text(conn, "你想和谁成为伙伴？\n")

      not is_nil(team) and not Team.leader?(team, sender.pid) ->
        render_text(conn, "只有队伍领袖可以邀请别人加入。\n")

      not is_nil(team) and length(team.members) >= 12 ->
        render_text(conn, "你这个队伍里面的人实在是太多了，大家都照顾不过来了。\n")

      true ->
        conn
        |> event("team/invite", %{name: target})
        |> assign(:prompt, false)
    end
  end

  def invite(conn, target) when is_binary(target) and target != "" do
    invite(conn, target, &Presence.characters/0)
  end

  def invite(conn, _target), do: render_text(conn, "你想和谁成为伙伴？\n")

  defp accept(conn) do
    case Map.get(conn.character.meta, :team_pending) do
      nil ->
        render_text(conn, "你现在并没有收到任何队伍邀请。\n")

      leader ->
        send(leader.pid, %Event{
          from_pid: self(),
          topic: "team/accept",
          data: %{accepter: Team.ref(conn.character)}
        })

        assign(conn, :prompt, false)
    end
  end

  defp refuse(conn) do
    case Map.get(conn.character.meta, :team_pending) do
      nil ->
        render_text(conn, "你现在并没有收到任何队伍邀请。\n")

      leader ->
        send(leader.pid, %Event{
          from_pid: self(),
          topic: "team/refuse",
          data: %{accepter: Team.ref(conn.character)}
        })

        character = conn.character

        conn
        |> put_character(%{character | meta: %{character.meta | team_pending: nil}})
        |> render_text("#{leader.name}的邀请已被你拒绝。\n")
    end
  end

  # ---- 解散 / 离开 / 踢出 ----

  defp dismiss(conn) do
    case Map.get(conn.character.meta, :team) do
      nil ->
        render_text(conn, "你现在并没有参加任何队伍。\n")

      team ->
        character = conn.character

        if Team.leader?(team, character.pid) do
          notify_all(team, character.pid, "team/disband", %{leader_name: character.name})
          conn |> clear_own_team |> render_text("你将队伍解散了。\n")
        else
          notify_all(team, character.pid, "team/member-left", %{
            member_id: character.id,
            member_name: character.name
          })

          conn
          |> clear_own_team
          |> render_text("你脱离了你的队伍。\n")
        end
    end
  end

  defp kick(conn, target) when is_binary(target) and target != "" do
    case Map.get(conn.character.meta, :team) do
      nil ->
        render_text(conn, "你现在并没有参加任何队伍。\n")

      team ->
        character = conn.character

        cond do
          not Team.leader?(team, character.pid) ->
            render_text(conn, "只有队伍领袖可以踢人。\n")

          true ->
            case Enum.find(team.members, &name_match?(&1, target)) do
              nil ->
                render_text(conn, "队伍里没有 #{target}。\n")

              member ->
                notify_all(team, character.pid, "team/member-left", %{
                  member_id: member.id,
                  member_name: member.name
                })

                if Process.alive?(member.pid) do
                  send(member.pid, %Event{from_pid: self(), topic: "team/kicked", data: %{}})
                end

                assign(conn, :prompt, false)
            end
        end
    end
  end

  defp kick(conn, _), do: render_text(conn, "踢谁？\n")

  # ---- 会话 ----

  # LPC team/talk.c：无 arg 缺省为 "..."，message("team", …) 广播全队。
  defp talk(conn, nil), do: talk(conn, "...")

  defp talk(conn, text) when is_binary(text) and text != "" do
    case Map.get(conn.character.meta, :team) do
      nil ->
        render_text(conn, "你现在并没有和别人组成队伍。\n")

      team ->
        character = conn.character

        if Process.alive?(character.pid) do
          send(character.pid, %Event{
            from_pid: self(),
            topic: "team/talk",
            data: %{from_name: character.name, text: text}
          })
        end

        notify_all(team, character.pid, "team/talk", %{from_name: character.name, text: text})
        assign(conn, :prompt, false)
    end
  end

  defp talk(conn, _), do: render_text(conn, "队伍会话格式：team talk <讯息>。\n")

  # ---- 名单 ----

  defp list_team(conn) do
    case Map.get(conn.character.meta, :team) do
      nil ->
        render_text(conn, "你现在并没有参加任何队伍。\n")

      team ->
        alive = Team.alive_members(team)
        names = Enum.map_join(alive, "\n  ", &("- " <> &1.name))
        formation = if Map.get(team, :formation), do: "（阵形：#{team.formation}）", else: ""
        leader_name = leader_name(team)
        render_text(conn, "你现在队伍中的成员有：\n  #{names}#{formation}\n队长：#{leader_name}\n")
    end
  end

  # ---- 阵形 ----
  #
  # LPC cmds/std/team/form.c 全量对齐（17 行）：
  #   1. !pointerp(query_team()) || !is_team_leader() → "你必须是一个队伍的领袖才能组织阵形。"
  #   2. !query_skill(arg, 1) → "这种阵形你没学过。"
  #   3. SKILL_D(arg)->form_array(me) —— **LPC 死代码**：
  #      kungfu/skill/fanliangyi-dao.c:68-201 的 form_array 被 /* */ 整块注释，
  #      makearray.c:12 的 form_array 同为 // 注释。LPC 原版 team form 实际
  #      调用不存在的方法，无成功路径。
  # EX：守卫 1-2 逐条对齐；成功分支设 team.formation + 广播（EX 扩展，ex≥lpc）。
  #     真实组阵功能由 `perform fanliangyi-dao/makearray` 提供（已完整移植，
  #     见 Makearray.run/1 + FanliangyiEvent.array/2），不走本命令。

  defp form(conn, array) when is_binary(array) and array != "" do
    case Map.get(conn.character.meta, :team) do
      nil ->
        render_text(conn, "你必须是一个队伍的领袖才能组织阵形。\n")

      team ->
        character = conn.character

        cond do
          not Team.leader?(team, character.pid) ->
            render_text(conn, "你必须是一个队伍的领袖才能组织阵形。\n")

          Kantele.Character.Stats.skill(character.meta.stats, array) == 0 ->
            render_text(conn, "这种阵形你没学过。\n")

          true ->
            notify_all(team, character.pid, "team/formation", %{formation_name: array})
            render_text(conn, "你将全队组成了「#{array}」阵形。\n")
        end
    end
  end

  defp form(conn, _), do: render_text(conn, "队伍阵形格式：team form <阵法>。\n")

  # ---- 全队攻击 ----

  defp kill(conn, target) when is_binary(target) and target != "" do
    case Map.get(conn.character.meta, :team) do
      nil ->
        render_text(conn, "你这个队伍中现在没有别人，想出手就直接下 kill 命令吧。\n")

      team ->
        character = conn.character

        if Team.leader?(team, character.pid) do
          conn
          |> event("team/attack", %{name: target, team: Team.alive_members(team)})
          |> assign(:prompt, false)
        else
          render_text(conn, "只有队伍的领袖才能下命令攻击别人。\n")
        end
    end
  end

  defp kill(conn, _), do: render_text(conn, "你想率领队伍攻击谁？\n")

  # ---- 结义（LPC cmds/std/team/swear.c 全量移植）----
  #
  # LPC main/2 守卫顺序：
  #   1. 不在队伍 → "你现在并不在队伍中啊。"
  #   2. 非队长 → "只有队伍的领袖才能发话，你先闭嘴。"
  #   3. arg 空 → "结义前先想好一个名字吧！"
  #   4. 队伍除自己外无人 → "你这个队伍中现在没有别人，结什么义？"
  #   5. pending/team_doing 且 != "swear" → "你还是等目前队伍中的提议结束了再说吧。"
  #   6. arg == "cancel" → 取消分支
  #   7. 已有 pending/team_swear（mapp）→ "你正倡议大家结义呢！..."
  #   8. 威望四档（<1000/<10000/<20000/<50000 各自文案，全为拒绝，门槛 50000）
  #   9. 名字：strlen>12 太长 / <4 太短 / !is_chinese 请用中文 / valid_new_league
  #   10. 全队校验（同房间/living/playerp/not fighting/无 league）→ 房间层
  #
  # EX 分层：命令层做队长自身守卫（1-9）；全队校验、双向确认状态机与
  #   rumor 广播放房间层（TeamSwearEvent）+ 角色事件层（TeamEvent）。
  #   旧简易版 weiwang<20000 直接建盟是缺口，门槛已纠正为 50000。

  defp swear(conn, nil), do: render_text(conn, "结义前先想好一个名字吧！\n")

  defp swear(conn, name) when is_binary(name) and name == "",
    do: render_text(conn, "结义前先想好一个名字吧！\n")

  defp swear(conn, name) when is_binary(name) do
    character = conn.character
    team = Map.get(character.meta, :team)

    cond do
      is_nil(team) ->
        render_text(conn, "你现在并不在队伍中啊。\n")

      not Team.leader?(team, character.pid) ->
        render_text(conn, "只有队伍的领袖才能发话，你先闭嘴。\n")

      String.downcase(String.trim(name)) == "cancel" ->
        cancel_swear(conn)

      team_doing_conflict?(character) ->
        render_text(conn, "你还是等目前队伍中的提议结束了再说吧。\n")

      PlayerMeta.get_temp(character.meta, "pending/team_swear") != nil ->
        render_text(conn, "你正倡议大家结义呢！还是等大家回应吧。\n")

      true ->
        weiwang = Map.get(character.meta.stats || %{}, :weiwang, 0) || 0

        cond do
          weiwang < 1000 ->
            render_text(conn, "你在江湖上无籍籍之名，也来附这风雅？\n")

          weiwang < 10_000 ->
            render_text(conn, "你这点名望还不够振臂一呼，聚帮结众，还是以后再说吧。\n")

          weiwang < 20_000 ->
            render_text(conn, "你现在在江湖上也算是有些名头了，可惜还是不够。\n")

          weiwang < 50_000 ->
            render_text(
              conn,
              "你再努力努力提升自己的威望，能够聚义结盟的日子也不远了。\n"
            )

          true ->
            validate_swear_name(conn, team, name)
        end
    end
  end

  defp swear(conn, _), do: render_text(conn, "结义前先想好一个名字吧！\n")

  # LPC t -= ({0})：成员数组剔除 nil；房间快照读不到 meta.team（Trim 未保留），
  # 故随事件带上成员 ref，房间层据此做全队校验与逐人转发。
  defp team_member_refs(team) do
    team.members
    |> Enum.reject(&is_nil/1)
    |> Enum.map(fn m -> %{id: m.id, pid: m.pid, name: m.name} end)
  end

  # 名字长度按 LPC strlen（字节）：GBK 每汉字 2 字节，4-12 字节 = 2-6 汉字。
  # EX 存 UTF-8，grapheme 数 ×2 与 LPC 字节口径对齐（记录于迁移计划）。
  defp validate_swear_name(conn, team, name) do
    pure_name = String.trim(name)
    lpc_len = pure_name |> String.graphemes() |> length() |> Kernel.*(2)

    cond do
      lpc_len > 12 ->
        render_text(conn, "你这个名字太长了。\n")

      lpc_len < 4 ->
        render_text(conn, "你这个名字太短了。\n")

      not chinese_name?(pure_name) ->
        render_text(conn, "请你用中文起名字。\n")

      true ->
        case Kantele.League.valid_new_league(pure_name) do
          nil ->
            # 全队校验 + 双向确认交给房间层；带名字与成员 ref 发起。
            # 注意：队伍除自己外无人（LPC sizeof(t)<1）由房间层结合成员列表判定。
            conn
            |> event("team_swear/start", %{
              phase: "start",
              name: pure_name,
              pure_name: pure_name,
              members: team_member_refs(team)
            })
            |> assign(:prompt, false)

          err ->
            render_text(conn, err)
        end
    end
  end

  defp chinese_name?(name) do
    graphemes = String.graphemes(name)

    length(graphemes) > 0 and Enum.all?(graphemes, &Regex.match?(~r/^\p{Han}$/u, &1))
  end

  defp team_doing_conflict?(character) do
    case PlayerMeta.get_temp(character.meta, "pending/team_doing") do
      nil -> false
      "swear" -> false
      _ -> true
    end
  end

  # LPC cancel 分支：有 pending/team_swear → 清 + 房间 vision + 清 team_doing；
  # 否则 "你现在并没有倡议大家结义啊！"（仍无条件清 team_doing）。
  defp cancel_swear(conn) do
    character = conn.character

    case PlayerMeta.get_temp(character.meta, "pending/team_swear") do
      nil ->
        meta = PlayerMeta.delete_temp(character.meta, "pending/team_doing")

        put_character(conn, %{character | meta: meta})
        |> render_text("你现在并没有倡议大家结义啊！\n")

      _pending ->
        meta =
          character.meta
          |> PlayerMeta.delete_temp("pending/team_swear")
          |> PlayerMeta.delete_temp("pending/team_doing")

        conn = put_character(conn, %{character | meta: meta})

        conn
        |> event("team_swear/cancel", %{})
        |> render_text("你取消和大家结义的念头。\n")
    end
  end

  # ---- helpers ----

  defp notify_all(team, self_pid, topic, data) do
    Enum.each(team.members, fn member ->
      if member.pid != self_pid && Process.alive?(member.pid) do
        send(member.pid, %Event{from_pid: self(), topic: topic, data: data})
      end
    end)
  end

  defp clear_own_team(conn) do
    character = conn.character
    put_character(conn, %{character | meta: %{character.meta | team: nil, team_pending: nil}})
  end

  defp leader_name(team) do
    case Enum.find(team.members, &(&1.pid == team.leader_pid)) do
      nil -> "未知"
      leader -> leader.name
    end
  end

  defp name_match?(member, name) do
    member.name == name || String.starts_with?(member.name, name)
  end

  defp render_text(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end
end
