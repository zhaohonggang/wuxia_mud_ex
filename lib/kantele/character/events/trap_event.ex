defmodule Kantele.Character.TrapEvent do
  @moduledoc """
  执行出口陷阱的副作用（房间进程判定，角色进程执行）

  房间侧 `Kantele.World.Room` 的 `check_traps/3` 纯算出要做什么，然后
  `send(pid, %Kalevala.Event{topic: "trap/effect", data: %{effects: effects}})`。
  本模块负责真正落地：

    * `{:set_temp, key, value}`  -> LPC `set_temp/3`
    * `{:add_temp, key, delta}`  -> LPC `add_temp/3`
    * `{:delete_temp, key}`      -> LPC `delete_temp("bagua/count")`（删单个键）
    * `{:delete_prefix, prefix}` -> LPC `delete_temp("wuxing")`（删整棵子树）
    * `{:force_move, room_id}`   -> LPC `me->move(...)`
    * `{:add, field, delta}`     -> LPC `me->add("neili", -50)` 之类
    * `{:pay_coins, amount}`     -> LPC `MONEY_D->player_pay(me, amount)`（扁平铜钱模型）
    * `{:damage, type, amount}`  -> LPC `me->receive_damage("jing", 50)`
    * `{:wound, type, amount}`   -> LPC `me->receive_wound("qi", 50)`
    * `{:faint}`                 -> LPC `me->unconcious()`
    * `{:start_busy_if_idle, n}` -> LPC `if (!ob->is_busy()) ob->start_busy(n)`
    * `{:set_guilty, n}`         -> LPC `me->set("guilty", n)`（少林戒律院分支）
    * `{:set_env, key, value}`   -> LPC `me->set("combat/K_record", ...)` 等 set() 属性
    * `{:set_mark, key, value}`  -> LPC `me->set("story/sanfenjian", 1)`（剧情标记）
  * `{:add_mark, key, delta}`  -> LPC `me->add("state/challenge", 1)`（累加计数标记）
    * `{:set_vitals, map}`       -> LPC 一次性写气/精/内力/食水（如天象剧情「满血满精」）
    * `{:vision, template, opts}` -> LPC `message("vision", ..., env, ({me}))`（可排除行动者）
    * `{:text_if_in, room_id, text}` -> LPC `call_out` 回调里玩家仍在 room_id 时私发 text
    * `{:delete_item, keyword}` -> LPC `present(keyword, me)` + `destruct(ob)`（删背包匹配物品）
    * `{:give_item, item_id}`   -> LPC `new(item_id)->move(me)`（发一件实例进背包）
    * `{:consume_container_item, room_id, container_id, child_id}` ->
      LPC `ob = present(child_id, present(container_id, environment(me))); destruct(ob)`
    * `{:grant_once, mark, effects}` -> LPC `if (!me->query(mark)) { ...; me->set(mark, 1); }`
    * `{:duel_lost}`             -> LPC `ob->lost()` 的玩家侧 competitor 清理

  `{:add, field, delta}` 除 `:neili`/`:combat_exp` 外，还接受 LPC `add()` 的四个先天属性
  `:str`/`:dex`/`:con`/`:int`（剧情 `add("dex", 1)` 等）与 `:weiwang`（摆擂临阵脱逃惩罚）。

  为什么必须由角色进程执行：meta 只有它能安全地改并落盘
  （`Kantele.Character.Records.save/1`）。房间进程只发事件。

  **顺序很重要**：LPC 里 `delete_temp` / `set_temp` / `move` 的先后是有意义的
  （五行迷宫脱困时先 `delete_temp("wuxing")` 再 `move(andao2)`），
  所以这里严格按收到的顺序执行。
  """

  require Logger

  import Kalevala.Character.Conn

  alias Kantele.Character.Combat
  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.Character.Teleport

  # 真正的模块名是 `Kantele.Feature.Damage`（文件 lib/kantele/feature_damage.ex）。
  # 之前按文件名臆测成 `Kantele.FeatureDamage`，于是八卦阵第一次扣血就把
  # **角色进程**炸了（UndefinedFunctionError / module not available）。
  alias Kantele.Feature.Damage

  @doc "topic: trap/effect -> run/2"
  def run(conn, %{data: %{effects: effects}}) do
    {conn, texts} = apply_effects(conn, effects)

    character = current(conn)
    Records.save(character)

    conn
    |> put_character(character)
    |> render_all(texts)
  end

  # **`put_character/2` 只是把角色暂存进 private.update_character，并不改
  # conn.character**（见 Kalevala.Character.Conn）。所以连续施加多个副作用时，
  # 每次都必须读「暂存后的那个」，否则后一条会拿到旧角色、覆盖掉前面几条
  # 的成果 —— 五行迷宫脱困那三步（set_temp -> delete_prefix -> force_move）
  # 就会只剩最后一步生效。Teleport.teleport/2 也是这么读的。
  defp current(conn), do: conn.private.update_character || conn.character

  # 统一用 put_character（暂存语义），别直接改 conn.character
  defp stage(conn, character), do: put_character(conn, character)

  defp render_all(conn, texts) do
    Enum.reduce(texts, conn, fn text, acc ->
      render(acc, CommandView, "text", %{text: text})
    end)
  end

  # ---- 逐条执行，返回 {conn, 累积的提示文本} ----

  defp apply_effects(conn, effects) do
    Enum.reduce(effects, {conn, []}, fn effect, {conn, texts} ->
      apply_effect(conn, effect, texts)
    end)
  end

  # #65 五毒教练毒室延时结算伪效果（等价 LPC start_call_out("liandu", me)）：
  # 在角色进程内完成技能/背包/奖励落盘，故由 TrapEvent 直接调用结算函数。
  defp apply_effect(conn, {:wudu_finish_liandu, key, lvl}, texts) do
    {Kantele.World.RoomActions.Wudu.Liandu.Lianzhi.finish(conn, key, lvl), texts}
  end

  # 北京炼丹房延时结算伪效果（等价 LPC start_call_out("liandan", me)）：
  # 在角色进程内完成扣血/发物/技能提升落盘。
  defp apply_effect(conn, {:liandan_finish}, texts) do
    {Kantele.World.RoomActions.Beijing.LiandanFang.Liandan.finish(conn), texts}
  end

  # 北京后林采药延时结算伪效果（等价 LPC start_call_out("cai", me)）：
  # 在角色进程内完成扣血/发物/技能提升落盘。
  defp apply_effect(conn, {:cai_finish}, texts) do
    {Kantele.World.RoomActions.Beijing.LiandanLin.Cai.finish(conn), texts}
  end

  # 关外伐木场延时结算伪效果（等价 LPC start_call_out("working", me)）：
  # 在角色进程内完成 qi 扣除、压晕判定、物品发放、经验奖励落盘。
  defp apply_effect(conn, {:famu_finish}, texts) do
    {Kantele.World.RoomActions.Guanwai.Famu.finish(conn), texts}
  end

  # #65 千蛛万毒手秘笈 1 秒延时研读判定
  defp apply_effect(conn, {:wudu_perform, skill, perform}, texts) do
    {Kantele.World.ItemActions.WuduQianzhumiji.finish_perform(conn, skill, perform), texts}
  end

  # 关外华盖峰/梯云峰「刀剑归真」16 段延时对白（等价 LPC call_out("learn_blade"/"learn_sword", 3, me)）
  defp apply_effect(conn, {:yanlian_step, room_id}, texts) do
    {Kantele.World.RoomActions.Guanwai.YanlianStory.step(conn, room_id), texts}
  end

  defp apply_effect(conn, {:set_temp, key, value}, texts) do
    # LPC set_temp/3
    meta = PlayerMeta.put_temp(current(conn).meta, key, value)
    {stage(conn, %{current(conn) | meta: meta}), texts}
  end

  defp apply_effect(conn, {:add_temp, key, delta}, texts) do
    # LPC add_temp/3：缺失键从 0 起步累加（如老秀才每次求教消耗 mark/朱 1 点）。
    meta = PlayerMeta.add_temp(current(conn).meta, key, delta)
    {stage(conn, %{current(conn) | meta: meta}), texts}
  end

  defp apply_effect(conn, {:delete_temp, key}, texts) do
    # LPC delete_temp("bagua/count") —— 只删这一个键。
    # 与下面的 delete_prefix（delete_temp("bagua")，删整棵子树）是两回事。
    meta = current(conn).meta
    {stage(conn, %{current(conn) | meta: PlayerMeta.delete_temp(meta, key)}), texts}
  end

  defp apply_effect(conn, {:delete_prefix, prefix}, texts) do
    # LPC delete_temp("wuxing") 删的是整棵子树，不是单个键。
    # PlayerMeta.delete_temp/2 只删精确键，所以这里自己按前缀过滤。
    meta = current(conn).meta

    kept =
      meta.temp
      |> Enum.reject(fn {k, _} -> String.starts_with?(k, prefix) end)
      |> Map.new()

    # 注意暂存的是**角色**（current(conn)），不是 meta ——
    # put_character/2 的第二个参数是角色本身。
    {stage(conn, %{current(conn) | meta: %{meta | temp: kept}}), texts}
  end

  # 少林山门戒律院分支（d/shaolin/guangchang1.c valid_leave）：
  # LPC `me->set("guilty", 1/2)` → PlayerMeta.guilty（已落盘字段，见 records.ex:63）
  # #738 华山风清扬授予独孤九剑时 `improve_skill("martial-cognize", 1500000)`。
  # ex 以等级表达技能成长，故每项 +levels 级（UCL improve_skills 缺省每项 1 级）。
  defp apply_effect(conn, {:improve_skill, skill, levels}, texts)
       when is_binary(skill) and is_integer(levels) and levels > 0 do
    meta = current(conn).meta

    stats =
      Enum.reduce(1..levels, meta.stats, fn _, acc ->
        elem(Kantele.Character.SkillUpgrade.improve(acc, skill), 0)
      end)

    {stage(conn, %{current(conn) | meta: %{meta | stats: stats}}), texts}
  end

  # #993 洪七公降龙十八掌子技能：LPC `set_skill(sub_skill, 10)`。
  defp apply_effect(conn, {:set_skill, skill, level}, texts)
       when is_binary(skill) and is_integer(level) and level >= 0 do
    meta = current(conn).meta
    stats = Stats.set_skill(meta.stats, skill, level)
    {stage(conn, %{current(conn) | meta: %{meta | stats: stats}}), texts}
  end

  defp apply_effect(conn, {:set_guilty, value}, texts) do
    meta = current(conn).meta
    {stage(conn, %{current(conn) | meta: %{meta | guilty: value}}), texts}
  end

  # LPC `me->set("combat/K_record", ...)` / `set("combat/shen_record", ...)`。
  # ex 把 LPC set() 属性统一放 meta.env（见 records.ex 的 env 注释），
  # 与剃度 ShaolinKneel 写入的 :K_record / :shen_record 同源。
  defp apply_effect(conn, {:set_env, key, value}, texts) do
    meta = current(conn).meta
    env = Map.put(Map.get(meta, :env) || %{}, key, value)
    {stage(conn, %{current(conn) | meta: %{meta | env: env}}), texts}
  end

  # 剧情守护进程（`adm/daemons/story/*.c` 的 `give_gift`）：LPC
  # `ob->set("story/sanfenjian", 1)` → 持久剧情标记 `meta.marks[key]`。
  # 与 `set_env` 的区别：marks 是专门落盘的字段（`PlayerMeta.put_mark/3`），
  # 而 `set("...")` 的其它属性走 env。两者不可互换（`PlayerMeta.mark/2` 只读 marks）。
  defp apply_effect(conn, {:set_mark, key, value}, texts) when is_binary(key) do
    meta = PlayerMeta.put_mark(current(conn).meta, key, value)
    {stage(conn, %{current(conn) | meta: meta}), texts}
  end

  # LPC `me->add("state/challenge", 1)`：摆擂应战次数须累加而非覆盖。
  defp apply_effect(conn, {:add_mark, key, delta}, texts)
       when is_binary(key) and is_integer(delta) do
    meta = current(conn).meta
    current_value = PlayerMeta.mark(meta, key) || 0
    new_meta = PlayerMeta.put_mark(meta, key, current_value + delta)
    {stage(conn, %{current(conn) | meta: new_meta}), texts}
  end

  # 剧情天象（`water.c` 的 random_gift）：LPC 一次性写
  # `jing/eff_jing/max_jing`、`jingli/eff_jingli/max_jingli`、`qi/eff_qi/max_qi`、
  # `neili/max_neili`、`food`、`water`。
  # ex 的 Vitals 把 `eff_*` 建模为「上限」：`receive_wound` 直接压 max_*
  # （见 vitals.ex 文档），故 `eff_qi`/`eff_jing` 对应 `:max_qi`/`:max_jing`，
  # `eff_jingli` 无独立字段（`jingli` 不受伤）。这里只写显式给出的键。
  defp apply_effect(conn, {:set_vitals, values}, texts) when is_map(values) do
    meta = current(conn).meta
    vitals = Enum.reduce(values, meta.vitals, fn {k, v}, acc -> Map.put(acc, k, v) end)
    {stage(conn, %{current(conn) | meta: %{meta | vitals: vitals}}), texts}
  end

  # #925 顾炎武学费：LPC `MONEY_D->player_pay(ob, money)` 按携带的钱币对象
  # 分面额找零；ex 只有扁平铜钱 `meta.coins`（见 economy/money.ex），故学费
  # 门判定「余额 >= cost」后由本effect 直接扣等额铜钱（余额不为负）。
  defp apply_effect(conn, {:pay_coins, amount}, texts) when is_integer(amount) and amount >= 0 do
    meta = current(conn).meta
    coins = Map.get(meta, :coins, 0) || 0
    new_meta = %{meta | coins: max(0, coins - amount)}
    {stage(conn, %{current(conn) | meta: new_meta}), texts}
  end

  defp apply_effect(conn, {:add, field, delta}, texts) do
    # LPC me->add("neili", -50) / add("combat_exp", -50) / add("dex", 1)
    meta = current(conn).meta

    new_meta =
      case field do
        :neili ->
          v = Map.get(meta.vitals, :neili, 0)
          %{meta | vitals: %{meta.vitals | neili: max(0, v + delta)}}

        :combat_exp ->
          s = meta.stats
          %{meta | stats: %{s | combat_exp: max(0, Map.get(s, :combat_exp, 0) + delta)}}

        :potential ->
          s = meta.stats
          %{meta | stats: %{s | potential: max(0, Map.get(s, :potential, 0) + delta)}}

        attr when attr in [:str, :dex, :con, :int] ->
          # 剧情 `add("dex", 1)` 等：先天属性无「不为负」下限语义（LPC 也不钳制），
          # 但负数写进属性会污染战斗公式，故沿用 combat_exp 的 max(0, _) 兜底。
          s = meta.stats
          %{meta | stats: Map.put(s, attr, max(0, Map.get(s, attr, 0) + delta))}

        :weiwang ->
          # LPC 摆擂临阵脱逃：`rob->add("weiwang", -rob->query("weiwang") / 10)`。
          # 威望可以为负（LPC add 不钳制），这里保留原值语义。
          s = meta.stats
          %{meta | stats: Map.put(s, :weiwang, Map.get(s, :weiwang, 0) + delta)}

        :score ->
          s = meta.stats
          %{meta | stats: Map.put(s, :score, max(0, Map.get(s, :score, 0) + delta))}

        other ->
          Logger.warning("陷阱副作用未知的 add 字段：#{inspect(other)}")
          meta
      end

    {stage(conn, %{current(conn) | meta: new_meta}), texts}
  end

  defp apply_effect(conn, {:damage, type, amount}, texts) do
    # LPC me->receive_damage("jing", 50)
    # 注意返回的是 {:ok, character} | {:error, reason}，不是裸角色 ——
    # 直接把返回值当角色暂存会把元组塞进 put_character/2。
    {apply_feature(conn, &Damage.receive_damage(&1, type, amount), :receive_damage), texts}
  end

  defp apply_effect(conn, {:wound, type, amount}, texts) do
    # LPC me->receive_wound("qi", 50)
    {apply_feature(conn, &Damage.receive_wound(&1, type, amount), :receive_wound), texts}
  end

  # LPC `if (! ob->is_busy()) ob->start_busy(3)`（物品驱蜂打中对手时）
  defp apply_effect(conn, {:start_busy_if_idle, rounds}, texts) do
    character = current(conn)
    combat = character.meta.combat || %Combat{}

    if Combat.busy?(combat) do
      {conn, texts}
    else
      {stage(conn, %{
         character
         | meta: %{character.meta | combat: Combat.start_busy(combat, rounds)}
       }), texts}
    end
  end

  defp apply_effect(conn, {:faint}, texts) do
    # LPC me->unconcious()
    {apply_feature(conn, &Damage.unconcious/1, :unconcious), texts}
  end

  defp apply_effect(conn, {:force_move, room_id}, texts) do
    # LPC me->move(__DIR__"andao2")
    #
    # 不能只改 conn.character.room_id —— 那样只是「改了状态」而不是「移动」：
    # 房间频道订阅还在旧房间、没发 leave/enter、客户端不重新 look，
    # 于是玩家看到的是「提示说掉进僧监、人还在原地」。
    # Teleport.teleport/2 复用了 MoveEvent.commit 的两段 Movement 事件机制。
    {Teleport.teleport(conn, room_id), texts}
  end

  # LPC `call_out` 回调里常见的 `if (environment(ob) != find_object("...")) return;`
  # 守卫：仅在行动者仍位于 expected_room_id 时才播文案并传送。
  defp apply_effect(conn, {:force_move_if_in, expected, dest, text}, texts) do
    if current(conn).room_id == expected do
      texts = if is_binary(text) and text != "", do: texts ++ [text], else: texts
      {Teleport.teleport(conn, dest), texts}
    else
      {conn, texts}
    end
  end

  defp apply_effect(conn, {:text, text}, texts) do
    {conn, texts ++ [text]}
  end

  # LPC call_out 回调里 `if (!objectp(ob)) return;` 隐含的「玩家还在目标房间」守卫。
  defp apply_effect(conn, {:text_if_in, expected_room, text}, texts) do
    if current(conn).room_id == expected_room and is_binary(text) and text != "" do
      {conn, texts ++ [text]}
    else
      {conn, texts}
    end
  end

  # LPC `ob = present(keyword, me); destruct(ob)`。
  defp apply_effect(conn, {:delete_item, keyword}, texts) do
    {_removed?, conn} = Kantele.World.RoomActions.Helpers.take_item(conn, keyword)
    {conn, texts}
  end

  # LPC `pai = new(item_id); pai->move(me)`。
  defp apply_effect(conn, {:give_item, item_id}, texts) do
    {Kantele.World.RoomActions.Helpers.give_item(conn, item_id), texts}
  end

  # LPC `present(child_id, present(container_id, environment(me)))` 后 destruct。
  defp apply_effect(conn, {:consume_container_item, room_id, container_id, child_id}, texts) do
    room_id
    |> Kantele.World.Room.item_instances_by_id()
    |> Enum.each(fn inst ->
      if Map.get(inst, :item_id) == container_id do
        contents = Kantele.World.Container.contents(inst)

        if Enum.any?(contents, &(Map.get(&1, :item_id) == child_id)) do
          remaining = Enum.reject(contents, &(Map.get(&1, :item_id) == child_id))

          Kantele.World.Room.update_item(room_id, inst.id, fn updated ->
            Kantele.World.Container.place_contents(updated, remaining)
          end)
        end
      end
    end)

    {conn, texts}
  end

  # LPC `if (!me->query("guan/王盘扬刀威名扬"))` 的一次性奖励门。
  defp apply_effect(conn, {:grant_once, mark, effects}, texts) when is_binary(mark) do
    meta = current(conn).meta

    if PlayerMeta.mark(meta, mark) do
      {conn, texts}
    else
      staged = stage(conn, %{current(conn) | meta: PlayerMeta.put_mark(meta, mark, 1)})
      {conn, inner_texts} = apply_effects(staged, effects)
      {conn, texts ++ inner_texts}
    end
  end

  # LPC `message_vision(...)` 的房间广播（桃花迷阵花瓣袭人）。
  # `$N` 由 `broadcast_vision/4` 换成 `{npc}`，VisionView 按接收者渲染
  # （行动者看到「你」，旁观者看到姓名）。
  defp apply_effect(conn, {:vision, template}, texts) when is_binary(template) do
    apply_vision_effect(conn, template, [], texts)
  end

  defp apply_effect(conn, {:vision, template, opts}, texts)
       when is_binary(template) and is_list(opts) do
    apply_vision_effect(conn, template, opts, texts)
  end

  # LPC `rob->lost()`：清空玩家侧 competitor，走与决斗落败相同的结算路径。
  defp apply_effect(conn, {:duel_lost}, texts) do
    {stage(conn, Kantele.Feature.Attack.lost(current(conn))), texts}
  end

  defp apply_effect(conn, effect, texts) do
    Logger.warning("未知的陷阱副作用：#{inspect(effect)}")
    {conn, texts}
  end

  defp apply_vision_effect(conn, template, opts, texts) do
    room_id = Map.get(current(conn), :room_id)

    conn =
      if is_binary(room_id) do
        Kantele.World.RoomActions.Helpers.broadcast_vision(conn, room_id, template, opts)
      else
        conn
      end

    {conn, texts}
  end

  # Kantele.Feature.Damage 的函数统一返回 {:ok, character} | {:error, reason}。
  # 这里解开：成功就暂存新角色，失败就**保持原状并记日志** ——
  # 陷阱不该因为扣血失败就把玩家进程搞崩。
  # 放在所有 apply_effect/3 之后，避免同 name/arity 子句被拆开触发编译告警。
  defp apply_feature(conn, fun, name) do
    case fun.(current(conn)) do
      {:ok, character} ->
        stage(conn, character)

      {:error, reason} ->
        Logger.warning("陷阱副作用 #{name} 失败：#{inspect(reason)}")
        conn

      other ->
        Logger.warning("陷阱副作用 #{name} 返回了预期外的值：#{inspect(other)}")
        conn
    end
  end
end
