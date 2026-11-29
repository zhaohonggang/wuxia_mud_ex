defmodule Kantele.Npc.Guarder do
  @moduledoc """
  门派/区域守卫（对应 `feature/guarder.c`，mudren for FamilyWar）

  `permit_pass/3`：按门派/出生门派/所携带者放行判定，返回
  `{:allow}` / `{:deny, msg}`（msg 可含 $N/$n 占位由宿主渲染）。
  `check_enemy/3`：fight/kill/hit 的敌对判定，返回 `{:ignore}`（放行/驳回）
  或 `{:kill, ob_id}`（触发击杀）。

  纯函数：`my_family`/`my_name`/`guarder_msgs` 由宿主注入，`carried` 为
  携带者门派名列表。
  """

  @doc "守卫识别 (LPC: is_guarder)"
  def is_guarder?(_self), do: true

  @doc """
  放行判定 (LPC: permit_pass) full 版本。

  #810 苏星河 `suxingh.c:156-179` 在 `::permit_pass`（门派/携带者）之后追加
  自定义门：`master_id == "wuya zi"` 直放 → `combat_exp >= min_exp` →
  `min_skills` 全部达标 → 放行（并回传 sigh/say 台词由宿主广播）。
  新字段全部可选，未配置时与旧版逐字等价。
  """
  def permit_pass(opts) do
    living = Map.get(opts, :living?, true)
    my_fam = Map.get(opts, :my_family)
    fam = Map.get(opts, :guest_family)
    born_fam = Map.get(opts, :guest_born_family)
    carried = Map.get(opts, :carried_families) || []
    msgs = Map.get(opts, :msgs) || %{}

    cond do
      not living ->
        {:allow}

      # GAP #1036 LPC shang_men.c：山东商家出身且未入门派者直接放行，
      # 不进入 feature/guarder 的门派/携带/师父/经验/技能链。
      born_family_bypass?(opts, born_fam, fam) ->
        {:allow}

      born_fam == my_fam and fam != nil and fam != my_fam ->
        {:deny, Map.get(msgs, :refuse_home) || default_refuse_home(fam, my_fam)}

      my_fam != fam and my_fam != born_fam ->
        {:deny, Map.get(msgs, :refuse_other) || default_refuse_other(my_fam)}

      Enum.any?(carried, fn c -> c != fam end) ->
        {:deny, Map.get(msgs, :refuse_carry) || "你背的是谁？还不快快放下！"}

      master_bypass?(opts) ->
        allow_with_pass_msg(msgs)

      below_exp?(opts) ->
        {:deny, Map.get(msgs, :refuse_exp) || "你这种身手不要去那里，好好学本派武功。"}

      failing_skill = below_min_skill(opts) ->
        {:deny, per_skill_deny(msgs, failing_skill)}

      true ->
        allow_with_pass_msg(msgs)
    end
  end

  defp allow_with_pass_msg(msgs) do
    case Map.get(msgs, :pass) do
      lines when is_list(lines) and lines != [] -> {:allow, lines}
      text when is_binary(text) and text != "" -> {:allow, [text]}
      _ -> {:allow}
    end
  end

  defp born_family_bypass?(opts, born_fam, fam) do
    case Map.get(opts, :born_family_bypass) do
      %{} = cfg ->
        expected = Map.get(cfg, :born_family) || Map.get(cfg, "born_family")
        require_no_family = Map.get(cfg, :require_no_family) in [true, "true"]

        born_fam == expected and (not require_no_family or is_nil(fam) or fam == "")

      _ ->
        false
    end
  end

  defp master_bypass?(opts) do
    case Map.get(opts, :allow_master_ids) do
      ids when is_list(ids) and ids != [] ->
        Enum.any?(ids, &(&1 == Map.get(opts, :guest_master_id)))

      _ ->
        false
    end
  end

  defp below_exp?(opts) do
    case {Map.get(opts, :min_exp), Map.get(opts, :guest_exp, 0)} do
      {min, exp} when is_integer(min) -> (exp || 0) < min
      _ -> false
    end
  end

  defp below_min_skill(opts) do
    skills = Map.get(opts, :guest_skill_levels) || %{}

    case Map.get(opts, :min_skills) do
      levels when is_map(levels) and map_size(levels) > 0 ->
        Enum.find_value(levels, fn {skill, min} ->
          if skill_level(skills, skill) < min, do: skill, else: nil
        end)

      _ ->
        nil
    end
  end

  defp skill_level(skills, skill) when is_binary(skill) do
    Map.get(skills, skill) || Map.get(skills, String.replace(skill, "_", "-")) || 0
  end

  defp skill_level(_skills, _skill), do: 0

  defp per_skill_deny(msgs, skill) do
    denies = Map.get(msgs, :refuse_min_skills)

    per_skill =
      case {denies, skill} do
        {map, key} when is_map(map) and is_binary(key) ->
          Map.get(map, key) ||
            Map.get(map, String.replace(key, "_", "-")) ||
            Map.get(map, String.replace(key, "-", "_"))

        _ ->
          nil
      end

    per_skill || Map.get(msgs, :refuse_skill) || "你这点本事还是别乱走了。"
  end

  @doc """
  kill_enemy：守卫被攻击时呼唤帮手

  检查 coagents 列表，若守卫在 startroom 且有帮手，则返回待调用的帮手列表。
  宿主负责：加载 startroom、find coagent、调用 Coagent.start_help/1、发送消息。
  """
  def kill_enemy(opts) do
    %{
      coagents: coagents,
      startroom: startroom,
      current_room: current_room,
      enemy_id: enemy_id,
      enemy_name: enemy_name,
      enemy_in_target_room?: enemy_in_room
    } = opts

    cond do
      is_list(coagents) && length(coagents) < 1 ->
        {:no_coagents, "no coagents configured"}

      current_room != startroom ->
        {:not_at_startroom, "guarder not in startroom, skipping coagent call"}

      true ->
        helpers =
          coagents
          |> Enum.filter(fn c -> is_map(c) end)
          |> Enum.map(fn c ->
            %{
              id: Map.get(c, "id"),
              startroom: Map.get(c, "startroom"),
              target_id: enemy_id,
              target_room: current_room,
              in_target_room?: enemy_in_room
            }
          end)

        {:helpers_notified, helpers}
    end
  end

  @doc """
  `check_enemy`：按 fight/kill/hit 判定守卫是否反击。

  对应 LPC `feature/guarder.c:142-191`。返回值：

  - `{:refuse, msg}` —— LPC 里 `return 0`，**拒绝交战**并说话
  - `{:kill, enemy_id}` —— LPC 里 `me->kill_ob(ob)`，守卫反击
  - `:ignore` —— 无事发生

  LPC 原文有**四种**反应，这里都保留了：

  | 条件 | LPC | 返回 |
  |---|---|---|
  | 外门派 + `fight` | 「我现在没空」`return 0` | `{:refuse, "我现在没空"}` |
  | 外门派 + `hit`/`kill` | 「活得不耐烦了！来这里撒野？」`kill_ob` | `{:kill, id}` |
  | 同门 + `hit`/`kill` | 「你今日是要造反吗？」`kill_ob` | `{:kill, id}` |
  | 同门 + `fight` | 「找你师傅比划去」`return 0` | `{:refuse, "找你的师傅比划去"}` |
  """
  def check_enemy(opts) do
    %{my_family: my_fam, enemy_family: e_fam} = opts
    type = Map.get(opts, :type, "fight")
    enemy_id = Map.get(opts, :enemy_id)

    if e_fam != my_fam do
      case type do
        "fight" ->
          # LPC:152-157 「我现在没空」然后 return 0
          {:refuse, "我现在没空。"}

        _ ->
          # LPC:159-165 「活得不耐烦了！来这里撒野？」然后 kill_ob
          {:kill, enemy_id}
      end
    else
      case type do
        t when t in ["hit", "kill"] ->
          # LPC:170-176 「你今日是要造反吗？」然后 kill_ob
          {:kill, enemy_id}

        "fight" ->
          # LPC:178-187 找师傅比划去（apprentice 时另有一句）
          {:refuse, "找你的师傅比划去。"}

        _ ->
          :ignore
      end
    end
  end

  defp default_refuse_home(fam, my_fam),
    do: "你既然已经入了#{fam}，还来我们#{my_fam}干什么？"

  defp default_refuse_other(my_fam), do: "对不起，不是我们#{my_fam}的人不得入内！"
end
