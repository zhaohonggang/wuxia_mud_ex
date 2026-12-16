defmodule Kantele.Item.Cutable do
  @moduledoc """
  可切割尸体/物（对应 `feature/cutable.c`）

  纯逻辑躯壳，供宿主 do_cut 命令接入：

  - `available_parts/2`: 可割清单（"?" 列表），排除 already-cut 与 no_cut
  - `validate_cut/5`: 校验武器/内力，返回 `{:ok, msg}` 或 `{:error, msg}`
  - `extra_desc/2`: 已割部位摘要

  parts 约定（对照 cutable.c 的 8 字段数组）：
  `part = [level, unit, name, name_left, id_left, ass_part, verb, clone]`
  用 `part_name/1` 等读取。
  """

  @doc "是否可切割（LPC is_cutable）"
  def cutable?(_), do: true

  @doc "可割部位列表（排除已割与 no_cut）"
  def available_parts(parts, been_cut, no_cut \\ %{}) do
    parts
    |> Map.keys()
    |> Enum.reject(&excluded?(&1, been_cut, no_cut))
  end

  @doc "部位显示名（NAME，索引 2）"
  def part_name(part), do: Enum.at(part, 2)

  @doc """
  validate_cut（LPC do_cut 的武器/修为校验）

  opts: `%{part_id: id, part: part(map(nil)), been_cut: list, no_cut: map,
           weapon_skill_type: str|nil, weapon_name: str|nil,
           skill: %{per_skill_type => 等级}, force: int}`

  返回 `{:ok, msg_template}`（msg 含 $N/$n/部位 占位，宿主渲染）
  或 `{:error, msg}` / `{:error_force, part_name}`。
  """
  def validate_cut(part, opts) do
    %{been_cut: cut, no_cut: no_cut} = opts
    pid = Map.get(opts, :part_id)
    cut = cut || []

    cond do
      not is_list(part) ->
        {:error, "你怎么也找不到你想割的部位。"}

      pid in cut ->
        {:error, "#{part_name(part)}已经被割走了。"}

      Map.has_key?(no_cut, pid) ->
        msg = Map.get(no_cut, pid)
        {:error, if(is_binary(msg), do: msg, else: "这样东西你割不下来。")}

      true ->
        validate_weapon(part, opts)
    end
  end

  @doc """
  do_cut 纯裁决（尸体进程型/房间物品型共用口径，避免两路漂移）：

  输入 parts 表、源 been_cut、部位 id、施术者快照 opts（含 requester_name/
  source_name 供渲染）。输出：
  - `{:grant, %{scene:, item_id:, unit:, part_name:, source_cut:, product_meta:}}`
  - `{:error, text}`（含已割/no_cut/修为拒绝等 LPC 串）
  - `{:error_force, part_name}`（宿主须先房间广播失败场面再回 HIY 提示）

  落点副作用（been_cut 回写、广播发送、回执投递）由宿主按形态执行。
  """
  def outcome(parts, source_been_cut, part_id, opts) do
    parts = normalize_parts(parts)
    part = Map.get(parts, part_id)

    source_been_cut =
      List.wrap(source_been_cut) |> Enum.map(&to_string/1) |> Enum.reject(&is_nil/1)

    validate_opts =
      Map.merge(opts, %{
        part_id: part_id,
        part: part,
        been_cut: source_been_cut,
        no_cut: Map.get(opts, :no_cut) || %{}
      })

    case validate_cut(part, validate_opts) do
      {:ok, msg} ->
        included = include_part(parts, part_id, source_been_cut)

        {:grant,
         %{
           scene: render_scene(msg, opts),
           item_id: clone_of(part, Map.get(opts, :default_clone)),
           unit: unit_of(part),
           part_name: part_name(part),
           source_cut: included.source_cut,
           product_meta:
             product_meta(part, included, %{
               source_id: Map.get(opts, :source_id),
               source_name: Map.get(opts, :source_name),
               default_clone: Map.get(opts, :default_clone)
             })
         }}

      {:error, text} ->
        {:error, text}

      {:error_force, pname} ->
        {:error_force, pname}
    end
  end

  # parts 键归一：UCL atom 键（:zhutou）与运行期字符串键（"zhutou"）双兼容
  defp normalize_parts(parts) when is_map(parts) do
    Map.new(parts, fn {k, v} -> {to_string(k), normalize_part_value(v)} end)
  end

  defp normalize_parts(_), do: %{}

  defp normalize_part_value(part) when is_map(part) do
    [
      Map.get(part, :level) || Map.get(part, "level") || 0,
      part_str(part, :unit),
      part_str(part, :name),
      part_str(part, :name_left),
      part_str(part, :id_left),
      normalize_ass_part(Map.get(part, :ass_part) || Map.get(part, "ass_part")),
      part_str(part, :verb),
      part_str(part, :clone)
    ]
  end

  defp normalize_part_value(part) when is_list(part), do: part
  defp normalize_part_value(_), do: nil

  defp part_str(part, key) do
    case Map.get(part, key) || Map.get(part, to_string(key)) do
      nil -> nil
      v -> to_string(v)
    end
  end

  defp normalize_ass_part(nil), do: nil

  defp normalize_ass_part(ass) when is_map(ass) do
    Map.new(ass, fn {k, v} -> {to_string(k), to_string(v)} end)
  end

  defp normalize_ass_part(_), do: nil

  # 场景渲染：$N=施术者名、$n=源名（与 NpcCutEvent.render_scene 同口径）
  defp render_scene(msg, opts) do
    msg
    |> String.replace("$N", Map.get(opts, :requester_name, "某人"))
    |> String.replace("$n", Map.get(opts, :source_name, "尸体"))
  end

  defp clone_of(part, default_clone) do
    case Enum.at(part, 7) do
      clone when is_binary(clone) and clone != "" -> clone
      _ -> default_clone
    end
  end

  defp unit_of(part) do
    case Enum.at(part, 1) do
      unit when is_binary(unit) and unit != "" -> unit
      _ -> "个"
    end
  end

  # 产物元数据（LPC:151-162）：name_left/unit/long/default_clone/
  # main_part_level=LEVEL+1/set_from 源/子树 parts 与已割初始化。
  defp product_meta(part, included, info) do
    level =
      case Enum.at(part, 0) do
        n when is_integer(n) -> n + 1
        _ -> 1
      end

    name_left =
      case Enum.at(part, 3) do
        s when is_binary(s) and s != "" -> s
        _ -> part_name(part)
      end

    %{
      "part_name" => name_left,
      "unit" => unit_of(part),
      "long" => "这是一" <> unit_of(part) <> "被人割下来的" <> to_string(name_left) <> "。\n",
      "default_clone" => info.default_clone,
      "main_part_level" => level,
      "set_from_id" => info.source_id,
      "set_from_name" => info.source_name,
      "parts" => included.parts,
      "been_cut" => included.been_cut,
      "is_cutable" => map_size(included.parts) > 0,
      "no_cut" => %{}
    }
  end

  @doc "extra_desc：已割部位摘要（LPC extra_desc）"
  def extra_desc(parts, been_cut, main_part_level \\ 0) do
    kept =
      Enum.filter(been_cut || [], fn id ->
        part = Map.get(parts, id)
        is_list(part) && Enum.at(part, 0) <= main_part_level
      end)

    case kept do
      [] ->
        ""

      kept ->
        names = Enum.map_join(kept, "、", fn id -> part_name(Map.get(parts, id)) end)
        "不过它的" <> names <> "已经不见了。\n"
    end
  end

  @doc """
  include_part（cutable.c:212-252）：割下部位 `part_id` 后，产物应携带的
  关联部位子树（递归改名到新 id 形）。返回 `%{parts: 新表, been_cut: 产物已割,
  source_cut: 源尸体需追加的已割 id 列表}`。

  - 本体改名：`NAME = NAME_LEFT`（空回退 NAME）、新 id = `ASS_PART[part_id]`
    在父表中的映射（本函数以 `in_part` 入参表达父关联，见下）；
  - 子关联递归：每层以 `ID_LEFT` 或原 id 为新 id 登记进产物表；
  - `no_cut` 在尸体侧单独传递（不在此处处理，与 LPC ob->set("no_cut/"+new) 并行）。
  """
  def include_part(parts, part_id, source_been_cut) do
    part = Map.get(parts, part_id)

    if is_list(part) do
      ass = ass_map(part, 5)

      {sub_parts, sub_cut_ids, sub_source_ids} =
        collect_associated(parts, ass, source_been_cut || [])

      renamed = rename_part(part)
      body = %{part_id => renamed}
      source_cut = [part_id | sub_source_ids]

      %{
        parts: Map.merge(body, sub_parts),
        been_cut: sub_cut_ids,
        source_cut: source_cut
      }
    else
      %{parts: %{}, been_cut: [], source_cut: []}
    end
  end

  # 本体在产物中的形态：NAME←NAME_LEFT（LPC include_this_part 分支），
  # ASS_PART 置空（子关联已展平进产物表），其余字段原样。
  defp rename_part(part) do
    base = Enum.take(part ++ [nil, nil, nil, nil, nil, nil, nil, nil], 8)

    name_left =
      case Enum.at(base, 3) do
        s when is_binary(s) and s != "" -> s
        _ -> Enum.at(base, 2)
      end

    base
    |> List.replace_at(2, name_left)
    |> List.replace_at(5, nil)
  end

  # 递归收集关联子树到产物表：new_id = ass_map[old_id]；产物 been_cut 收
  # 源端已割且被带走的部位新 id（LPC:234-235）；同时累积源端全后代 id
  # （各级 include_this_part 均向源端 been_cut 追加，LPC:236）。
  defp collect_associated(parts, ass, source_been_cut) do
    Enum.reduce(ass, {%{}, [], []}, fn {old_id, new_id}, acc ->
      collect_one(parts, old_id, new_id, source_been_cut, acc)
    end)
  end

  defp collect_one(parts, old_id, new_id, source_been_cut, {acc_parts, acc_cut, acc_src}) do
    sub = Map.get(parts, old_id)

    if is_list(sub) do
      renamed =
        sub
        |> rename_part()
        |> List.replace_at(4, new_id)

      {sub_parts, sub_cut, sub_src} =
        collect_associated(parts, ass_map(sub, 5), source_been_cut)

      cut = if old_id in source_been_cut, do: [new_id | acc_cut], else: acc_cut
      merged = Map.merge(acc_parts, Map.merge(%{new_id => renamed}, sub_parts))

      {merged, cut ++ sub_cut, [old_id | acc_src ++ sub_src]}
    else
      {acc_parts, acc_cut, acc_src}
    end
  end

  defp ass_map(part, idx) do
    case Enum.at(part, idx) do
      m when is_map(m) -> m
      _ -> %{}
    end
  end

  @doc """
  LPC `clone/misc/corpse.c` 通用尸体部位表（33 部位原表直译，`main_part_level = 0`，
  `default_clone = "clone_lib:part"`）。供 Corpse.spawn 注入物品型尸体、
  NPC 死亡 mark_dead 注入角色型残留进程（meta.parts 为 nil 时）。
  每项 `[LEVEL, UNIT, NAME, NAME_LEFT, ID_LEFT, ASS_PART, VERB, CLONE]`，
  ASS_PART 为 `nil` 或 `%{源id => 新id}`（EX 归一化形态，与 loader.parse_parts 一致）。
  """
  def default_parts do
    %{
      "left arm" => [0, "条", "左臂", "手臂", "arm", %{"left hand" => "hand"}, "剁下", nil],
      "left hand" => [1, "只", "左手", "手掌", "hand", finger_ass("left"), "剁下", nil],
      "left thumb" => [2, "根", "左手大拇指", "大拇指", "thumb", nil, nil, nil],
      "left forefinger" => [2, "根", "左手食指", "食指", "forefinger", nil, nil, nil],
      "left middle finger" => [2, "根", "左手中指", "中指", "middle finger", nil, nil, nil],
      "left ring finger" => [2, "根", "左手无名指", "无名指", "ring finger", nil, nil, nil],
      "left little finger" => [2, "根", "左手小指", "小指", "little finger", nil, nil, nil],
      "right arm" => [0, "条", "右臂", "手臂", "arm", %{"right hand" => "hand"}, "剁下", nil],
      "right hand" => [1, "只", "右手", "手掌", "hand", finger_ass("right"), "剁下", nil],
      "right thumb" => [2, "根", "右手大拇指", "大拇指", "thumb", nil, nil, nil],
      "right forefinger" => [2, "根", "右手食指", "食指", "forefinger", nil, nil, nil],
      "right middle finger" => [2, "根", "右手中指", "中指", "middle finger", nil, nil, nil],
      "right ring finger" => [2, "根", "右手无名指", "无名指", "ring finger", nil, nil, nil],
      "right little finger" => [2, "根", "右手小指", "小指", "little finger", nil, nil, nil],
      "left leg" => [0, "条", "左腿", "人腿", "leg", %{"left foot" => "foot"}, "剁下", nil],
      "left foot" => [1, "只", "左脚", "人脚", "foot", %{"left toes" => "toes"}, "剁下", nil],
      "left toes" => [2, "根", "左脚趾", "脚趾", "toes", nil, nil, nil],
      "right leg" => [0, "条", "右腿", "人腿", "leg", %{"right foot" => "foot"}, "剁下", nil],
      "right foot" => [1, "只", "右脚", "人脚", "foot", %{"right toes" => "toes"}, "剁下", nil],
      "right toes" => [2, "根", "右脚趾", "脚趾", "toes", nil, nil, nil],
      "head" => [0, "颗", "头", "人头", "head", head_ass(), "砍下", "clone_lib:head"],
      "left eye" => [1, "只", "左眼", "眼珠", "eye", nil, "挖出", nil],
      "right eye" => [1, "只", "右眼", "眼珠", "eye", nil, "挖出", nil],
      "left ear" => [1, "只", "左耳", "耳朵", "ear", nil, nil, nil],
      "right ear" => [1, "只", "右耳", "耳朵", "ear", nil, nil, nil],
      "nose" => [1, "只", "鼻子", "鼻子", "nose", nil, nil, nil],
      "hair" => [1, "束", "头发", "头发", nil, nil, nil, "clone_lib:hair"],
      "tongue" => [1, "条", "舌头", "舌头", nil, nil, nil, nil],
      "genitals" => [1, "根", "生殖器", nil, nil, nil, nil, nil]
    }
  end

  defp finger_ass(side) do
    %{
      "#{side} thumb" => "thumb",
      "#{side} forefinger" => "forefinger",
      "#{side} middle finger" => "middle finger",
      "#{side} ring finger" => "ring finger",
      "#{side} little finger" => "little finger"
    }
  end

  defp head_ass do
    %{
      "left eye" => "left eye",
      "right eye" => "right eye",
      "nose" => "nose",
      "left ear" => "left ear",
      "right ear" => "right ear",
      "hair" => "hair",
      "tongue" => "tongue"
    }
  end

  # ---- internal ----

  defp excluded?(id, been_cut, no_cut) do
    id in (been_cut || []) or
      Map.get(no_cut, id) != nil
  end

  # 五具名武器分支（cutable.c:78-129）：pin→sword、hammer/staff/club/whip
  # 各查自身技艺 ≥100；其余武器走默认分支并优先部位 VERB（索引 6）。
  @wht "\e[37m"
  @nor "\e[0m"

  # 五具名武器分支表：{skill_type => {查验技艺, 拒绝语, 场景模板}}
  @named_weapons %{
    "pin" => {"sword", "你现在的修为尚且无法用针进行切割。", "$N轻弹出手中WEAPON，勾勒出一道绚丽的弧芒，将$n的PART割了下来。"},
    "hammer" => {"hammer", "你现在的锤法修为尚且无法进行切割。", "$N蓦地挥动WEAPON，听得「哐咚」一声闷响，已将$n的PART砸了下来。"},
    "staff" => {"staff", "你现在的杖法修为尚且无法进行切割。", "$N反转过手中WEAPON，只听「嗤啦」一声，已将PART从$n上割了下来。"},
    "club" => {"club", "你现在的棍法修为尚且无法进行切割。", "$N高举过手中WEAPON凌空劈下，随着「噗嗤」一声，已将PART从$n上劈了下来。"},
    "whip" => {"whip", "你现在的鞭法修为尚且无法进行切割。", "$N一振手中WEAPON，顿时只听「噼」的一声脆响，已将$n的PART卷了下来。"}
  }

  defp validate_weapon(part, opts) do
    skill_type = Map.get(opts, :weapon_skill_type)
    wname = Map.get(opts, :weapon_name)
    skill = Map.get(opts, :skill, %{})
    force = Map.get(opts, :force, 0)
    pname = part_name(part)

    cond do
      Map.has_key?(@named_weapons, skill_type) ->
        validate_named_weapon(Map.fetch!(@named_weapons, skill_type), skill, wname, pname)

      is_binary(skill_type) and skill_type != "" ->
        verb = part_verb(part) || @wht <> "割了下" <> @wht
        {:ok, wht_scene("$N提起手中" <> wname <> "「嗤」的一声便将$n的" <> pname <> verb <> "来。")}

      force < 90 ->
        {:error_force, pname}

      true ->
        verb = part_verb(part) || "切了下"
        {:ok, wht_scene("$N举起手来，一下子就把$n的" <> pname <> "给" <> verb <> "来。")}
    end
  end

  defp validate_named_weapon({check_skill, reject_text, scene_template}, skill, wname, pname) do
    if Map.get(skill, check_skill, 0) < 100 do
      {:error, reject_text}
    else
      scene =
        scene_template
        |> String.replace("WEAPON", wname)
        |> String.replace("PART", pname)

      {:ok, wht_scene(scene)}
    end
  end

  # LPC WHT 语义包裹：`WHT ... NOR`（cutable.c 各分支 $N/$n 均在 WHT 内）
  defp wht_scene(text), do: @wht <> text <> "\n" <> @nor

  # 部位专属动词（索引 6 VERB）；空则回 nil 由调用方用 LPC 默认动词
  defp part_verb(part) do
    case Enum.at(part, 6) do
      verb when is_binary(verb) and verb != "" -> verb
      _ -> nil
    end
  end
end
