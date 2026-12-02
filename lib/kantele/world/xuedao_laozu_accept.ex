defmodule Kantele.World.XuedaoLaozuAccept do
  @moduledoc """
  血刀老祖（`xuedao_laozu`）的 accept_object（对应 LPC
  `kungfu/class/xuedao/laozu.c:817-837`）。

  ## LPC 原文门序（逐条对应）

  ```lpc
  int accept_object(object me, object ob)
  {
          int r;
          if (r = ::accept_object(me, ob))
                  return r;

          // Gate 2: base_name(ob) != XUEDAO -> 拒收（item 留玩家背包）
          if (base_name(ob) != XUEDAO)
          {
                  command("say 你给我这种东西干什么？");
                  return 0;
          }

          // Gate 3: 按赠予者是否血刀老祖嫡传选台词，然后 destruct 收下
          if (me->query("family/master_id") != query("id"))
                  command("say 不错，不错！");
          else
                  command("say 很好，很好！");
          destruct(ob);
          return 1;
  }
  ```

  其中 `XUEDAO = "/clone/lonely/xuedao"`（血刀），在 ex 中是
  `clone_lib:items "xuedao"`（id `xuedao`，name 「血刀」）。

  ## ex 侧进程边界

  本模块跑在**血刀老祖自己的进程**里（`give_event` `handle_accept_give/5`
  命中 `kind:"xuedao_laozu"` 规则时调用）。

  - 物品在玩家背包，`destruct(ob)` 不能由 NPC 进程执行，改由玩家进程
    `give_character_object/result`（`ok: true`）移除实例（与 洪七公/简长老 同款协议）。
  - 台词用 `command("say ...")` 广播；`{npc}` 由 `broadcast_vision/4` 归一为「你」/NPC 名。
  - 拒收分支（Gate 2）用 `ok: false` 保留物品在玩家背包，仅广播拒绝台词。
  - 与 LPC 的偏差：LPC 先调 `::accept_object`（NPC 的 QUEST_D/ULTRA_D 兜底）。
    ex 中血刀老祖无 quest 数据，该兜底恒返回 0（见 GiveEvent.receive 兜底注释），故直接落
    Gate 2 起；若日后补 quest 收集，需在此追加 QUEST_D 分支。
  """

  alias Kalevala.Event
  alias Kantele.Character.CommandView
  alias Kantele.World.RoomActions.Helpers

  import Kalevala.Character.Conn, only: [put_character: 2, render: 4, prompt: 4]

  # LPC `#define XUEDAO "/clone/lonely/xuedao"` -> ex `clone_lib:items "xuedao"`。
  @xuedao_item_id "xuedao"

  @doc """
  入口：由 `Kantele.Character.GiveEvent.handle_accept_give/5` 在血刀老祖进程里调用。

  `data` 需包含：from_id, from_name, from_master_id, reply_to。
  """
  def handle(conn, npc, item_instance, data, _from_name) do
    reply_to = Map.get(data, :reply_to)
    from_id = Map.get(data, :from_id)
    from_master_id = Map.get(data, :from_master_id)

    # ---- Gate 2：不是血刀 -> 拒收（item 留玩家背包，ok: false）----
    if item_instance.item_id != @xuedao_item_id do
      conn =
        conn
        |> broadcast_line(npc, say("你给我这种东西干什么？"))
        |> reject(reply_to, item_instance, from_id)

      conn
      |> put_character(npc)
      |> render(CommandView, "text", %{text: "\n"})
      |> prompt(CommandView, "prompt", %{})
    else
      # ---- Gate 3：按是否嫡传选台词，收下并销毁 ----
      msg =
        if from_master_id != npc.id do
          "不错，不错！"
        else
          "很好，很好！"
        end

      # 玩家进程移除实例（等价 LPC destruct(ob)）
      send(
        reply_to,
        %Event{
          from_pid: self(),
          topic: "give_character_object/result",
          data: %{
            ok: true,
            instance_id: item_instance.id,
            can_learn_set: %{},
            improve_skill_batch: %{},
            message: ""
          }
        }
      )

      conn
      |> broadcast_line(npc, say(msg))
      |> put_character(npc)
      |> render(CommandView, "text", %{text: "\n"})
      |> prompt(CommandView, "prompt", %{})
    end
  end

  # ---- 工具函数 ----

  defp say(text), do: "{npc}说道：#{text}"

  defp broadcast_line(conn, npc, line) when is_binary(line) do
    Helpers.broadcast_vision(conn, npc.room_id, line <> "\n")
  end

  defp reject(conn, reply_to, item_instance, from_id) do
    send(
      reply_to,
      %Event{
        from_pid: self(),
        topic: "give/result",
        data: %{
          ok: false,
          item_id: item_instance.item_id,
          instance_id: item_instance.id,
          to_id: "xuedao_laozu",
          from_id: from_id,
          reason: ""
        }
      }
    )

    conn
  end
end
