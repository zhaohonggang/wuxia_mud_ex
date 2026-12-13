defmodule Kantele.Item.SpecialDesc do
  @moduledoc """
  装备附加属性的中文标签表（LPC `adm/daemons/enchased.c::special_desc/1`）。
  
  LPC 侧是一张 `special_data` 映射（键是 apply 名，值是中文标签），查不到时
  退回 `to_chinese(arg)`（`CHINESE_D->chinese()`）。`look2` 的「附加属性」块
  直接用它给 `weapon_prop` / `armor_prop` 的键配标签。
  
  **只移植生效表**：LPC 文件里 `/* ... */` 注释掉的一大段（`max_neili`、
  `add_poison`、`add_cold`、`research_effect` 等）注释里明写「留着作相关属性翻译
  参考」——那些键在 `attribute()` 中无效，`special_data` 里也没有，`special_desc`
  查不到它们。
  
  **兜底语义**：LPC 的 `to_chinese()` 查的是运行时词典 `data/e2c_dict`（由
  `CHINESE_D` 载入），该词典只有 82 条**技能名**译名，**不含**任何 prop 键。
  所以 LPC 里 `special_desc("max_neili")` 实际返回的就是英文原串
  `"max_neili"`，而不是注释段里写的「最大内力上限」。这里按同一语义实现：
  查不到就原样返回键名，**不**把注释段当译文表（那会凭空多出 LPC 没有的文案）。
  
  生效表共 16 项（`personality` / `attack` / `defense` / `parry` / `dodge` /
  `force` / `armor` / `damage` / `unarmed_damage` / `unarmed` / `cuff` /
  `strike` / `hand` / `finger` / `claw` / `warm`）。
  """

  @labels %{
    "personality" => "人格魅力",
    "attack" => "战斗攻击",
    "defense" => "战斗防御",
    "parry" => "有效招架",
    "dodge" => "有效轻功",
    "force" => "有效内功",
    "armor" => "战斗护甲",
    "damage" => "兵器伤害",
    "unarmed_damage" => "空手伤害",
    "unarmed" => "有效拳脚",
    "cuff" => "有效拳法",
    "strike" => "有效掌法",
    "hand" => "有效手法",
    "finger" => "有效指法",
    "claw" => "有效爪法",
    "warm" => "保暖能力"
  }

  @doc """
  取附加属性的中文标签。
  
  `key` 可以是字符串或 atom（EX 的 prop 表键是 atom，LPC 是 string）。
  表中查不到时原样返回键名（LPC `to_chinese()` 的实际行为）。
  """
  @spec special_desc(atom() | String.t()) :: String.t()
  def special_desc(key) do
    key = normalize(key)

    case Map.get(@labels, key) do
      nil -> key
      label -> label
    end
  end

  @doc "标签表（LPC `special_data` 生效部分）"
  def labels, do: @labels

  defp normalize(key) when is_atom(key), do: Atom.to_string(key)
  defp normalize(key) when is_binary(key), do: key
  defp normalize(key), do: to_string(key)
end
