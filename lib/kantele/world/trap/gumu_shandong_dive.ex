defmodule Kantele.World.Trap.GumuShandongDive do
  @moduledoc """
  古墓山洞 `d/gumu/shandong.c::valid_leave`：`westdown` 潜水入口门派判定。

  ```c
  if (dir == "westdown" && me->query("family/family_name") != "古墓派")
      return notify_fail("这么急的水，你想跳下去自杀呀？\\n");
  if (dir == "westdown" && me->query("family/family_name") == "古墓派")
  {
      message_sort(HIG "\\n$N 纵身一跃，跳入水摊之中，许多游"
                   "鱼从你身边游过，你伸手一捞，却抓了空。突然$N"
                   "眼前一亮，一股暗流扑面而来，将$N" HIG "冲入一个"
                   "所在。\\n" NOR, me);
      return 1;
  }
  ```

  原 UCL 的 `valid_leave` 同时保留了方向型无条件否决和内联混引号条件
  `dir == 'westdown' && me->query('family/family_name') != '古墓派'`，
  既会误拦古墓派，又无法被 Elias 正确解析。改为单一 trap 函数引用，
  本模块完整实现两支，并用 `{:vision, ...}` 播报古墓派入水文案。
  """

  @block_msg "这么急的水，你想跳下去自杀呀？\n"
  @dive_vision "\n$N 纵身一跃，跳入水摊之中，许多游鱼从你身边游过，你伸手一捞，却抓了空。突然$N眼前一亮，一股暗流扑面而来，将$N冲入一个所在。\n"

  def evaluate(mover, dir) do
    if dir != "westdown" do
      {:allow, []}
    else
      family = family_name_of(mover)

      if family == "古墓派" do
        {:allow, [{:vision, @dive_vision}]}
      else
        {:block, @block_msg, []}
      end
    end
  end

  defp family_name_of(%{meta: meta}) do
    case Map.get(meta || %{}, :family) do
      family when is_map(family) -> Map.get(family, :name)
      family when is_binary(family) -> family
      _ -> nil
    end
  end
end
