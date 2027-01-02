defmodule Kantele.Combat.Craze do
  @moduledoc """
  狂怒体系（对应 LPC `clone/user/user.c` 的 craze API + `cmds/skill/pique.c`）

  ## LPC 结构

  | 概念 | LPC | 存储 | 落盘 |
  |------|-----|------|------|
  | `craze` 当前愤怒量 | `clone/user/user.c:33` `nosave int craze = 0;` | 对象变量 | **否** |
  | `query_max_craze()` | `clone/user/user.c:977` | 按 `query("character")` 人格 | — |
  | `improve_craze(n)` | `clone/user/user.c:1036` | 加，超上限截断，返回有效增量 | — |
  | `cost_craze(n)` | `clone/user/user.c:1054` | 减，不足扣光，返回有效消耗 | — |
  | `jianu` 每击投入几点愤怒 | `cmds/skill/pique.c` `me->set("jianu", pts)` | **dbase 顶层键** | **是** |

  ## EX 存储映射

  - `craze` → `meta.damage.craze`。`meta.damage` 是会话级战斗状态表
    （`Kantele.Character.PlayerMeta` 注释「对应 LPC F_DAMAGE，不落盘」），
    与 LPC `nosave` 语义一致。
  - `jianu` → `meta.env[:jianu]`。`meta.env` 是落盘的 dbase 等价物
    （`records.ex save` 写 `env: meta.env`），对齐 LPC `set("jianu", ...)`
    的持久化语义。`Records.atomize_env_keys/1` 会把旧存档里的字符串键
    原子化，故读取须同时兼容 `:jianu` / `"jianu"`。

  ## 消费点（回源穷举）

  1. `adm/daemons/combatd.c:684-696` —— 主加伤（`Kantele.Combat.Engine`）
  2. `kungfu/skill/baihua-cuoquan.c:281-282` —— 命中前置加伤
  3. `cmds/usr/hp.c:221-232` —— 状态显示
  4. `cmds/skill/crattack.c:53` —— 绝招前置（`is_most_craze`）

  详见 `docs/combat-jianu-craze-移植计划.zh-CN.md`。
  """

  # clone/user/user.c CRAZE_LIMIT_1/2/3
  @craze_limit_light 5000
  @craze_limit_ruthless 4000
  @craze_limit_national 6000

  @doc """
  LPC `query_max_craze()`：人格决定怒气上限，其余人格为 0

  `clone/user/user.c:977-994`。
  """
  def max_craze("光明磊落"), do: @craze_limit_light
  def max_craze("心狠手辣"), do: @craze_limit_ruthless
  def max_craze("国士无双"), do: @craze_limit_national
  def max_craze(_personality), do: 0

  @doc """
  LPC `query_craze()`：当前愤怒量（`meta.damage.craze`，缺省 0）
  """
  def current(%{meta: %{damage: damage}}) when is_map(damage),
    do: Map.get(damage, :craze) || 0

  def current(_), do: 0

  @doc "写回当前愤怒量（`meta.damage.craze`）"
  def put_current(%{meta: meta} = character, value) when is_map(meta) and is_integer(value) do
    damage = Map.get(meta, :damage) || %{}

    %{
      character
      | meta: %{meta | damage: Map.put(damage, :craze, if(value > 0, do: value, else: 0))}
    }
  end

  def put_current(character, _value), do: character

  @doc """
  LPC `improve_craze(amount)`：加愤怒，超上限截断，返回**有效增量**

  `clone/user/user.c:1036-1051`。上限为 0（非三种人格）时恒返回 0。
  """
  def improve(character, amount) when is_integer(amount) and amount > 0 do
    limit = max_craze(personality(character))
    current = current(character)

    if limit <= 0 do
      {0, character}
    else
      effective = min(amount, max(limit - current, 0))
      {effective, put_current(character, current + effective)}
    end
  end

  def improve(character, _amount), do: {0, character}

  @doc """
  LPC `cost_craze(n)`：扣愤怒，不足则扣光，返回**有效消耗**

  `clone/user/user.c:1054-1068`。`n < 0` 在 LPC 里 `error()`，此处按 0 处理
  （防御性，不抛异常打断战斗结算）。
  """
  def cost(character, amount) when is_integer(amount) and amount > 0 do
    current = current(character)
    effective = min(amount, current)
    {effective, put_current(character, current - effective)}
  end

  def cost(character, _amount), do: {0, character}

  @doc """
  LPC `is_most_craze()`：`craze > 0 && craze >= query_max_craze()`
  """
  def most?(character) do
    current = current(character)
    current > 0 and current >= max_craze(personality(character))
  end

  @doc """
  LPC `me->query("jianu")`：每击投入几点愤怒（0 = 不用）

  存储为 `meta.env` 的 `jianu` 键（落盘）。兼容 atom / string 两种键形状。
  """
  def jianu(%{meta: meta}) when is_map(meta) do
    env = Map.get(meta, :env) || %{}

    case Map.get(env, :jianu) || Map.get(env, "jianu") do
      value when is_integer(value) and value > 0 -> value
      _ -> 0
    end
  end

  def jianu(_), do: 0

  @doc "写回 `jianu`（`meta.env[:jianu]`，落盘）"
  def put_jianu(%{meta: meta} = character, value) when is_map(meta) and is_integer(value) do
    env = Map.get(meta, :env) || %{}
    %{character | meta: %{meta | env: Map.put(env, :jianu, value)}}
  end

  def put_jianu(character, _value), do: character

  @doc "删除 `jianu`（LPC `me->delete(\"jianu\")`）"
  def delete_jianu(%{meta: meta} = character) when is_map(meta) do
    env = Map.get(meta, :env) || %{}

    %{character | meta: %{meta | env: env |> Map.delete(:jianu) |> Map.delete("jianu")}}
  end

  def delete_jianu(character), do: character

  @doc """
  `cmds/skill/pique.c` 的每击上限：

      if (me->query("special_skill/wrath"))
          max = me->query_max_craze() / 70;
      else
          max = me->query_max_craze() / 100;

  `max < 1` 时 `pique` 报「你的性格不合，无法使用愤怒攻击。」
  """
  def pique_max(character) do
    divisor = if wrath?(character), do: 70, else: 100
    div(max_craze(personality(character)), divisor)
  end

  @doc "`query(\"special_skill/wrath\")`：愤怒之心（提高每击愤怒上限）"
  def wrath?(%{attributes: attributes} = character) when is_map(attributes) do
    Kantele.Character.SpecialSkills.owned?(attributes, "wrath") or env_flag?(character, "wrath")
  end

  def wrath?(_), do: false

  @doc "LPC `query(\"character\")`：人格（光明磊落 / 心狠手辣 / 国士无双）"
  def personality(%{meta: meta}) when is_map(meta), do: Map.get(meta, :character)
  def personality(_), do: nil

  # 旧存档兼容：`special_skill/wrath` 旗标可能落在 meta.env
  defp env_flag?(%{meta: meta}, id) when is_map(meta) do
    env = Map.get(meta, :env) || %{}
    specials = Map.get(env, :special_skills) || %{}

    Map.get(env, :"special_skill/#{id}") == 1 or
      Map.get(env, "special_skill/#{id}") == 1 or
      Map.get(specials, id) == true
  end

  defp env_flag?(_character, _id), do: false
end
