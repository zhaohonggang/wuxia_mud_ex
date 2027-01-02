defmodule Kantele.Character.Stats do
  alias Kantele.Combat.Skills

  @moduledoc """
  角色的成长属性（对应 LPC dbase 中的 str/dex/con/int/combat_exp/potential/skills）
  
  - `skills` 基础技能等级表，如 `%{"sword" => 12, "dodge" => 3}`
  - `mapped` 技能映射，如 `%{"sword" => "liuxin-jian"}`（对应 map_skill）
  - `performs` 已学会的绝招，如 `MapSet.new(["liuxin-jian/liu"])`
  - `tattoo` 纹身加成 `%{str: n, int: n, con: n, dex: n, per: n}`
  - `reborn` 转世属性加成 `%{str: n, int: n, con: n, dex: n}`
  
  江湖数值（A11/链E 地基，对应 LPC score/weiwang/gongxian/shen）：
  
  - `score` 江湖阅历
  - `weiwang` 威望
  - `gongxian` 门派贡献（拜师后击杀/任务累积）
  - `shen` 正邪（正数为正道；本期只存不用）
  
  `stats` 会随 `Kalevala.Meta.Trim` 一起进房间侧角色副本（valid_leave 的
  `me->query_skill("force") < 500` 这类条件要读技能等级），而房间副本会被送到
  web 客户端做 JSON 编码（`Kalevala.Websocket.Handler`），所以这里必须有
  `Jason.Encoder`。`performs` 是 `MapSet`、Jason 编不了，故不列入。
  """

  @derive {Jason.Encoder,
           only: [
             :str,
             :dex,
             :con,
             :int,
             :combat_exp,
             :potential,
             :learned_points,
             :skills,
             :mapped,
             :score,
             :weiwang,
             :gongxian,
             :shen,
             :tattoo,
             :reborn,
             :per,
             :kar,
             :jiali,
             :money
           ]}

  defstruct [
    :str,
    :dex,
    :con,
    :int,
    :combat_exp,
    :potential,
    :learned_points,
    :skills,
    :mapped,
    :performs,
    :prepared,
    :score,
    :weiwang,
    :gongxian,
    :shen,
    :tattoo,
    :reborn,
    :per,
    :kar,
    :jiali,
    :money,
    :skill_notices
  ]

  def new() do
    %__MODULE__{
      str: 20,
      dex: 20,
      con: 20,
      int: 20,
      combat_exp: 1000,
      potential: 100,
      learned_points: 0,
      score: 0,
      weiwang: 0,
      gongxian: 0,
      shen: 0,
      # 新手起步：基本技能够用（空手命中野猪级别的怪），特技靠拜师。
      # hunting 是 LPC `kungfu/skill/hunting.c` 的知识类技能，起点 0 —— 与 LPC
      # 一致：没找衡阳猎人学过就 `random(0) == 0`，打猎不掉任何东西。
      skills: %{
        "unarmed" => 60,
        "sword" => 60,
        "dodge" => 60,
        "parry" => 60,
        "force" => 20,
        "hunting" => 0
      },
      mapped: %{},
      performs: MapSet.new(),
      prepared: %{},
      tattoo: %{str: 0, int: 0, con: 0, dex: 0, per: 0},
      reborn: %{str: 0, int: 0, con: 0, dex: 0},
      # 真实 per/kar 由新玩家「阎罗殿洗点」(washto) 覆写；这里只是传承
      # LPC logind.c 的临时初值（per=20, kar 未设→0），保证 struct 永不为 nil。
      per: 20,
      kar: 0,
      jiali: 0,
      money: 0,
      # skill_improved 的 tell_object 文案侧载；不入库、不进 JSON，由命令层取用后清空。
      skill_notices: []
    }
  end

  @doc """
  侧载 `skill_improved` 产生的私有文案（对应 LPC `tell_object/write`）。
  
  `skill_notices` 不入库、不进 JSON；命令/事件层在渲染前用 `take_notices/1` 取走并清空。
  """
  def take_notices(%__MODULE__{} = stats) do
    {%{stats | skill_notices: []}, List.wrap(stats.skill_notices)}
  end

  def take_notices(stats) when is_map(stats), do: {stats, []}

  @doc "追加一批升级文案（顺序与 LPC 调用顺序一致）。"
  def append_notices(%__MODULE__{} = stats, notices) when is_list(notices) do
    %{stats | skill_notices: List.wrap(stats.skill_notices) ++ notices}
  end

  def append_notices(stats, _notices), do: stats

  @doc """
  查询技能等级，未习得为 0
  """
  def skill(%__MODULE__{} = stats, name), do: Map.get(stats.skills || %{}, name, 0)

  def skill(%{skills: skills} = _stats, name) when is_map(skills), do: Map.get(skills, name, 0)

  # 裸 map 且技能名直接为 key（如 %{"force" => 100}），供测试与简化切片使用
  def skill(stats, name) when is_map(stats), do: Map.get(stats, name, 0)

  def skill(_stats, _name), do: 0

  @doc """
  查询基础属性（对应 LPC `me->query("int"/"dex"/"str"/"con")` 与 `me->query_dex()` 等）。
  兼容 Stats 结构体与测试用裸 map；缺省按 0 处理（即「未达标」），与 LPC 默认属性行为一致。
  """
  def int(%__MODULE__{} = stats), do: stats.int
  def int(%{int: int}) when is_integer(int), do: int
  def int(_stats), do: 0

  def dex(%__MODULE__{} = stats), do: stats.dex
  def dex(%{dex: dex}) when is_integer(dex), do: dex
  def dex(_stats), do: 0

  def str(%__MODULE__{} = stats), do: stats.str
  def str(%{str: str}) when is_integer(str), do: str
  def str(_stats), do: 0

  def con(%__MODULE__{} = stats), do: stats.con
  def con(%{con: con}) when is_integer(con), do: con
  def con(_stats), do: 0

  def per(%__MODULE__{} = stats), do: stats.per
  def per(%{per: per}) when is_integer(per), do: per
  def per(_stats), do: 0

  def kar(%__MODULE__{} = stats), do: stats.kar
  def kar(%{kar: kar}) when is_integer(kar), do: kar
  def kar(_stats), do: 0

  @doc """
  查询某用法的有效等级（对应 LPC `feature/skill.c query_skill(skill)` 不带 raw）
  
  LPC 原式：
  
      s = query_temp("apply/" + skill);        // 装备/buff 的临时加成
      s += skills[skill] / 2;                  // 基本技能 —— 只算一半
      s += skills[skill_map[skill]];           // 已 map 的特技 —— 全值
  
  三点都不可省：
  
  1. **基本技能折半**。LPC 刻意让「基本功夫」只贡献一半，主力是特技。本仓早期
     实现返回 `skills[skill]` 全值，等于把所有有效等级抬高近一倍（`dodge`/`parry`
     的 ap/dp、`force` 的练功收益、`注内力` 的加成全被放大）。
  2. **特技全值**。`mapped` 为空时该项为 0（LPC `skill_map[skill]` 未定义 → 跳过）。
  3. **`apply/<usage>` 加成**。来自已装备物品的 `armor_prop`（护腕加各兵器技能）
     与 buff。`applies` 通常传 `Kantele.Character.Combat.effective_applies/1`
     的结果；不传则按 0 处理（等价于 LPC 的 `query_temp` 为空）。
  
  例：基本内功 30 级 map 了 30 级特技，且身上有 `apply/force` +5 →
  `div(30,2) + 30 + 5 = 50`。
  """
  def effective(%__MODULE__{} = stats, usage, applies \\ %{}) do
    special =
      case mapped(stats, usage) do
        nil -> 0
        special_id -> skill(stats, special_id)
      end

    div(skill(stats, usage), 2) + special + apply_of(applies, usage)
  end

  # apply/<usage> 查表：兼容 atom / 字符串键（combat.temp 用 atom，
  # 从 JSON 恢复的 prop 可能是字符串）
  defp apply_of(applies, usage) when is_map(applies) do
    key = if is_atom(usage), do: usage, else: existing_atom(usage)
    string_key = to_string(usage)

    Map.get(applies, key) || Map.get(applies, string_key) || 0
  end

  defp apply_of(_applies, _usage), do: 0

  defp existing_atom(value) when is_binary(value) do
    String.to_existing_atom(value)
  rescue
    ArgumentError -> nil
  end

  @doc """
  可用潜能 = 总潜能 - 已消耗（对应 LPC `potential - learned_points`，learn.c:124）
  
  learned_points 是累计已用点数；potential 是累计总获得。
  """
  def available_potential(%__MODULE__{} = stats),
    do: max((stats.potential || 0) - (stats.learned_points || 0), 0)

  @doc "记一笔潜能消耗（learn/practice 成功后调用），返回新 stats"
  def spend_potential(%__MODULE__{} = stats, cost) when cost >= 0,
    do: %{stats | learned_points: (stats.learned_points || 0) + cost}

  @doc """
  可用潜能（对应 LPC `query("potential")`，即花费型潜能池）
  
  等于 `available_potential/1`：总潜力减去已学点数。
  """
  def potential(%__MODULE__{} = stats), do: available_potential(stats)

  @doc """
  潜能上限（对应 LPC `clone/user/user.c:499-531` `query_potential_limit()`）。
  
      i = 玄黄紫箐丹 2500 + 子午龙甲丹 2500 + 镇狱惊天丸 5000
      if (reborn)                       p = 150000
      else if (ultrap)                  p = 90000  + i
      else if (special_skill/potential) p = query_int()*200 + 50000 + i
      else                              p = query_int()*100 + 20000 + i
      return learned_points + p
  
  `context` 可传角色 struct（自动从 `meta.env` / `attributes` 读取转世、大宗师、
  乾坤无量特技、三种丹药标记），也可传显式 flags map（`:reborn?` / `:ultrap?` /
  `:special_potential?` / `:xuanhuang?` / `:longjia?` / `:zhenyu?`）。无上下文按
  「四项皆无」计算。
  
  旧实现 `learned_points + 100` 是 P0 期临时简化（源码注释原话「到期原型可替换
  为存储字段」），会把一切 `improve_potential` 奖励截断到 100 点。
  """
  def potential_limit(%__MODULE__{} = stats, context \\ %{}) do
    opts = normalize_potential_context(context)
    bonus = dan_bonus(opts)
    int = query_int(stats)

    p =
      cond do
        potential_flag?(opts, :reborn?) -> 150_000
        potential_flag?(opts, :ultrap?) -> 90_000 + bonus
        potential_flag?(opts, :special_potential?) -> int * 200 + 50_000 + bonus
        true -> int * 100 + 20_000 + bonus
      end

    (stats.learned_points || 0) + p
  end

  # 角色上下文 → flags map（纯读取，不依赖 Reborn/SpecialSkills，避免环依赖）
  defp normalize_potential_context(%{meta: meta} = character) do
    env = Map.get(meta, :env) || %{}
    attrs = Map.get(character, :attributes) || %{}

    %{
      reborn?: reborn_count(env) > 0,
      ultrap?: potential_env?(env, "opinion/ultra") or potential_env?(env, :ultrap),
      special_potential?: special_potential?(attrs, env),
      xuanhuang?: potential_env?(env, "skybook/item/xuanhuang"),
      longjia?: potential_env?(env, "skybook/item/longjia"),
      zhenyu?: potential_env?(env, "skybook/item/zhenyu")
    }
  end

  defp normalize_potential_context(opts) when is_map(opts), do: opts
  defp normalize_potential_context(opts) when is_list(opts), do: Map.new(opts)

  defp reborn_count(env) do
    reborn = Map.get(env, :reborn) || Map.get(env, "reborn") || 0

    count =
      cond do
        is_integer(reborn) -> reborn
        is_map(reborn) -> Map.get(reborn, :count) || Map.get(reborn, "count") || 0
        true -> 0
      end

    extra =
      case Map.get(env, "reborn/count") do
        n when is_integer(n) -> n
        _ -> 0
      end

    max(count, extra)
  end

  defp special_potential?(attrs, env) do
    specials = Map.get(attrs, "special_skills") || Map.get(attrs, :special_skills) || %{}

    Map.get(specials, "potential") == true or Map.get(specials, :potential) == true or
      potential_env?(attrs, "special_skill/potential") or
      potential_env?(env, "special_skill/potential")
  end

  defp dan_bonus(opts),
    do:
      if(potential_flag?(opts, :xuanhuang?), do: 2500, else: 0) +
        if(potential_flag?(opts, :longjia?), do: 2500, else: 0) +
        if(potential_flag?(opts, :zhenyu?), do: 5000, else: 0)

  defp potential_flag?(opts, key),
    do: potential_env?(opts, key) or potential_env?(opts, Atom.to_string(key))

  defp potential_env?(map, key) when is_map(map) do
    case Map.get(map, key) do
      nil -> false
      false -> false
      0 -> false
      _ -> true
    end
  end

  defp potential_env?(_map, _key), do: false

  @doc """
  增减可用潜能（对应 LPC `add("potential", delta)`）
  
  - `delta >= 0`：发放潜能，累计总潜力增加
  - `delta < 0`：消耗可用潜能，记入已学点数
  """
  def add_potential(%__MODULE__{} = stats, delta) when delta >= 0,
    do: %{stats | potential: (stats.potential || 0) + delta}

  def add_potential(%__MODULE__{} = stats, delta) when delta < 0,
    do: %{stats | learned_points: (stats.learned_points || 0) + abs(delta)}

  @doc "正邪值增减（对应 LPC `me->add(\"shen\", n)`）。"
  def add_shen(%__MODULE__{} = stats, delta) when is_integer(delta),
    do: %{stats | shen: (stats.shen || 0) + delta}

  @doc "悟性增减（对应 LPC `me->add(\"per\", n)`）。"
  def add_per(%__MODULE__{} = stats, delta) when is_integer(delta),
    do: %{stats | per: (stats.per || 0) + delta}

  @doc """
  提升潜能（对应 LPC `user.c:573-582` `improve_potential/2`）：发放可用潜能。
  
      max = query_potential_limit() - query("potential");
      if (max <= 0) return 0;
      if (n > max) n = max;
      add("potential", n);
      return n;
  
  注意 LPC 这里减的是**累计总潜能字段** `stats.potential`（不是可用潜能），
  故 `room = potential_limit(stats, context) - stats.potential`。
  `context` 语义同 `potential_limit/2`；LPC 返回实际发放点数，EX 返回新 stats，
  调用方前后取 `potential/1` 差值即可。
  """
  def improve_potential(%__MODULE__{} = stats, gain, context \\ %{}) when gain >= 0 do
    room = max(potential_limit(stats, context) - (stats.potential || 0), 0)
    add_potential(stats, min(gain, room))
  end

  @doc """
  查询某用法的映射特技，如 usage 为 "sword" 时返回 "liuxin-jian"
  """
  def mapped(stats, usage), do: Map.get(stats.mapped, usage)

  def perform_known?(%__MODULE__{} = stats, perform_id),
    do: MapSet.member?(stats.performs, perform_id)

  def learn_perform(%__MODULE__{} = stats, perform_id) do
    %{stats | performs: MapSet.put(stats.performs, perform_id)}
  end

  @doc """
  D4: 预备某用法的绝招（对应 LPC `prepare <skill>`）
  
  - `usage` 是用法字符串。如 "sword"、"unarmed"、"force" 等。
  - `perform_id` 是要预备的绝招 ID。如 "huashan-jian/jie" 等。
  - 返回新的 stats，或 `{:error, reason}` 元组
  
  规则：
  - 必须已学会对应的绝招（通过 perform_known?/2）
  - 必须未激活对应用法的特技（mapped/2 返回特技 ID）
  - 特技的用法集合（valid_enable）必须包含该用法
  """
  def prepare_perform(%__MODULE__{} = stats, usage, perform_id) do
    cond do
      not perform_known?(stats, perform_id) ->
        {:error, "你尚未学会 #{perform_id}。\n"}

      special_id = mapped(stats, usage) ->
        {:error, "你尚未激活 #{usage} 的特技。无法预备绝招。\n"}

      true ->
        skill_id = String.split(perform_id, "/", parts: 2) |> List.first()

        case Skills.get(skill_id) do
          mod when is_atom(mod) ->
            if Code.ensure_loaded?(mod) and
                 function_exported?(mod, :valid_enable, 1) and
                 not mod.valid_enable(usage) do
              {:error, "#{perform_id} 不能预备到 #{usage}。\n"}
            else
              {:ok, %{stats | prepared: Map.put(prepared(stats), usage, perform_id)}}
            end

          _ ->
            {:ok, %{stats | prepared: Map.put(prepared(stats), usage, perform_id)}}
        end
    end
  end

  @doc """
  取消预备某用法的绝招
  """
  def unprepare_perform(%__MODULE__{} = stats, usage) do
    %{stats | prepared: Map.delete(prepared(stats), usage)}
  end

  @doc """
  取得所有预备的绝招映射
  """
  def prepared(%__MODULE__{} = stats) do
    if is_map(stats.prepared) do
      stats.prepared
    else
      %{}
    end
  end

  def prepared(nil), do: %{}

  @doc """
  查询某用法当前预备的绝招。如 "sword" -> "huashan-jian/jie"。
  """
  def prepared_perform(%__MODULE__{} = stats, usage) do
    Map.get(prepared(stats), usage)
  end

  @doc """
  查询某用法是否有预备绝招
  """
  def prepared?(%__MODULE__{} = stats, usage) do
    Map.has_key?(prepared(stats), usage)
  end

  @doc """
  根据 combat_exp 计算技能上限（对应 LPC skill.c sadjust：上限 = combat_exp^3/10）
  """
  def skill_limit(exp) when is_integer(exp) and exp >= 0 do
    # combat_exp 的立方根 * 10 (近似值)
    # 这里使用整数运算近似：exp / 1000 ^ (1/3) * 10
    # 简化版：上限 = exp 的立方根 * 10
    limit = :math.pow(exp / 1000.0, 1.0 / 3.0) * 10
    floor(limit)
  end

  @doc """
  提升技能等级（对应 LPC improve_skill）：技能 +1，返回 {新stats, 是否升级成功}
  
  技能等级上限由调用方在适当地方校验（如 level_gate）；此处只负责 +1。
  """
  def improve_skill(%__MODULE__{} = stats, skill_name) do
    new_skills = Map.update(stats.skills, skill_name, 1, &(&1 + 1))
    {%{stats | skills: new_skills}, true}
  end

  @doc """
  设置技能绝对等级（对应 LPC `set_skill` / `setsk` 巫师命令）。
  
  等级须为非负整数；写入 `stats.skills[skill_name]`。等级上限由调用方
  （如 level_gate）另行校验，此处只负责赋值。
  """
  def set_skill(%__MODULE__{} = stats, skill_name, level)
      when is_integer(level) and level >= 0 do
    %{stats | skills: Map.put(stats.skills, skill_name, level)}
  end

  @doc """
  删除技能键（对应 LPC `me->delete_skill(skill_name)`）。
  
  仅从 `stats.skills` 移除该键；不改写 `mapped`（LPC 的 `delete_skill` 也只删技能表）。
  """
  def delete_skill(%__MODULE__{} = stats, skill_name) do
    %{stats | skills: Map.delete(stats.skills, skill_name)}
  end

  # ============================================================================
  # 派生属性查询（对应 LPC attribute.c）
  #
  # 公式：derived = base + tattoo + reborn + skill_bonus + temp_apply
  # - base: struct 中存储的原始值 (str/dex/con/int/per)
  # - tattoo: 纹身加成，存储在 stats.tattoo %{str: n, int: n, ...}
  # - reborn: 转世加成，存储在 stats.reborn %{str: n, int: n, ...}
  # - skill_bonus: 相应技能等级 / 10
  # - temp_apply: 来自 combat.temp 的临时加成 %{str: n, int: n, ...}
  # ============================================================================

  @doc """
  查询派生臂力（query_str）：base + tattoo + reborn + max(拳脚类技能)/10 + temp_apply
  
  拳脚类技能取 unarmed/cuff/finger/strike/hand/claw 中的最大值。
  """
  def query_str(%__MODULE__{} = stats, temp_applies) do
    base = stats.str || 0
    tattoo = get_in(stats.tattoo || %{}, [:str]) || 0
    reborn = get_in(stats.reborn || %{}, [:str]) || 0
    temp = Map.get(temp_applies, :str) || 0

    melee = melee_skills(stats)
    max_skill = Enum.max_by(melee, fn {_k, v} -> v end, fn -> {nil, 0} end) |> elem(1)
    skill_bonus = div(max_skill, 10)

    base + tattoo + reborn + skill_bonus + temp
  end

  def query_str(%__MODULE__{} = stats), do: query_str(stats, %{})

  # 裸 map 切片（如 %{"force" => 200, "str" => 40}），供测试使用
  def query_str(%{str: str, skills: skills} = stats) when is_map(skills),
    do: query_str(stats, %{})

  def query_str(%{str: str, skills: skills} = stats, temp_applies) when is_map(skills) do
    base = str || 0
    tattoo = get_in(Map.get(stats, :tattoo, %{}), [:str]) || 0
    reborn = get_in(Map.get(stats, :reborn, %{}), [:str]) || 0
    temp = Map.get(temp_applies, :str) || 0

    melee =
      ~w(unarmed cuff finger strike hand claw)a
      |> Enum.map(fn skill_name -> {skill_name, Map.get(skills, skill_name, 0)} end)

    max_skill = Enum.max_by(melee, fn {_k, v} -> v end, fn -> {nil, 0} end) |> elem(1)
    skill_bonus = div(max_skill, 10)

    base + tattoo + reborn + skill_bonus + temp
  end

  @doc """
  查询派生悟性（query_int）：base + tattoo + reborn + literate/10 + temp_apply
  """
  def query_int(%__MODULE__{} = stats, temp_applies \\ %{}) do
    base = stats.int || 0
    tattoo = get_in(stats.tattoo || %{}, [:int]) || 0
    reborn = get_in(stats.reborn || %{}, [:int]) || 0
    temp = Map.get(temp_applies, :int) || 0

    skill_bonus = div(Map.get(stats.skills || %{}, "literate", 0), 10)

    base + tattoo + reborn + skill_bonus + temp
  end

  @doc """
  查询派生根骨（query_con）：base + tattoo + reborn + force/10 + temp_apply
  """
  def query_con(%__MODULE__{} = stats, temp_applies) do
    base = stats.con || 0
    tattoo = get_in(stats.tattoo || %{}, [:con]) || 0
    reborn = get_in(stats.reborn || %{}, [:con]) || 0
    temp = Map.get(temp_applies, :con) || 0

    skill_bonus = div(Map.get(stats.skills || %{}, "force", 0), 10)

    base + tattoo + reborn + skill_bonus + temp
  end

  def query_con(%__MODULE__{} = stats), do: query_con(stats, %{})

  # 裸 map 切片（如 %{"force" => 200, "con" => 30}），供测试与简化切片使用。
  # 与 query_str/1,2 保持同形，避免批量 valid_learn 扫描时抛 FunctionClauseError。
  def query_con(%{con: con} = stats, temp_applies) when is_map(stats) do
    base = con || 0
    tattoo = get_in(Map.get(stats, :tattoo, %{}), [:con]) || 0
    reborn = get_in(Map.get(stats, :reborn, %{}), [:con]) || 0
    temp = Map.get(temp_applies, :con) || 0
    skills = Map.get(stats, :skills, %{})

    skill_bonus = div(Map.get(skills, "force", Map.get(stats, "force", 0)), 10)

    base + tattoo + reborn + skill_bonus + temp
  end

  def query_con(%{con: con} = stats) when is_map(stats), do: query_con(stats, %{})

  # 无 :con 键的裸 map（只有字符串键技能表）→ 按 con=0 处理，仍叠加 force/10
  def query_con(stats, temp_applies) when is_map(stats) do
    query_con(Map.put(stats, :con, 0), temp_applies)
  end

  def query_con(stats) when is_map(stats), do: query_con(stats, %{})

  @doc """
  查询派生身法（query_dex）：base + tattoo + reborn + dodge/10 + temp_apply
  """
  def query_dex(%__MODULE__{} = stats, temp_applies \\ %{}) do
    base = stats.dex || 0
    tattoo = get_in(stats.tattoo || %{}, [:dex]) || 0
    reborn = get_in(stats.reborn || %{}, [:dex]) || 0
    temp = Map.get(temp_applies, :dex) || 0

    skill_bonus = div(Map.get(stats.skills || %{}, "dodge", 0), 10)

    base + tattoo + reborn + skill_bonus + temp
  end

  @doc """
  查询派生容貌（query_per）：base + tattoo + temp_apply - age_penalty
  
  年龄惩罚：>30 起每 10 年减 1，上限 6。
  """
  def query_per(%__MODULE__{} = stats, temp_applies \\ %{}, age \\ 30) do
    base = stats.per || 20
    tattoo = get_in(stats.tattoo || %{}, [:per]) || 0
    temp = Map.get(temp_applies, :per) || 0

    per = base + tattoo + temp

    age_penalty =
      cond do
        age > 70 -> 6
        age > 60 -> 5
        age > 50 -> 4
        age > 40 -> 3
        age > 30 -> 2
        true -> 0
      end

    per - age_penalty
  end

  @doc """
  查询派生福缘（query_kar）：base + temp_apply
  
  福缘无纹身/转世/技能加成（LPC 仅 `me->query("kar")` 取基础值），故只叠加
  临时加成（来自 combat.temp 的临时 buff）。
  """
  def query_kar(%__MODULE__{} = stats, temp_applies \\ %{}) do
    base = stats.kar || 0
    temp = Map.get(temp_applies, :kar) || 0

    base + temp
  end

  @doc """
  查询 NPC 攻击力加成（对应 LPC `me->query("jiali")`）。
  兼容 Stats 结构体与裸 map，缺省按 0 处理。
  """
  def jiali(%__MODULE__{} = stats), do: stats.jiali || 0
  def jiali(%{jiali: jiali}) when is_integer(jiali), do: jiali
  def jiali(_stats), do: 0

  @doc """
  查询 NPC 持有金钱（对应 LPC `me->query("money")` / `query("coins")`）。
  兼容 Stats 结构体与裸 map，缺省按 0 处理。
  """
  def money(%__MODULE__{} = stats), do: stats.money || 0
  def money(%{money: money}) when is_integer(money), do: money
  def money(_stats), do: 0

  @doc """
  查询等级（query_level）：pow(combat_exp * 10, 1/3) + 1
  """
  def query_level(%__MODULE__{} = stats) do
    exp = stats.combat_exp || 0
    floor(:math.pow(exp * 10, 1.0 / 3.0)) + 1
  end

  defp melee_skills(%__MODULE__{} = stats) do
    ~w(unarmed cuff finger strike hand claw)a
    |> Enum.map(fn skill_name -> {skill_name, skill(stats, to_string(skill_name))} end)
  end
end
