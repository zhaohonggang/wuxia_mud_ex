# 狂怒体系（craze / jianu）LPC → EX 移植计划

> 状态：**全部落地（2026-12-11）**
> 回源：`C:\files\git\mud`
> 触发：2026-12-11 记忆/文档审计时，`docs/combat-system.zh-CN.md:92` 仍写
> 「毒、狂怒值(jianu)、团队/仇杀系统未移植」，逐项回源核实后确认真实缺口。
>
> ## 📌 归档声明 · 全库待办清零（2026-12-11 复核）
> G1–G8 为移植前的「缺口」快照，均已在 §2「实施项（全部落地）」中逐项闭合：
> Craze.max_craze/1 + current/put_current/improve/cost 已落地；jianu 存 meta.env（落盘）；
> combatd.c:684-696 主加伤已接入 damage_calc；baihua-cuoquan 加伤已补；hp 已显示愤怒；
> pique_command 已逐行对齐 LPC cmds/skill/pique.c。
> 下方 §1.3「EX 侧现状（缺口）」表为历史快照，**不再作为待办**。
> 唯一剩余未执行项 = UG-12 全量回归（等用户授权）。

## 一、回源结论

### 1.1 LPC 侧结构

| 概念 | LPC 位置 | 存储 | 持久化 |
|------|----------|------|--------|
| `craze`（愤怒值当前量） | `clone/user/user.c:33` `nosave int craze = 0;` | 对象变量 | **否**（`nosave`） |
| `query_max_craze()` | `clone/user/user.c:977-994` | 按 `query("character")` 人格返回 | — |
| `improve_craze(n)` | `clone/user/user.c:1036-1051` | 加，超上限截断，返回**有效增量** | — |
| `cost_craze(n)` | `clone/user/user.c:1054-1068` | 减，不足则扣光，返回**有效消耗** | — |
| `is_most_craze()` | `clone/user/user.c:997-1000` | `craze > 0 && craze >= max` | — |
| `craze_of_die(killer)` | `clone/user/user.c:1009-1014` | `craze = query_max_craze()` | — |
| `jianu`（每击投入几点愤怒） | `cmds/skill/pique.c` `me->set("jianu", pts)` | **dbase 顶层键** | **是** |

`query_max_craze()` 三档（`CRAZE_LIMIT_1/2/3`）：
光明磊落 5000 / 心狠手辣 4000 / 国士无双 6000 / 其余 0。

### 1.2 `jianu` 的全部消费点（回源穷举）

| # | 位置 | 语义 |
|---|------|------|
| 1 | `adm/daemons/combatd.c:684-696` | **主加伤**：`damage_bonus += cost_craze(jianu)`；若剩余 craze > 1000 且 `random(jianu+200) > 200` → 暴怒文案 + `cost_craze(200+random(300))` + `damage_bonus += jianu*2` |
| 2 | `kungfu/skill/baihua-cuoquan.c:281-282` | 命中前置：`query_craze() > 2000 && query("jianu")` → `damage_bonus += jianu` |
| 3 | `cmds/usr/hp.c:221-232` | 状态显示：`【 愤 怒 】 craze/max (+jianu)`，`is_most_craze()` 时改显「竖发冲冠 / 怒火中烧」 |
| 4 | `kungfu/special/shenyan.c:105-111` | 特技「神眼」显示（同 hp 形状） |
| 5 | `cmds/skill/crattack.c:53` | 绝招「暴怒攻击」前置：`is_most_craze()` |

`pique.c` 上限公式：`special_skill/wrath` → `query_max_craze()/70`，否则 `/100`；
`max < 1` → 「你的性格不合，无法使用愤怒攻击。」

### 1.3 EX 侧现状（缺口）

| # | 缺口 | 证据 |
|---|------|------|
| G1 | `pique` 上限恒为 0 → 命令实质不可用 | `pique_command.ex:78-81` 读 `meta.damage.max_craze`，该键**全库无写入点** |
| G2 | 缺 `/100`、`/70` 除法与 `special_skill/wrath` 分支 | 同上 |
| G3 | 缺 `max < 1` 人格门、缺 `pts < 0` 文案 | `pique_command.ex:28` 用 `pts >= 0` 守卫后落到 `:error` 分支 |
| G4 | `jianu` 存 `meta.damage.jianu`（**不落盘**） | LPC 是 dbase 键（落盘）；`records.ex` save 列表不含 `damage` |
| G5 | `combatd.c:684-696` 主加伤**完全未建模** | `grep jianu lib/` 仅命令层与注释；`Fighter` 无 `jianu`/`craze` 字段 |
| G6 | `cost_craze` 语义未建模（只有 `improve_craze`） | `combat_event.ex:717-732` 只做 `min(current+craze, max)` |
| G7 | `baihua-cuoquan` 加伤未建模 | `baihua_cuoquan.ex:288-289` 自注「本引擎快照无 craze / jianu 字段，故未建模」 |
| G8 | `hp` 不显示愤怒 | `hp_command.ex` moduledoc 自承「不做…怒气明细」；`hp_view.ex` 无该行 |

## 二、实施项（全部落地）

### 2.1 新增 `Kantele.Combat.Craze`（对应 `clone/user/user.c` craze API）

- `max_craze/1`：人格 → 5000/4000/6000/0（唯一真源，`CombatEvent` 与
  `baihua_cuoquan`/`qishang_quan` 的本地副本收敛到此处）
- `current/1`、`put_current/2`：读写 `meta.damage.craze`（`nosave` 语义，
  不落盘，与 LPC `nosave int craze` 对齐）
- `improve/2` → `{有效增量, 新 craze}`（LPC `improve_craze`）
- `cost/2` → `{有效消耗, 新 craze}`（LPC `cost_craze`）
- `jianu/1`、`put_jianu/2`、`delete_jianu/1`：读写 `meta.env`（**落盘**，
  对齐 LPC dbase 顶层键；兼容 `atomize_env_keys` 产生的 atom / string 两种形状）
- `pique_max/1`：`max_craze / 70`（有 `special_skill/wrath`）或 `/ 100`

### 2.2 `Fighter` 增 `:jianu` / `:craze` 快照字段

`Engine.Fighter.from_character/1` 从 `meta.env` / `meta.damage` 取值，
供 `damage_calc` 与 `baihua_cuoquan.hit_ob` 读取（纯数据，符合 Fighter 契约）。

### 2.3 `Engine.damage_calc` 接入主加伤（`combatd.c:684-696`）

插入点：`damage_bonus` 以 `attacker.str + jiali` 起底之后、`force_bonus/2`
应用招式 `force%` **之前**（对齐 LPC 顺序：`query_str` → jianu → force%）。

RNG 次序严格照抄 LPC：`random(jianu+200)` → （命中时）`random(2)` → `random(300)`。

暴怒文案（剥色码，`$N`/`$n` 占位）：
- `$N大喝一声，双目圆睁，一股凌厉的杀气油然而起！\n`
- `$N奋不顾身的扑上前来，招招紧逼$n，毫不容情。\n`

消耗量经 `Round.attacker_craze_cost` 回传攻击方进程（`combat/attacker-cost`），
与既有 `attacker_craze`（`improve_craze`）**分列两个字段**，避免正负混淆。

### 2.4 `CombatEvent` 落地 craze 消耗

`apply_attacker_cost/9` 增 `craze_cost` 参数，按 `Craze.cost/2` 扣减；
`max_craze/1` 收敛到 `Craze.max_craze/1`。

### 2.5 `pique_command` 逐行对齐 `cmds/skill/pique.c`

- `max = pique_max/1`；`max < 1` → 「你的性格不合，无法使用愤怒攻击。」
- `pts < 0` → 「你只能用 none 表示不用愤怒，或数字表示每一击用几点愤怒值。」
- `pts > max` → 「你最多只能用 N 点愤怒值伤敌。」
- 存储改 `Craze.put_jianu/2`（`meta.env`，落盘）

### 2.6 `baihua_cuoquan.hit_ob` 补加伤

`if attacker.craze > 2000 and attacker.jianu > 0 → damage_bonus += jianu`，
置于 `damage_bonus < 150` / `skill < 150` 两道门**之前**（LPC 顺序）。

### 2.7 `hp` 显示愤怒

`hp_command` 传 `craze` / `max_craze` / `jianu` / `most_craze` / `personality`，
`hp_view` 增一行：
- `craze > 0` 且 `is_most_craze` → 「【 愤 怒 】 竖发冲冠 / 怒火中烧」
- `craze > 0` 未满 → 「【 愤 怒 】 craze/max (+jianu)」
- `craze == 0` → 「【 平 和 】 ---------」

### 2.8 文档

`docs/combat-system.zh-CN.md` §「有意简化」第 3 行改写：毒已建模、狂怒已建模、
团队/仇杀（`leagued.c` 结社 + 仇恨表）已在 `lib/kantele/league.ex` 落地，
不再作为「未移植」条目。

## 三、不在本计划范围（既有分歧，勿顺手改）

- `damage_calc` 把 `jiali` 并入 `damage_bonus` 起底（LPC `do_attack` 只用
  `query_str()` 起底，`jiali` 仅作 `force hit_ob` 第 4 参）。属**全局伤害公式**
  既有分歧，改动影响面极大，须单独立项 + 全量回归，本计划不动。
- `force hit_ob` 收到的第 3 参是**已应用 `force%`** 的 `damage_bonus`（LPC 是
  应用前的值）。同上，不顺手改。
- `craze_of_die`（死亡满怒）/`craze_of_defeated`（记仇人 id）/`is_most_craze`
  驱动的 `crattack` 前置：`crattack` 命令本体在 EX 侧是否移植需另核，
  本计划只保证 `Craze` 提供全部原语。

## 四、验证

- `mix compile` 0 error
- 定向测试：`craze_test` / `pique_command_test` / `engine` jianu / `baihua_cuoquan` / `hp_command`
