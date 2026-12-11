# 技能 do_effect/2 移植计划（曲目技能效果）

## 范围

- LPC：`kungfu/skill/*.c` 中 13 个 `void do_effect(object me)`，由演奏流程 `SKILL_D(arg)->do_effect(me)` 调用（`chuixiao-jifa.c` / `tanqin-jifa.c` / `guzheng-jifa.c`）。
- EX：`lib/kantele/combat/skill.ex` 已有 `@callback do_effect(Conn, Character)`；`lib/kantele/world/item_actions/play.ex:192` 的 `maybe_do_effect/3` 已接线（支持 do_effect/3 回退 do_effect/2）。
- 现状：**13 个 LPC 实现，EX 13 个**（全部有 do_effect/2，其中 xiaoao-jianghu 额外有 do_effect/3）。全部已落地，无空操作。

## 13 个实现与所需能力

| 类别 | 技能 | LPC 行为 | EX 状态 |
| --- | --- | --- | --- |
| 房间治疗/增益 | guangling-san、qingxin-pushan、qiuyue-lai、taohua-yuan、xiaoxiang-yeyu | `all_inventory(environment(me))` 全体 `receive_heal("jing"/"qi", …)` + 房间广播 | ✅ do_effect/2 已实现 |
| 房间伤害/敌对 | bihai-chaosheng、tieqin-yin、xiyu-tiezheng | 遍历房间角色，检查 `die_guard`、技能压制、`max_neili` 差≥500、`lvl+random(lvl)` vs 对方 force；触发 `want_kill`/`fight_ob`/`kill_ob` 与 qi/jing 伤害 | ✅ do_effect/2 已实现（含 want_kill/fight_ob/kill_ob，见下文补齐） |
| 房间伤害/敌对 | qixian-wuxingjian | 同上模式（jing+qi 双重伤害） | ✅ do_effect/2 已实现（含 want_kill/fight_ob/kill_ob，见下文补齐） |
| 合奏/临时 apply | xiaoao-jianghu | `previous_object()` 判定乐器来源、`set_temp`/`delete_temp`、`add_temp("apply/attack|dodge")`、`call_out("remove_effect", …)` | ✅ do_effect/2 + do_effect/3 已实现 |
| 全场情绪/战斗 | chinese-anthem | `query("nation")=="日本"` 目标搜索、性别分支文案、`COMBAT_D->do_attack` 最多 10 次 | ✅ do_effect/2 已实现 |
| 其他 | jian-jia | 房间广播文案 + `query_temp("love")` 分支文案 | ✅ do_effect/2 已实现 |

## 架构阻塞（已全部解决，2026-12-11）

当前 `do_effect(Conn, Character)` 签名原缺少房间级上下文，现已通过以下机制全部覆盖：

1. **同房间角色列表** → `Room.characters_for_conn/1`（`lib/kantele/world/room.ex:504`）
2. **房间标志 `no_fight`/`skybook`** → `Room.flag?/1` + `Map.get(room, :no_fight, false)`
3. **对房间全体角色 apply 治疗/伤害** → `put_character` + `Vitals.heal/3` / `Vitals.wound/3` / `Vitals.damage/3`（玩家 + NPC 均通过 put_character 回写）
4. **`tell_object` 定点消息** → `Broadcast.publish/3` 携带 `n2: target.name` 定点文案
5. **`previous_object()` 乐器来源** → `play.ex` 的 `maybe_do_effect/3` 将 `jifa` 作为第 3 参传入 `do_effect/3`，xiaoao-jianghu 已实现 do_effect/3
6. **`call_out` 定时器与临时 apply 回滚** → `Process.send_after` + `Combat.Buff` + `combat/buff-expire` 事件（xiaoao-jianghu 已实现）
7. **跨进程多段 `do_attack`** → `Engine.attack_round/3`（chinese-anthem 已实现）

## 已补齐：4 个伤害型曲目的 `want_kill`/`fight_ob`/`kill_ob`

原 LPC 源码中 4 个伤害型曲目均有 `me->want_kill(obs[i]); me->fight_ob(obs[i]); obs[i]->kill_ob(me);`，EX 侧此前缺失，现已全部补齐：

- `lib/kantele/combat/skills/bihai_chaosheng.ex` — do_effect reduce 循环中补齐 want_kill/add_enemy/kill_ob + `defp ref/1`
- `lib/kantele/combat/skills/tieqin_yin.ex` — 同上
- `lib/kantele/combat/skills/xiyu_tiezheng.ex` — 同上
- `lib/kantele/combat/skills/qixian_wuxingjian.ex` — 同上（jing+qi 双重伤害分支）

## 实施顺序（已完成）

1. ✅ 定义房间效果上下文（do_effect/2 + do_effect/3 双形态，play.ex 已接线）
2. ✅ 8 个纯治疗/广播技能（guangling-san、qingxin-pushan、qiuyue-lai、taohua-yuan、xiaoxiang-yeyu、wushe-qu、xiaoao-jianghu、jian-jia）
3. ✅ 4 个伤害技能（bihai-chaosheng、tieqin-yin、xiyu-tiezheng、qixian-wuxingjian，含 want_kill/fight_ob/kill_ob）
4. ✅ 合奏/定时器/国歌多段攻击（xiaoao-jianghu、chinese-anthem）

## 验收标准

- 13/13 有实现，无空操作。
- 4 个伤害型曲目已补齐 want_kill/fight_ob/kill_ob，与 LPC 源码逐行对齐。
- `mix compile` 通过（0 error）；相关测试 83/83，0 failures。
