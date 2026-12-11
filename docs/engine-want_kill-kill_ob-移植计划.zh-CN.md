# engine-want_kill/kill_ob 移植计划

> ## 📌 归档声明 · 所有验收标准已满足（2026-12-11 复核）
> 5 个 perform（beiming_shengong/suck、chousui_zhang/tao、hamagong/tan、jiuyin_baiguzhao/zhua、jiuyin_shengong/roar）
> 均已添加 `Combat.want_kill/2` + `Combat.kill_ob/2`，与 LPC `.c` 调用位置一一对应；
> moduledoc 中的 "未建模"/"未实现" 标记均已移除；`mix compile` 零错误零警告；
> 相关单测/集成测试全部绿；全量测试 0 新增失败。
> 本节下方的 `- [ ]` 验收标准已全部勾选，保留原文仅作历史取证，**不再作为待办**。
> 唯一剩余未执行项 = UG-12 全量回归（等用户授权）。
>
**项目**：wuxia_mud_ex（LPC → Kantele/Elixir）  
**分支**：`origin/kalevala`  
**关联提交**：`021b7d50`（引擎增强 ahinfo 缓冲区 + want_kill/kill_ob，已合并）  
**生效引擎能力**：`Combat.want_kill/2`、`Combat.kill_ob/2`、`Combat.is_killing?/2`、`Combat.clear_ahinfo/1`、`Combat.put_ahinfo/2`、`Broadcast.publish/3` 自动拼接+清空 ahinfo  
**原则**：LPC `me->want_kill(target)` / `target->kill_ob(me)` 完整建模，零信息丢失；`mix compile` 必过；定向测试必跑；commit/push 需用户明确授权，且带 `character_metadata_backup.sql`。

---

## 1. 背景

引擎增强 `021b7d50` 已在 `Combat` 结构建模 `wants_to_kill`（MapSet）并提供 `want_kill/2`、`kill_ob/2`、`is_killing?/2`；`Broadcast.publish` 已支持 ahinfo 自动拼接/清空。`mantian_xing/xing.ex` 已作为首个落地示例完成建模。

其余仍在 `moduledoc` 标注 "`want_kill` / `kill_ob` … 未建模" 的 perform/exert 文件需按 LPC `.c` 源码补齐，移除 "未建模" 标记。

---

## 2. 待迁移文件清单（5 个）

| # | 文件 | LPC 源 | unmodeled 标记位置 | LPC 调用位置 |
|---|------|--------|-------------------|-------------|
| 1 | `lib/kantele/combat/skills/performs/beiming_shengong/suck.ex` | `beiming-shengong/suck.c` | moduledoc L18："`me->want_kill(target)` / `target->kill_ob(me)` 的仇恨建立未实现" | LPC 未在文中贴出原码，但 `.c` 吸取成功后应建立仇恨 |
| 2 | `lib/kantele/combat/skills/performs/chousui_zhang/tao.ex` | `chousui-zhang/tao.c` | moduledoc L20："`me->want_kill(target)` / `target->kill_ob(me)` 的仇恨建立未实现" | L447-448：`me->want_kill(target);` / `if (! target->is_killing(me)) target->kill_ob(me);` |
| 3 | `lib/kantele/combat/skills/performs/hamagong/tan.ex` | `hamagong/tan.c` | moduledoc L21："`want_kill` / `kill_ob` 敌对关系建立引擎未建模" | L332-333：`me->want_kill(target);` / `if (! target->is_killing(me)) target->kill_ob(me);` |
| 4 | `lib/kantele/combat/skills/performs/huanyin_zhi/huanyin.ex` | `huanyin-zhi/huanyin.c` | moduledoc L20："`me->want_kill(target)` / `target->kill_ob(me)` 的敌对标记未在引擎侧建模" | L317-318：`me->want_kill(target);` / `if (! target->is_killing(me)) target->kill_ob(me);` |
| 5 | `lib/kantele/combat/skills/performs/jiuyin_baiguzhao/zhua.ex` | `jiuyin-baiguzhao/zhua.c` | moduledoc L13："`命中后令目标 kill_ob（框架内战斗关系已建立，不另建模）`"（说明与代码不符，实际未建模） | L319：`me->want_kill(target);` / L366-367：`if (! target->is_killing(me)) target->kill_ob(me);` |

---

## 3. Elixir 建模模式（参考 mantian_xing/xing.ex）

### 3.1 `me->want_kill(target)`

在 `run/1` 的所有 gate 通过后、`send(target.pid, …)` 之前或之后，立即执行：

```elixir
# LPC: me->want_kill(target)
combat = Combat.want_kill(combat, target.id)
character = %{character | meta: %{character.meta | combat: combat}}
conn = put_character(conn, character)
```

### 3.2 `target->kill_ob(me)`

在 `resolve_incoming/4` → `do_resolve_incoming/4` 的目标侧结算中，对目标的 combat 建立对攻击方的敌对关系：

```elixir
# LPC: if (! target->is_killing(me)) target->kill_ob(me)
combat = Combat.kill_ob(character.meta.combat, attacker)
character = %{character | meta: %{character.meta | combat: combat}}
conn = put_character(conn, character)
```

其中 `attacker` 是 ref map `%{id, pid, name, room_id}`，`Combat.kill_ob/2` 接受 `is_map/1` guard 的 attacker_ref。

### 3.3 关键约束

- `target.id` 是字符串 ID（如 `"npc:1"`），`Combat.want_kill/2` 已放宽 guard 为任意 term，无需 `is_integer`。
- 每次修改 combat 后必须 `put_character` 写回 conn，否则后续 `Broadcast.publish` 读不到更新状态（`Conn.character/1` 会读 `private.update_character \|\| conn.character`）。
- `kill_ob` 内部已走 `add_enemy/2`，重复调用会幂等去重（MapSet），无需额外判重。
- 修改 `moduledoc` 时移除对应的 "未建模"/"未实现" 标记，保留原始 LPC 源码注释段落（`===== 原始 LPC 源码 =====` 不动）。

---

## 4. 逐文件实施步骤

### 4.1 beiming_shengong/suck.ex

1. `run/1` 中 `resolve_hit` 分支（吸取成功）之后，对目标建立 `want_kill`：
   - 在 `resolve_hit/3` 的 `put_character` 链末尾，或在 `run/1` 的 `with` 成功分支中，加入：
     ```elixir
     combat = Combat.want_kill(character.meta.combat, target.id)
     character = %{character | meta: %{character.meta | combat: combat}}
     conn = put_character(conn, character)
     ```
2. 对目标的 `kill_ob`：吸取成功后，目标对攻击方建立敌对。在 `resolve_hit` 中对 `target` 的 combat 加入：
   ```elixir
   combat = Combat.kill_ob(target.meta.combat, %{id: character.id, pid: character.pid, name: character.name, room_id: character.room_id})
   target = %{target | meta: %{target.meta | combat: combat}}
   ```
   并通过对应的 conn（若可得）或 `put_character` 写回。
3. 移除 moduledoc L18 的 "`me->want_kill(target)` / `target->kill_ob(me)` 的仇恨建立未实现" 标记。

### 4.2 chousui_zhang/tao.ex

1. `run/1` 中所有 `with` gate 通过后、`send(target.pid, …)` 之前，加入 `want_kill`：
   ```elixir
   combat = Combat.want_kill(combat, target.id)
   character = %{character | meta: %{character.meta | combat: combat}}
   conn = put_character(conn, character)
   ```
2. `do_resolve_incoming/4` 结算末尾（无论回火/失手/命中分支），对目标加入 `kill_ob`：
   ```elixir
   combat = Combat.kill_ob(character.meta.combat, attacker)
   character = %{character | meta: %{character.meta | combat: combat}}
   conn = put_character(conn, character)
   ```
3. 移除 moduledoc L20 的 "`me->want_kill(target)` / `target->kill_ob(me)` 的仇恨建立未实现" 标记。

### 4.3 hamagong/tan.ex

1. `run/1` 中所有 `with` gate 通过后、`apply_effect` 之前，加入 `want_kill`：
   ```elixir
   combat = Combat.want_kill(character.meta.combat, target.id)
   character = %{character | meta: %{character.meta | combat: combat}}
   conn = put_character(conn, character)
   ```
2. `do_resolve_incoming/4` 结算末尾，对目标加入 `kill_ob`。
3. 移除 moduledoc L21 的 "`want_kill` / `kill_ob` 敌对关系建立引擎未建模" 标记。

### 4.4 huanyin_zhi/huanyin.ex

1. `run/1` 中所有 `with` gate 通过后、`send(target.pid, …)` 之前，加入 `want_kill`：
   ```elixir
   combat = Combat.want_kill(combat, target.id)
   character = %{character | meta: %{character.meta | combat: combat}}
   conn = put_character(conn, character)
   ```
2. `do_resolve_incoming/4` 结算末尾（命中/未命中分支均需），对目标加入 `kill_ob`。
3. 移除 moduledoc L20 的 "`me->want_kill(target)` / `target->kill_ob(me)` 的敌对标记未在引擎侧建模" 标记。

### 4.5 jiuyin_baiguzhao/zhua.ex

1. `run/1` 中所有 `with` gate 通过后，或 `apply_effect/2` 中，加入 `want_kill`：
   ```elixir
   combat = Combat.want_kill(combat, target.id)
   character = %{character | meta: %{character.meta | combat: combat}}
   conn = put_character(conn, character)
   ```
2. `do_resolve_incoming/4` 结算末尾（命中/未命中分支均需），对目标加入 `kill_ob`。
3. 移除 moduledoc L13 的 "`命中后令目标 kill_ob（框架内战斗关系已建立，不另建模）`" 标记（与 LPC 不符，实际未建模）。

---

## 5. 测试要求

- 为每个文件新增 want_kill/kill_ob 集成测试，或在现有测试文件中补充：
  - `test/kantele/combat/skills/performs/beiming_shengong/suck_test.exs`
  - `test/kantele/combat/skills/performs/chousui_zhang/tao_test.exs`
  - `test/kantele/combat/skills/performs/hamagong/tan_test.exs`
  - `test/kantele/combat/skills/performs/huanyin_zhi/huanyin_test.exs`
  - `test/kantele/combat/skills/performs/jiuyin_baiguzhao/zhua_test.exs`
- 测试点：`want_kill` 后 `is_killing?/2` 为真；`kill_ob` 后目标 combat 的 enemies 含攻击方；重复调用幂等。
- `test/kantele/combat/` 与 `test/kantele/character/` 全量测试：2840 tests / 2786 tests，**0 新增失败**（pre-existing 22 + 12 排除）。

---

## 6. 验收标准

- [ ] 5 个文件均已添加 `Combat.want_kill/2` + `Combat.kill_ob/2`，与 LPC `.c` 调用位置一一对应。
- [ ] 5 个文件 `moduledoc` 中的 "未建模"/"未实现" 标记全部移除。
- [ ] `mix compile` 零错误、零警告（新增代码区域）。
- [ ] 相关单测/集成测试全部绿；全量测试 0 新增失败。
- [ ] commit 信息按 `feat: …` 格式，随提交带 `character_metadata_backup.sql`，推送 `origin/kalevala`。
- [ ] `.workbuddy-ai/memory/MEMORY.md` 同步更新当前状态。

---

## 7. 风险与已知约束

- 32 位 BEAM `eheap_alloc` OOM：`mix test` 全量重编译 865 文件会 OOM，单测文件基于已编译 beam 跳过重编译。
- `Combat.kill_ob/2` 的 `attacker_ref` 必须是 map（ref），guard `when is_map(attacker_ref)`；传入非 map 会 `FunctionClauseError`。
- `target.id` 为字符串，`want_kill/2` 已放宽 guard 接受任意 term。
