# `ultra_questd.c` 可达性审计（2026-12-14）

## 结论

`adm/daemons/ultra_questd.c` 在当前 LPC 源码中是**不可达的死代码**，
不是需要移植的真实缺口。EX 不应为其补一整条任务链；本轮只保留审计记录，不改代码。

若未来明确要求「把 LPC 已废弃/不可达内容作为 EX 原创玩法复活」，需单独授权并另立计划。

## 证据

1. `adm/npc/nanxian.c:90-93` 是唯一把 `accept_ask/3` 暴露给玩家的入口：

   ```c
   mixed accept_ask(object who, string topic)
   {
       return ULTRA_D->accept_ask(this_object(), who, topic);
   }
   ```

2. `cmds/std/ask.c:103-110` 对 `accept_ask` 返回值的语义是：返回字符串则作为 NPC 话术显示并返回 1。
   因此 `ultra_questd.c:61-72` 的分支：

   ```c
   if (topic == "任务" || topic == "quest")
   {
       if (who->query("ultra_quest")) return "...";
       if (who->query("combat_exp") < 500000) return "...";
       if (who->query("score") < 200000) return "...";
       return "…嗯…这个…上面的营业证还没签发下来，你改天再来吧。";
       // 以下代码不可达
       ...
       generate_information(who);
       return 1;
   }
   ```

   `return` 在设置 `ultra_quest` 之前已发生，所以**没有任何玩家能进入 ultra_quest 状态**。

3. 全库 `ULTRA_D->` 调用点仅 4 处：

   - `adm/npc/nanxian.c:92` — 上述不可达入口。
   - `inherit/char/npc.c:267` — `ask_information`，要求玩家已有 `ultra_quest/next_npc` 或 `ultra_quest/npc`。
   - `inherit/char/npc.c:279` — `accept_object`，要求玩家已有 `ultra_quest/quest`。
   - `inherit/char/npc.c:288` — `need_accede`，要求玩家已有 `ultra_quest/quest/obj` 与 `next_npc`。

   后三处都只是兜底转发，且门槛状态只能由 daemon 自身在不可达路径里写入。

4. LPC 全库除 `ultra_questd.c` 自身外没有其它 `set("ultra_quest/...")` 写入点；
   `cmds/usr/accede.c:15-25` 也要求玩家已有 `ultra_quest/quest`，因此同样不可达。

5. `adm/etc/questlist/{npc,place,quest}` 共 17/516/34 行数据只被该 daemon 的
   `generate_information/1`、`give_quest/1`、`quest_going/2` 读取；随入口不可达而不可达。
   数据本身保留在 LPC，EX 不需要复制一份死数据。

## 与 EX 现有内容的关系

- `lib/kantele/character/events/give_event.ex:1640-1731` 中的 `ultra_give_item` /
  `dugubook` / `zhenjing1|2` 是**大宗师绝招 quest**（`kungfu/class/ultra/*.c`），
  与 `ultra_questd.c` 的无名神器线索链不是同一个系统；不要误判为该 daemon 已部分移植。
- EX 没有 `ultra_quest` 状态写入路径，这是**与当前 LPC 可达行为一致**，不是缺口。

## 决策

- 不移植 `ultra_questd.c`、不生成 `data/ultra_quests.json`、不注册 `accede`。
- 原计划的 U1–U5 子任务撤销，避免把 LPC 死代码当成需求。
- 本审计文档保留，作为「已审计且确认非缺口」的证据。
