# 技能 do_effect/2 移植计划（曲目技能效果）

## 范围

- LPC：`kungfu/skill/*.c` 中 16 个 `void do_effect(object me)`，由演奏流程 `SKILL_D(arg)->do_effect(me)` 调用（`chuixiao-jifa.c` / `tanqin-jifa.c` / `guzheng-jifa.c`）。
- EX：`lib/kantele/combat/skill.ex` 已有 `@callback do_effect(Conn, Character)`；`lib/kantele/world/item_actions/play.ex:192` 的 `maybe_do_effect/3` 已接线（未登记/未导出即空操作）。
- 现状：**16 个 LPC 实现，EX 0 个**。守卫使演奏不崩，但 LPC 的曲效完全缺失。

## 16 个实现与所需能力

| 类别 | 技能 | LPC 行为 |
| --- | --- | --- |
| 房间治疗/增益 | guangling-san、qingxin-pushan、qiuyue-lai、taohua-yuan、tieqin-yin、wushe-qu、xiaoxiang-yeyu、xiyu-tiezheng | `all_inventory(environment(me))` 全体 `receive_heal("jing"/"qi", …)` + 房间广播 |
| 房间伤害/敌对 | bihai-chaosheng、qixian-wuxingjian | 遍历房间角色，检查 `die_guard`、技能压制、`max_neili` 差≥500、`lvl+random(lvl)` vs 对方 force；触发 `want_kill`/`fight_ob`/`kill_ob` 与 qi/jing 伤害 |
| 合奏/临时 apply | xiaoao-jianghu、chuixiao/tanqin/guzheng 相关 | `previous_object()` 判定乐器来源、`set_temp`/`delete_temp`、`add_temp("apply/attack|dodge")`、`call_out("remove_effect", …)` |
| 全场情绪/战斗 | chinese-anthem | `query("nation")=="日本"` 目标搜索、性别分支文案、`COMBAT_D->do_attack` 最多 10 次 |
| 其他 | jian-jia 等 | 同上模式 |

## 架构阻塞（需先扩展契约）

当前 `do_effect(Conn, Character)` 只能改 conn/角色，拿不到：

1. 同房间角色列表（LPC `all_inventory(environment(me))`）；
2. 房间标志 `no_fight` / `skybook`；
3. 对其他角色发消息（`tell_object` / `message("vision", …, obs, ({me}))`）与对其施加伤害/治疗；
4. 定时器 `call_out("remove_effect", …)` 与临时 apply 到期回滚；
5. `previous_object()` 乐器来源判别；
6. `COMBAT_D->do_attack` 的多段攻击（与 #1647 同类）。

## 实施顺序

1. 定义房间效果上下文（如 `do_effect(conn, character, room_snapshot)`，可选 arity 3），由 `Play` 从房间进程取快照后传入；保留 arity 2 兼容。
2. 先迁移 8 个纯治疗/广播技能（无敌对，风险低），每种文案与数值逐条对照 LPC。
3. 再迁移 2 个伤害技能（需 `die_guard`、技能压制、敌对关系建模）。
4. 最后处理合奏 apply/定时器、国歌多段攻击（依赖 #1647）。
5. 每步：`mix compile`、定向测试、`mix test test/kantele/world/ test/kantele/combat/`、审计。

## 验收标准

- 16/16 有实现，或明确登记阻塞点与 LPC 行号。
- 不因守卫「空操作」而宣称已迁移；未实现的技能须在文档列出。
