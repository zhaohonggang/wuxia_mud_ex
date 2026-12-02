defmodule Kantele.World.GaibangJianAccept do
  @moduledoc """
  简长老收「破布」的完整状态机（LPC `kungfu/class/gaibang/jian.c:141-224`
  `accept_object`，破布升袋机制）。

  ## LPC 原文门序（逐条对应）

  ```lpc
  int accept_object(object ob, object obj)
  {
      object me = this_object();
      int r;
      int lvl, exp, pot, sc, ww, gx;
      string msg;

      if (r = ::accept_object(ob, obj))
              return r;

      // Gate 2: base_name(obj) != POBU
      if (base_name(obj) != POBU)
      {
              command("say 你给我这种东西干什么？");
              return 0;
      }

      // Gate 3: obj->query("owner") != ob->name()
      if (obj->query("owner") != ob->name())
      {
              command("say 你这块破布是从哪里偷来的？");
              return 0;
      }

      // Gate 4: ob->query_temp("have_cloth") < 1
      if (ob->query_temp("have_cloth") < 1)
      {
              command("say 你真的挑胜了么？我怎么就没听说？");
              return 0;
      }

      lvl = ob->query("family/beggarlvl");

      // Gate 5: lvl >= 9
      if (lvl >= 9)
      {
              command("say 你已经是本帮长老了，还想当帮主？");
              return 0;
      }

      // Gate 6: gx = lvl<=0 ? 100 : lvl*100+200; gongxian < gx
      if (lvl <= 0)
              gx = 100;
      else
              gx = lvl * 100 + 200;

      if (ob->query("gongxian") < gx)
      {
              command("say 这个…你为本帮效力不够，暂时不能给你升袋。");
              return 0;
      }

      // Gate 7: 升袋
      ob->add("family/beggarlvl", 1);
      ob->set("title", ob->query_temp("newtitle"));
      ob->delete_temp("have_cloth");
      ob->delete_temp("newtitle");

      // Gate 8: message_vision broadcast
      message_vision(HIY "\n$N" HIY "接过了破布，然后将其钉"
                     "在$n" HIY "的破衣服上，俨然一个新口袋"
                     "。\n\n" NOR, me, ob);
      command("nod");
      command("say 既然升袋，就当牢记帮规，为民除害！");

      // Gate 9-10: 奖励
      lvl = lvl + 1;
      exp = lvl * 600 + random(lvl * 400);
      pot = lvl * 300 + random(lvl * 200);
      sc = lvl * 80 + random(lvl * 50);
      ww = lvl * 50 + random(lvl * 30);

      ob->add("combat_exp", exp);
      ob->add("potential", pot);
      ob->add("score", sc);
      ob->add("weiwang", ww);
      ob->add("gongxian", -gx);

      msg = HIC "\n通过升袋的经历，你获得了" +
            chinese_number(exp) + "点经验、" +
            chinese_number(pot) + "点潜能、" +
            chinese_number(sc) + "点江湖阅历以及" +
            chinese_number(ww) + "点江湖威望，同时"
            "消耗了" + chinese_number(gx) + "点门"
            "派贡献，武学得到了精进。\n\n" NOR;

      tell_object(ob, sort_string(msg, 54));
      ob->improve_skill("martial-cognize", 1500000);

      // Gate 11: destruct
      destruct(obj);
      return 1;
  }
  ```

  ## ex 侧的进程边界

  本模块跑在**简长老自己的进程**里（`characters/give` 事件）。
  所有门控只依赖：
  - `item_instance.meta.owner`（破布上的 owner 字段，由 fight.h:lost() 设定）
  - `data` 中的 `from_family_beggarlvl`/`from_gongxian`/`from_temp_have_cloth`/
    `from_temp_newtitle`/`from_name`（由 `give_command.ex` 经 `room.ex` 透传）

  跨进程的玩家 meta 修改（beggarlvl+1、title 改、exp/pot/score/weiwang/gongxian、
  temp 删除、物品销毁、martial-cognize 批量加点）：由 NPC 进程通过
  `give_character_object/result` 事件发回赠予者进程，由
  `Kantele.Character.GiveEvent.result_character_object/2` 落地。

  ## 与 LPC 的偏差（如实登记）

  1. **物品销毁由玩家进程执行**：LPC `destruct(obj)` 在 NPC 进程；ex 中物品在玩家背包，
     由玩家进程 `result_character_object/2` 移除实例。
  2. **`base_name(obj) != POBU` 译为 `item_id != "gaibang:po_bu"`**：LPC 用 base_name，
     ex 中用 item_instance.item_id。
  3. **`obj->query("owner")` 译为 `item_instance.meta.owner`**：owner 是运行时动态设定，
     存于 item instance 的 meta，而非 UCL attrs。
  4. **`ob->query_temp(...)` 译为 `data.from_temp_*`**：玩家 temp 由给予端随 room/give 事件带过。
  5. **`ob->add("family/beggarlvl", 1)` / `ob->set("title", ...)`**：经 `family_patch` 在玩家进程落地。
  6. **`ob->add("combat_exp", ...)` 等**：经 `stats_delta` 在玩家进程落地。
  7. **`tell_object` 奖励文案**：经 `message` 字段在玩家进程渲染。
  8. **`command("nod")` / `command("say ...")`**：合并进广播文案（不影响机制逻辑）。
  """

  alias Kalevala.Event
  alias Kantele.World.RoomActions.Helpers

  @martial_cognize "martial-cognize"
  @cognize_points 1_500_000
  @po_bu_id "gaibang:po_bu"

  @doc """
  入口：由 `Kantele.Character.GiveEvent.handle_accept_give/4` 在简长老进程里调用。

  `data` 需包含：from_id, from_name, from_family_beggarlvl, from_gongxian,
  from_temp_have_cloth, from_temp_newtitle, reply_to。
  """
  def handle(conn, npc, item_instance, data, _from_name, _rule \\ nil) do
    # 破布 id 在 instance 上（`item_instance.item_id`）；`item_instance.item` 可能是
    # ItemNotLoaded 占位且无 `item_id` 字段，故不能从 item 取。
    instance_meta = Map.get(item_instance, :meta, %{})

    item_id = item_instance.item_id
    owner = Map.get(instance_meta, :owner) || Map.get(instance_meta, "owner")

    from_id = Map.get(data, :from_id)
    from_name = Map.get(data, :from_name)
    from_family_beggarlvl = Map.get(data, :from_family_beggarlvl) || 0
    from_gongxian = Map.get(data, :from_gongxian) || 0
    from_temp_have_cloth = Map.get(data, :from_temp_have_cloth) || 0
    from_temp_newtitle = Map.get(data, :from_temp_newtitle)

    # ---- Gates 2-6：拒收（item 留在玩家背包，ok: false）----
    cond do
      # Gate 2: base_name(obj) != POBU
      item_id != @po_bu_id ->
        return_reject(conn, npc, data, say("你给我这种东西干什么？"))

      # Gate 3: obj->query("owner") != ob->name()
      owner != from_name ->
        return_reject(conn, npc, data, say("你这块破布是从哪里偷来的？"))

      # Gate 4: ob->query_temp("have_cloth") < 1
      from_temp_have_cloth < 1 ->
        return_reject(conn, npc, data, say("你真的挑胜了么？我怎么就没听说？"))

      # Gate 5: lvl >= 9
      from_family_beggarlvl >= 9 ->
        return_reject(conn, npc, data, say("你已经是本帮长老了，还想当帮主？"))

      # Gate 6: gx = lvl<=0 ? 100 : lvl*100+200; gongxian < gx
      true ->
        gx = if from_family_beggarlvl <= 0, do: 100, else: from_family_beggarlvl * 100 + 200

        if from_gongxian < gx do
          return_reject(conn, npc, data, say("这个…你为本帮效力不够，暂时不能给你升袋。"))
        else
          # ---- Gates 7-12：升袋并奖励 ----
          handle_upgrade(
            conn,
            npc,
            data,
            from_name,
            from_family_beggarlvl,
            gx,
            item_instance,
            from_temp_newtitle
          )
        end
    end
  end

  defp handle_upgrade(
         conn,
         npc,
         data,
         from_name,
         old_lvl,
         gx,
         item_instance,
         from_temp_newtitle
       ) do
    new_lvl = old_lvl + 1

    # Gate 7: beggarlvl+1, title=newtitle, delete temp have_cloth/newtitle
    # (family_patch + temp_delete 经 reply 发给玩家进程落地)

    # Gate 8: message_vision broadcast + command("nod") + command("say ...")
    conn =
      broadcast_line(
        conn,
        npc,
        "{npc}接过了破布，然后将其钉在#{from_name}的破衣服上，俨然一个新口袋。\n"
      )

    conn = broadcast_line(conn, npc, say("nod"))
    conn = broadcast_line(conn, npc, say("既然升袋，就当牢记帮规，为民除害！"))

    # Gate 9-10: 奖励 exp/pot/score/weiwang/gongxian（经 stats_delta 落地）
    exp = new_lvl * 600 + :rand.uniform(new_lvl * 400)
    pot = new_lvl * 300 + :rand.uniform(new_lvl * 200)
    sc = new_lvl * 80 + :rand.uniform(new_lvl * 50)
    ww = new_lvl * 50 + :rand.uniform(new_lvl * 30)

    # Gate 11: tell_object 奖励文案 + improve_skill("martial-cognize", 1500000)
    msg = reward_message(exp, pot, sc, ww, gx)

    # Gate 12: destruct(obj) — 由玩家进程经 instance_id 移除实例
    family_patch = %{beggarlvl: new_lvl}

    family_patch =
      if is_binary(from_temp_newtitle) do
        Map.put(family_patch, :title, from_temp_newtitle)
      else
        family_patch
      end

    reply(data, %{
      ok: true,
      instance_id: item_instance.id,
      stats_delta: %{
        :combat_exp => exp,
        :potential => pot,
        :score => sc,
        :weiwang => ww,
        :gongxian => -gx
      },
      family_patch: family_patch,
      temp_delete: ["have_cloth", "newtitle"],
      improve_skill_batch: %{
        @martial_cognize => @cognize_points
      },
      message: msg
    })

    conn
  end

  defp reward_message(exp, pot, sc, ww, gx) do
    "\n通过升袋的经历，你获得了#{exp}点经验、#{pot}点潜能、#{sc}点江湖阅历以及#{ww}点江湖威望，同时消耗了#{gx}点门派贡献，武学得到了精进。\n\n"
  end

  # ---- 拒收（item 留在玩家背包，ok: false）----

  defp return_reject(conn, npc, data, lines) do
    conn = broadcast_lines(conn, npc, lines)

    # lines 可能是单条字符串，也可能是 [] → List.last 可能 nil，nil 传入
    # String.replace/3 会抛 ArgumentError。
    reason =
      case lines |> List.wrap() |> List.last() do
        nil -> ""
        line when is_binary(line) -> strip_placeholders(line)
        _ -> ""
      end

    reply(data, %{ok: false, reason: reason})

    conn
  end

  # ---- 工具函数 ----

  defp say(text), do: "{npc}说道：#{text}"

  defp broadcast_line(conn, npc, line) when is_binary(line) do
    Helpers.broadcast_vision(conn, npc.room_id, line <> "\n")
  end

  defp broadcast_lines(conn, npc, lines) do
    Enum.reduce(List.wrap(lines), conn, fn line, acc ->
      broadcast_line(acc, npc, line)
    end)
  end

  defp strip_placeholders(text) do
    text
    |> String.replace("{npc}说道：", "")
    |> String.replace("{name}", "你")
  end

  defp reply(data, payload) do
    case Map.get(data, :reply_to) do
      pid when is_pid(pid) ->
        send(pid, %Event{
          from_pid: self(),
          topic: "give_character_object/result",
          data: payload
        })

        :ok

      _ ->
        :ok
    end
  end
end
