defmodule Kantele.World.ChineseNumber do
  @moduledoc """
  中文数字（对应 LPC `adm/daemons/chinesed.c` 的 `chinese_number()`）。

  仅覆盖 0..99_999_999（万段）——游戏内潜能/金钱/次数文案的实际取值域。
  负数前缀「负」。

  项目里此前有两份私有实现（`commands/answer_command.ex`、`world/pig_game.ex`），
  新代码统一走本模块，避免继续复制。
  """

  @c_num ~w(零 一 二 三 四 五 六 七 八 九 十)

  @doc "整数 → 中文数字串（0..99_999_999，负数加「负」）"
  def chinese(i) when is_integer(i) and i < 0, do: "负" <> chinese(-i)
  def chinese(0), do: "零"

  def chinese(i) when is_integer(i) and i < 11, do: Enum.at(@c_num, i)

  def chinese(i) when i < 20, do: "十" <> Enum.at(@c_num, i - 10)

  def chinese(i) when i < 100 do
    if rem(i, 10) != 0 do
      Enum.at(@c_num, div(i, 10)) <> "十" <> Enum.at(@c_num, rem(i, 10))
    else
      Enum.at(@c_num, div(i, 10)) <> "十"
    end
  end

  def chinese(i) when i < 1000 do
    case rem(i, 100) do
      0 -> Enum.at(@c_num, div(i, 100)) <> "百"
      r when r < 10 -> Enum.at(@c_num, div(i, 100)) <> "百零" <> chinese(r)
      r -> Enum.at(@c_num, div(i, 100)) <> "百" <> chinese(r)
    end
  end

  def chinese(i) when i < 10_000 do
    case rem(i, 1000) do
      0 -> Enum.at(@c_num, div(i, 1000)) <> "千"
      r when r < 100 -> Enum.at(@c_num, div(i, 1000)) <> "千零" <> chinese(r)
      r -> Enum.at(@c_num, div(i, 1000)) <> "千" <> chinese(r)
    end
  end

  def chinese(i) when i < 100_000_000 do
    case rem(i, 10_000) do
      0 -> chinese(div(i, 10_000)) <> "万"
      r when r < 1000 -> chinese(div(i, 10_000)) <> "万零" <> chinese(r)
      r -> chinese(div(i, 10_000)) <> "万" <> chinese(r)
    end
  end

  def chinese(i) when is_integer(i), do: Integer.to_string(i)
end
