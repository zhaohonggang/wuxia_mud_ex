defmodule Kantele.World.NpcInit.Hengyang do
  @moduledoc """
  衡阳店小二（`d/hengyang/npc/xiaoer.c`、`xiaoer2.c`）的 `init()` /
  `saying()` / `kicking()`。

  LPC 原文：

      if (myfam && myfam["family_name"] == "丐帮" && ob->query_skill("begging",1) > 10) {
          call_out("saying", 0, ob);
      } else {
          call_out("greeting", 1, ob);
      }
      // saying:
      say("店小二大喝一声：你这臭要饭的进来干什麽？ 给我滚出去！");
      call_out("kicking", 1, ob);
      // kicking:
      ob->move("/d/hengyang/hengyang1");
      message("vision", "只听“乒”地一声，" + ob->query("name") +
              "被人从小店里一脚踢了出来，狼狈万状的逃开了。\n", environment(ob), ob);

  普通问候由 UCL `greetings` 处理；本模块只补「丐帮乞丐进店被踢」链。
  LPC 的两次 `call_out`（0 拍 + 1 拍）合并为一次 `npc/init/effects` 事件投递：
  先私喝、再向旧房广播、最后 `force_move` 到 `hengyang:hengyang1`。
  """
  alias Kalevala.Event
  alias Kantele.Character.Family
  alias Kantele.Character.Stats

  @xiaoer_names ["店小二", "xiao er", "xiaoer", "xiaoer2"]
  @out_room "hengyang:hengyang1"
  @say "\n店小二大喝一声：你这臭要饭的进来干什麽？ 给我滚出去！\n\n"
  @vision "只听“乒”地一声，{npc}被人从小店里一脚踢了出来，狼狈万状的逃开了。\n"

  def xiaoer?(npc) do
    is_map(npc) and Map.get(npc, :name) in @xiaoer_names
  end

  def init(_npc, player, _conn) do
    if beggar?(player) do
      notify_effects(player, [
        {:text, @say},
        {:vision, @vision, exclude_actor: true},
        {:force_move, @out_room}
      ])
    end

    :skip
  end

  defp beggar?(%{meta: meta}) when is_map(meta) do
    family = Map.get(meta, :family)
    name = if is_map(family), do: Family.name(family), else: nil
    stats = Map.get(meta, :stats) || Stats.new()

    name == "丐帮" and (Stats.skill(stats, "begging") || 0) > 10
  end

  defp beggar?(_), do: false

  defp notify_effects(%{pid: pid}, effects) when is_pid(pid) do
    send(pid, %Event{
      from_pid: self(),
      topic: "npc/init/effects",
      data: %{effects: effects}
    })

    :ok
  end

  defp notify_effects(_, _), do: :ok
end
