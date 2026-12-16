defmodule Kantele.Character.EnableCommand do
  @moduledoc """
  技能映射命令：`enable|jifa [<技能种类> <技能名称>|none|?]`

  对应 LPC `cmds/skill/enable.c`：无参列当前映射、? 列可映射种类、
  两段式 `enable <usage> <skill>` 设置映射（含 `none` 取消）。

  守卫序照 LPC main/2：sscanf 两段 → valid_types 校验 → none 分支 →
  `map_to==ski` 基础技能拦截 → 已映射同技能 → `query_skill(map_to)<1`
  → `query_skill(ski)<1` → `valid_enable`。尾段 magic→`jingli=0`、
  force→`neili=0`（改用另一系须重新锻练）。LPC 的 `reset_action()` 在
  EX 无独立落点：战斗管线每次攻击按当前 `mapped` 现查特技（见
  `Stats.effective/3`），取消/切换映射下次攻击自然生效，等价。
  """

  use Kalevala.Character.Command

  import Kalevala.Character.Conn, only: [put_character: 2, render: 3, render: 4, prompt: 4]

  alias Kantele.Character.CommandView
  alias Kantele.Character.Combat
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.Combat.Skills

  # LPC ansi.h 的 HIW/HIR/HIG/NOR（高亮白/亮红/亮绿/复位）
  @hiw "\e[1;37m"
  @hir "\e[1;31m"
  @hig "\e[1;32m"
  @nor "\e[0m"

  # LPC enable.c valid_types（24 类，键序与原文一致，裸列表按此序迭代）
  @valid_types [
    {"unarmed", "拳脚"},
    {"sword", "剑法"},
    {"blade", "刀法"},
    {"staff", "杖法"},
    {"hammer", "锤法"},
    {"club", "棍法"},
    {"throwing", "暗器"},
    {"force", "内功"},
    {"parry", "招架"},
    {"dodge", "轻功"},
    {"magic", "法术"},
    {"whip", "鞭法"},
    {"dagger", "短兵"},
    {"finger", "指法"},
    {"hand", "手法"},
    {"cuff", "拳法"},
    {"claw", "爪法"},
    {"strike", "掌法"},
    {"medical", "医术"},
    {"poison", "毒技"},
    {"cooking", "厨艺"},
    {"chuixiao-jifa", "吹萧"},
    {"guzheng-jifa", "古筝"},
    {"tanqin-jifa", "弹琴"}
  ]

  # LPC CHINESE_D dict（技能 id → 中文名）本地抄录：EX 无全局字典面，
  # 此表覆盖基本用法（与 Closed/Research 两处本地表同源合并）与常见
  # 特技；未命中回落 id（closed.ex 同款降级惯例）。
  @skill_chinese %{
    "force" => "内功",
    "sword" => "剑法",
    "blade" => "刀法",
    "staff" => "杖法",
    "whip" => "鞭法",
    "club" => "棍法",
    "hammer" => "锤法",
    "spear" => "枪法",
    "dagger" => "短兵",
    "throwing" => "暗器",
    "finger" => "指法",
    "claw" => "爪法",
    "hand" => "手法",
    "cuff" => "拳法",
    "strike" => "掌法",
    "leg" => "腿法",
    "unarmed" => "拳脚",
    "dodge" => "轻功",
    "parry" => "招架",
    "magic" => "法术",
    "medical" => "医术",
    "poison" => "毒技",
    "cooking" => "厨艺",
    "literate" => "读书",
    "lance" => "枪法",
    "fist" => "拳法",
    "liuxin-jian" => "柳心剑法",
    "liuxi-neigong" => "柳溪内功",
    "martial-cognize" => "武学修养"
  }

  def run(conn, %{"rest" => rest}) do
    case String.split(String.trim(rest || "")) do
      [] -> list_mapped(conn)
      ["?"] -> list_types(conn)
      [ski, map_to | _rest] -> enable_skill(conn, ski, map_to)
      _one -> format_error(conn)
    end
  end

  def run(conn, %{"usage" => usage, "skill" => skill}) do
    enable_skill(conn, usage, skill)
  end

  def run(conn, _params), do: list_mapped(conn)

  def run_bare(conn, _params), do: list_mapped(conn)

  # ---------------------------------------------------------------------------
  # 无参：列当前映射（LPC enable.c:44-68）
  # ---------------------------------------------------------------------------

  defp list_mapped(conn) do
    character = conn.character
    stats = character.meta.stats
    mapped = stats.mapped || %{}

    if map_size(mapped) == 0 do
      fail(conn, "你现在没有使用任何特殊技能。\n")
    else
      msg =
        Enum.reduce(@valid_types, "以下是你目前使用中的特殊技能。\n", fn {usage, usage_cn}, acc ->
          mapped_line(acc, usage, usage_cn, mapped, stats, character)
        end)

      render_text(conn, msg)
    end
  end

  # LPC 列 DEFINED 者才输出，且 query_skill(usage)==0 跳过（LPC:54-58）
  defp mapped_line(acc, usage, usage_cn, mapped, stats, character) do
    case Map.get(mapped, usage) do
      nil ->
        acc

      skill_id ->
        if Stats.skill(stats, usage) == 0,
          do: acc,
          else: line_for(acc, usage, usage_cn, skill_id, stats, character)
    end
  end

  # LPC 行格式：sprintf("  %-20s： %-20s  有效等级：%s%3d\n" NOR, ...)
  # %-20s 在 LPC 驱动按字节计宽；中文 3 字节一字，Elixir String.pad 用
  # 字形宽——取每列 pad 到 20 字形宽近似（英文 id 列与数字列口径一致）。
  defp line_for(acc, usage, usage_cn, skill_id, stats, character) do
    modify = apply_of(character, usage)

    color =
      cond do
        modify == 0 -> ""
        modify > 0 -> "\e[1;36m"
        true -> "\e[1;31m"
      end

    left = String.pad_trailing(usage_cn <> " (" <> usage <> ")", 20)
    right = String.pad_trailing(to_chinese(skill_id), 20)

    acc <>
      "  #{left}： #{right}  有效等级：#{color}#{format_level(Stats.effective(stats, usage, Combat.effective_applies(character.meta.combat)))}\n#{@nor}"
  end

  defp format_level(level), do: level |> to_string() |> String.pad_leading(3)

  # ---------------------------------------------------------------------------
  # enable ?：列可用种类（LPC enable.c:71-79，sort_array strcmp）
  # ---------------------------------------------------------------------------

  defp list_types(conn) do
    msg =
      @valid_types
      |> Enum.sort_by(fn {usage, _cn} -> usage end)
      |> Enum.reduce("以下是可以使用特殊技能的种类：\n", fn {usage, cn}, acc ->
        acc <> "  #{cn} (#{usage})\n"
      end)

    render_text(conn, msg)
  end

  # ---------------------------------------------------------------------------
  # 两段式（LPC enable.c:81-132）
  # ---------------------------------------------------------------------------

  defp enable_skill(conn, ski, map_to) do
    character = conn.character

    cond do
      not valid_usage?(ski) ->
        fail(conn, "没有这个技能种类，用 enable ? 可以查看有哪些种类。\n")

      map_to == "none" ->
        disable_skill(conn, ski)

      map_to == ski ->
        fail(conn, "「#{to_chinese(ski)}」是所有#{valid_cn(ski)}的基础，不需要 enable。\n")

      Stats.mapped(character.meta.stats, ski) == map_to ->
        fail(conn, "你现在正激发这种技能呢。\n")

      Stats.skill(character.meta.stats, map_to) < 1 ->
        fail(conn, "你不会这种技能。\n")

      Stats.skill(character.meta.stats, ski) < 1 ->
        fail(conn, "你还不会半点#{to_chinese(ski)}呢。\n")

      not valid_enable_of(map_to, ski, character) ->
        fail(conn, "这个技能不能当成这种用途。\n")

      true ->
        apply_mapping(conn, ski, map_to)
    end
  end

  defp apply_mapping(conn, ski, map_to) do
    character = conn.character
    stats = character.meta.stats

    mapped = Map.put(stats.mapped || %{}, ski, map_to)
    stats = %{stats | mapped: mapped}

    # LPC me->map_skill + reset_action：EX 按需现查 mapped，等价生效（见 moduledoc）
    character = %{character | meta: %{character.meta | stats: stats}}

    {character, tail} =
      case ski do
        # LPC: set("jingli", 0) + receive_damage("jing", 0) 夹值
        "magic" ->
          vitals = %{character.meta.vitals | jingli: 0}
          {%{character | meta: %{character.meta | vitals: vitals}}, "\n你改用另一种法术系，精力必须重新锻练。\n"}

        # LPC: set("neili", 0) + receive_damage("qi", 0) 夹值
        "force" ->
          vitals = %{
            character.meta.vitals
            | neili: 0,
              qi: min(character.meta.vitals.qi, character.meta.vitals.max_qi)
          }

          {%{character | meta: %{character.meta | vitals: vitals}}, "\n你改用另一种内功，内力必须重新锻练。\n"}

        _ ->
          {character, ""}
      end

    Records.save(character)

    header =
      @hiw <>
        "你从现在起用" <>
        @hir <>
        to_chinese(map_to) <>
        @hiw <> "作为" <> @hig <> to_chinese(ski) <> @hiw <> "的特殊技能。\n" <> @nor

    conn
    |> put_character(character)
    |> render(CommandView, "text", %{text: header <> tail})
    |> prompt(CommandView, "prompt", %{})
  end

  # LPC enable.c:87-94：map_skill(ski) 取消（无参调用清映射）+ reset_action
  defp disable_skill(conn, ski) do
    character = conn.character
    mapped = Map.delete(character.meta.stats.mapped || %{}, ski)
    stats = %{character.meta.stats | mapped: mapped}
    character = %{character | meta: %{character.meta | stats: stats}}

    Records.save(character)

    text = @hiw <> "你从现在起取消" <> @hig <> to_chinese(ski) <> @hiw <> "的特殊技能。\n" <> @nor

    conn
    |> put_character(character)
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  # ---------------------------------------------------------------------------
  # 工具
  # ---------------------------------------------------------------------------

  defp format_error(conn) do
    fail(conn, "指令格式：enable|jifa [<技能种类> <技能名称>|none]\n")
  end

  defp valid_usage?(usage), do: Map.has_key?(Map.new(@valid_types), usage)

  defp valid_cn(usage) do
    case List.keyfind(@valid_types, usage, 0) do
      {_id, cn} -> cn
      nil -> to_chinese(usage)
    end
  end

  defp to_chinese(skill_id) do
    Map.get(@skill_chinese, skill_id, skill_id)
  end

  defp valid_enable_of(map_to, usage, character) do
    case Skills.get(map_to) do
      nil -> false
      module -> module.valid_enable(usage, character)
    end
  end

  # LPC query_temp("apply/" + ski)：EX 存 combat.temp（atom/string 双键兼容；
  # atom 键以 to_existing_atom 取，防玩家输入任意 usage 耗尽原子表）
  defp apply_of(character, usage) do
    temp = character.meta.combat.temp || %{}

    atom_key =
      try do
        String.to_existing_atom(usage)
      rescue
        ArgumentError -> nil
      end

    value =
      (atom_key && Map.get(temp, atom_key)) ||
        Map.get(temp, usage) ||
        Map.get(temp, "apply/" <> usage)

    if is_number(value), do: value, else: 0
  end

  defp render_text(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp fail(conn, text), do: render_text(conn, text)
end
