defmodule Kantele.World.ItemDescHandlers.XiyuHoudongDesk do
  @moduledoc """
  日月后洞 `look_desk()`（`d/xiyu/houdong.c`）：

  ```c
  ob = find_object(MUDING);
  if (! ob) ob = load_object(MUDING);
  if (me->query_temp("move")) {
      if (! environment(ob))
          write(HIC "看来这个石桌被人移动过！底下露出一个小洞，只见洞中放着一个"
                "木鼎(mu ding)模样的容器！\\n你试图想将它拿(pick)出来！\\n" NOR);
      else
          write(HIW "看来这个石桌被人移动过！底下露出一个小洞，只见洞中空空如也！\\n" NOR);
  }
  if (me->query_skill("poison", 1) < 160)
      return NOR + WHT "...阵阵奇特香气\\n从石桌中散发出来，你顿感觉头晕目眩，胸闷之极。\\n" NOR;
  return NOR + WHT "...阵阵奇特香气\\n从石桌中散发出来，你心中一惊：“不好，这桌子上竟涂有剧毒！”\\n" NOR;
  ```

  `environment(ob)` 对应 `Kantele.World.SingletonItems.taken?("clone_lib:swmuding")`。
  两段 `write` 与 `return` 的返回文案合并输出（与 LPC 的 write + 返回字符串一致）。
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView
  alias Kantele.Character.Stats
  alias Kantele.World.SingletonItems

  @muding "clone_lib:swmuding"

  @moved_present "看来这个石桌被人移动过！底下露出一个小洞，只见洞中放着一个木鼎(mu ding)模样的容器！\n你试图想将它拿(pick)出来！\n"
  @moved_empty "看来这个石桌被人移动过！底下露出一个小洞，只见洞中空空如也！\n"

  @base "这是一张很精致的石桌，石桌上雕刻着各种像是毒物（pet）模样的图案。阵阵奇特香气\n从石桌中散发出来，"
  @low "你顿感觉头晕目眩，胸闷之极。\n"
  @high "你心中一惊：“不好，这桌子上竟涂有剧毒！”\n"

  def run(context, requester, _params) do
    texts = []
    texts = maybe_moved_text(texts, requester)
    text = Enum.join(texts, "") <> @base <> desk_tail(requester)

    render(context, requester.pid, CommandView, "text", %{text: text})
  end

  defp maybe_moved_text(texts, %{meta: meta}) do
    if truthy?(Map.get(Map.get(meta, :temp, %{}) || %{}, "move")) do
      texts ++
        [if(SingletonItems.taken?(@muding), do: @moved_empty, else: @moved_present)]
    else
      texts
    end
  end

  defp maybe_moved_text(texts, _), do: texts

  defp desk_tail(%{meta: %{stats: stats}}) do
    if Stats.skill(stats, "poison") < 160, do: @low, else: @high
  end

  defp desk_tail(_), do: @low

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(""), do: false
  defp truthy?(_), do: true
end
