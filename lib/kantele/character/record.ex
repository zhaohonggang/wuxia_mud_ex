defmodule Kantele.Character.Record do
  @moduledoc """
  游戏记录：LPC `cmds/usr/record.c` 的纯函数层。

  只负责「从 EX 角色真实数据读取计数器 → 生成与 LPC 逐字对齐的输出文本」，
  不做权限判定、不发事件（那些在 `RecordCommand`）。

  ## 计数器来源（EX 实际落点，不造假数据）

  LPC 用 `query_entire_dbase()` 的扁平/嵌套键；EX 分散在：

  | LPC 键 | EX 落点 |
  |---|---|
  | `birthgift/*` | `meta.env` 平铺字符串键 `birthgift/<age>` |
  | `state/pray` | `meta.env["state/pray"]` |
  | `mark/*` | `meta.marks`（键名可能与 LPC 不同，见 `@mark_keys`） |
  | `state/quest` / `mirror` | `meta.stats.quest_count` / `meta.stats.mirror_count`（Quest 状态）回落 |
  | `state/challenge[_win]` | `meta.marks["state/challenge[_win]"]` |
  | `state/pk[_win]` / `puzzle` / `fish` / `hunt` / `zhenjiu` / `sleep` / `go` / `beg` | `meta.marks` 同形键（R3 行为侧补写） |
  | `over_quest/liandan_quest` | `meta.env["over_quest/liandan_quest"]` |
  | `thief` | `character.attributes["thief"]` |

  任何键缺省都返回 0（与 LPC `sprintf %d` 对 nil 的行为一致）；
  未建模的计数器在 `@unmodeled` 标注，输出仍为 0（LPC 亦如此），
  但以文档/测试说明「该计数器无行为侧写入」，不把 0 当真实数据。
  """

  @hic "\e[1;36m"
  @hiy "\e[1;33m"
  @hiw "\e[1;37m"
  @nor "\e[0m"

  @sep @hic <> "≡" <> @hiy <> String.duplicate("-", 64) <> @hic <> "≡\n" <> @nor
  @tail "……更多游戏记录完善中……"

  # mark/* → meta.marks 键映射（LPC 键 => EX 实际键；同名即恒等）。
  # 历史 EX 键名有差异，逐项显式列出，不直接改历史数据。
  @mark_keys %{
    "job_smith" => "mark/job_smith",
    "job_copy" => "mark/job_copy",
    "job_sew" => "mark/job_sew",
    "job_cook" => "job_cook",
    "job_peiyao" => "mark/job_peiyao",
    "job_zhonghua" => "job_zhonghua",
    "guofu_job" => "mark/guofu_job",
    "job_mine1" => "state/job_mine1",
    "job_transit1" => "state/job_transit1",
    "job_mine2" => "state/job_mine2",
    "job_transit2" => "state/job_transit2"
  }

  # 无行为侧写入的计数器（审计用；输出仍为 0，与 LPC 缺省一致）。
  # R3 已补齐：hunt / sleep / beg（对应行为已在 EX 存在，写 meta.marks）。
  @unmodeled [
    "job_zhonghua",
    "job_mine1",
    "job_transit1",
    "job_mine2",
    "job_transit2",
    "pk",
    "pk_win",
    "puzzle",
    "fish",
    "zhenjiu",
    "liandan_quest",
    "go"
  ]

  @doc "仍无行为侧写入的 LPC 计数器键（审计/测试用）"
  def unmodeled, do: @unmodeled

  @doc """
  生成记录全文（`character` 为被查看者，`self?` 决定抬头用「你」还是姓名）。

  `viewer` 用于丐帮分支判定 —— LPC 用 `me->query("family/family_name")`（查看者），
  不是被查看者；这里保持一致。
  """
  def build(character, viewer, self?) do
    head = if self?, do: "你", else: to_string(character.name || "")
    values = values(character)

    [
      head <> "的游戏记录如下：\n",
      @sep,
      hiw(" 生日礼物领取次数：#{values.birthgift} 次\n"),
      hiw(" 扬州武庙祈福次数：#{values.pray} 次\n"),
      "\n",
      two_col("打铁次数：#{values.job_smith} 次", "抄书次数：#{values.job_copy} 次")
    ]
    |> Kernel.++(
      if(values.female,
        do: [two_col("裁缝次数：#{values.job_sew} 次", "炒菜次数：#{values.job_cook} 次")],
        else: []
      )
    )
    |> Kernel.++([
      two_col("磨药次数：#{values.job_peiyao} 次", "种花次数：#{values.job_zhonghua} 次"),
      hiw(" 郭府打工次数：#{values.guofu_job} 次\n"),
      two_col("采石次数：#{values.job_mine1} 次", "采石送货次数：#{values.job_transit1} 次"),
      two_col("采矿次数：#{values.job_mine2} 次", "采矿送货次数：#{values.job_transit2} 次"),
      "\n",
      hiw(" 师门任务完成次数：#{values.quest} 次\n"),
      hiw(" 宝镜任务完成次数：#{values.mirror} 次\n"),
      hiw(" 江湖挑战接受次数：#{values.challenge} 次，获胜：#{values.challenge_win} 次\n"),
      hiw(" 屠人大赛参加次数：#{values.pk} 次，获胜：#{values.pk_win} 次\n"),
      hiw(" 支线解迷数量：#{values.puzzle} 次\n"),
      "\n",
      hiw(" 钓鱼次数：#{values.fish} 次\n"),
      hiw(" 打猎次数：#{values.hunt} 次\n"),
      hiw(" 行医次数：#{values.zhenjiu} 次\n"),
      hiw(" 炼丹次数：#{values.liandan_quest} 次\n"),
      "\n",
      hiw(" 偷窃次数：#{values.thief} 次\n"),
      hiw(" 睡觉次数：#{values.sleep} 次\n"),
      hiw(" 移动距离：#{values.go * 5} 米\n"),
      "\n"
    ])
    |> Kernel.++(if(beggar?(viewer), do: [hiw(" 乞讨成功次数：#{values.beg} 次\n")], else: []))
    |> Kernel.++([@sep])
    |> Enum.join()
  end

  @doc "末尾 cecho 文案（client echo）"
  def tail, do: @tail

  @doc "从角色真实数据抽取所有计数器"
  def values(character) do
    marks = marks(character)
    env = env(character)

    %{
      birthgift: birthgift_count(env),
      pray: int(env, "state/pray"),
      job_smith: int(marks, @mark_keys["job_smith"]),
      job_copy: int(marks, @mark_keys["job_copy"]),
      job_sew: int(marks, @mark_keys["job_sew"]),
      job_cook: int(marks, @mark_keys["job_cook"]),
      job_peiyao: int(marks, @mark_keys["job_peiyao"]),
      job_zhonghua: int(marks, @mark_keys["job_zhonghua"]),
      guofu_job: int(marks, @mark_keys["guofu_job"]),
      job_mine1: int(marks, @mark_keys["job_mine1"]),
      job_transit1: int(marks, @mark_keys["job_transit1"]),
      job_mine2: int(marks, @mark_keys["job_mine2"]),
      job_transit2: int(marks, @mark_keys["job_transit2"]),
      quest: quest_count(character, marks, env),
      mirror: mirror_count(character, marks, env),
      challenge: int(marks, "state/challenge"),
      challenge_win: int(marks, "state/challenge_win"),
      pk: int(marks, "state/pk"),
      pk_win: int(marks, "state/pk_win"),
      puzzle: int(marks, "state/puzzle"),
      fish: int(marks, "state/fish"),
      hunt: int(marks, "state/hunt"),
      zhenjiu: int(marks, "state/zhenjiu"),
      liandan_quest: int(env, "over_quest/liandan_quest"),
      thief: int(character.attributes || %{}, "thief"),
      sleep: int(marks, "state/sleep"),
      go: int(marks, "state/go"),
      beg: int(marks, "state/beg"),
      female: gender(character) == "女性"
    }
  end

  # ---- 私有 ----

  defp hiw(text), do: @hiw <> text

  # LPC sprintf("%-30s%-20s")：两列各左对齐到 30/20 列。
  # Elixir String.pad_trailing 按 grapheme 计宽，中文按 1 列；与 MudOS 的
  # 字节/显示宽度口径不同，但本仓库其它命令（alias/top/shop 视图）同用 grapheme，
  # 保持项目内一致。
  defp two_col(left, right) do
    hiw(" " <> String.pad_trailing(left, 30) <> String.pad_trailing(right, 20) <> "\n")
  end

  defp marks(character), do: Map.get(character.meta || %{}, :marks) || %{}
  defp env(character), do: Map.get(character.meta || %{}, :env) || %{}
  defp stats(character), do: Map.get(character.meta || %{}, :stats) || %{}

  defp int(map, key) when is_map(map) do
    # 多数 EX 计数器键是字符串（与 LPC 同形）；少数 env 值用 atom 键。
    # 不用 String.to_atom 以免动态创建 atom；已知 atom 键白名单查表。
    value = Map.get(map, key) || Map.get(map, atom_key(key))

    case value do
      n when is_integer(n) -> n
      n when is_float(n) -> trunc(n)
      _ -> 0
    end
  end

  defp int(_, _), do: 0

  # 需要兼容 atom 键的已知 key（出生/gender 等历史写法）；其余恒 nil。
  @atom_keys %{
    "state/pray" => :"state/pray",
    "state/quest" => :"state/quest",
    "state/mirror" => :"state/mirror",
    "over_quest/liandan_quest" => :"over_quest/liandan_quest"
  }

  defp atom_key(key), do: Map.get(@atom_keys, key)

  defp birthgift_count(env) do
    Enum.count(env, fn
      {key, val} when is_binary(key) ->
        String.starts_with?(key, "birthgift/") and truthy?(val)

      {key, val} when is_atom(key) ->
        String.starts_with?(Atom.to_string(key), "birthgift/") and truthy?(val)

      _ ->
        false
    end)
  end

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(""), do: false
  defp truthy?(_), do: true

  # LPC 缺省回落：state/quest 为空 → quest_count；state/mirror 为空 → mirror_count。
  # EX 真实落点：quest_count 在 meta.quests.quest_count（或 env 镜像），
  # mirror_count 在 meta.stats 的动态键 :mirror_count（或 env 镜像）。
  defp quest_count(character, marks, env) do
    explicit = int(marks, "state/quest")

    if explicit != 0 do
      explicit
    else
      env_value = int(env, "state/quest")

      if env_value != 0 do
        env_value
      else
        quests = Map.get(character.meta || %{}, :quests) || %{}
        quest_count = Map.get(quests, :quest_count) || 0
        stats_count = Map.get(stats(character), :quest_count) || 0
        max(quest_count, stats_count)
      end
    end
  end

  defp mirror_count(character, marks, env) do
    explicit = int(marks, "state/mirror")

    if explicit != 0 do
      explicit
    else
      env_value = int(env, "state/mirror")

      if env_value != 0 do
        env_value
      else
        Map.get(stats(character), :mirror_count) || 0
      end
    end
  end

  defp gender(character) do
    env = env(character)

    Map.get(env, :gender) || Map.get(env, "gender") ||
      Map.get(character.meta || %{}, :gender) || ""
  end

  defp beggar?(character) do
    case Map.get(character.meta || %{}, :family) do
      family when is_map(family) -> Kantele.Character.Family.name(family) == "丐帮"
      _ -> false
    end
  end
end
