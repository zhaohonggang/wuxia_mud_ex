# LPC→EX 命令系统审计差异报告 (P2)

> 审计角度：P2 命令系统
> 审计范围：LPC `cmds/*/` (310 个命令) vs EX `lib/kantele/character/commands/` (228 个命令)

## 1. 总体统计

| 指标 | LPC | EX |
|------|-----|-----|
| 命令总数 | 310 | 228 |
| LPC 有，EX 缺失 | — | 115 个 |
| EX 有，LPC 无 | — | 33 个（EX 特有） |

### LPC 命令按子目录分布

| 子目录 | 数量 | 说明 |
|--------|------|------|
| std | 79 | 标准玩家命令（go, get, drop, kill, wear 等） |
| usr | 67 | 玩家常用命令（buy, shop, news, finger 等） |
| arch | 46 | 架构师命令（ban, board, config, find, wizlock 等） |
| wiz | 41 | 巫师命令（cat, cp, edit, ls, more, rm 等） |
| skill | 39 | 技能命令（apprentice, practice, enforce, checkskill 等） |
| adm | 26 | 管理员命令（auth, dump, eval, query, reload 等） |
| chat | 5 | 频道命令（command, look, say, tell, who 等） |
| imm | 5 | 仙人命令（cpemote, edemote, flyto, recover, rnemote 等） |
| test | 2 | 测试命令（efun, test 等） |

## 2. LPC 有，EX 缺失的命令 (115 个)

### 2.1 核心玩家命令 (建议优先补齐)

| 命令 | LPC 位置 | 说明 |
|------|---------|------|
| buy | cmds/usr/buy.c | 购买 |
| shop | cmds/usr/shop.c | 商店 |
| list | cmds/usr/list.c | 列表 |
| ask | cmds/std/ask.c | 询问 |
| attack | cmds/std/attack.c | 攻击 |
| drop | cmds/std/drop.c | 丢弃 |
| get | cmds/std/get.c | 拾取 |
| go | cmds/std/go.c | 移动 |
| halt | cmds/std/halt.c | 停止 |
| hit | cmds/std/hit.c | 击打 |
| kill | cmds/std/kill.c | 杀戮 |
| makelove | cmds/std/makelove.c | 结拜 |
| put | cmds/std/put.c | 放置 |
| unwield | cmds/std/unwield.c | 卸载武器 |
| wear | cmds/std/wear.c | 穿戴装备 |
| watch | cmds/std/watch.c | 观战 |
| apprentice | cmds/skill/apprentice.c | 拜师 |
| enforce | cmds/skill/enforce.c | 强化 |
| practice | cmds/skill/practice.c | 练功 |
| myskill | cmds/skill/myskill.c | 查看技能 |

### 2.2 管理员/巫师/架构师命令 (视需求补齐)

| 命令 | LPC 位置 | 说明 |
|------|---------|------|
| auth | cmds/adm/auth.c | 授权 |
| dump | cmds/adm/dump.c | 转储 |
| eval | cmds/adm/eval.c | 求值 |
| linux | cmds/adm/linux.c | 执行 Linux 命令 |
| query | cmds/adm/query.c | 查询 |
| profile | cmds/adm/profile.c | 性能分析 |
| reclaim | cmds/adm/reclaim.c | 回收 |
| sp | cmds/adm/sp.c | 查看技能 |
| tongji | cmds/adm/tongji.c | 统计 |
| ban | cmds/arch/ban.c | 封禁 |
| board | cmds/arch/board.c | 公告板 |
| config | cmds/arch/config.c | 配置 |
| find | cmds/arch/find.c | 查找 |
| wizlock | cmds/arch/wizlock.c | 巫师锁定 |
| ... | ... | 还有 80+ 个管理员/巫师命令 |

### 2.3 已决议永久不做 (W5 四项)

| 命令 | LPC 位置 | 决议 |
|------|---------|------|
| ip | cmds/wiz/ip.c | W5 永久不做 |
| ipname | cmds/wiz/ipname.c | W5 永久不做 |
| sameip | cmds/arch/sameip.c | W5 永久不做 |
| snoop | cmds/usr/snoop.c | W5 永久不做 |

## 3. EX 特有命令 (33 个，非缺口)

| 命令 | 说明 |
|------|------|
| arena | 竞技场 |
| backpack | 背包 |
| bank | 银行 |
| channel | 频道 |
| commands | 命令列表 |
| duel | 决斗 |
| fire | 点火 |
| flee | 逃跑 |
| forge_customize | 锻造定制 |
| hints | 提示 |
| horse | 马匹 |
| hunt | 狩猎 |
| item | 物品 |
| jiali | 加力 |
| kao | 烤 |
| move | 移动 |
| note | 便笺 |
| pay | 支付 |
| quest_ask | 任务询问 |
| reload | 重载 |
| security | 安全 |
| sell | 出售 |
| shop_admin | 商店管理 |
| show | 显示 |
| waidi | 外敌入侵 |
| wizard_diagnostics | 巫师诊断 |
| wizard_operations | 巫师操作 |
| world_status | 世界状态 |
| zhuneili | 注内力 |

## 4. 结论（已被 §6 机械复核覆盖，作为历史快照）

§4 为审计初版快照，声称「LPC 310 vs EX 228，缺失 115 个」以及「核心玩家命令缺失 ~20 个 / 管理员命令缺失 ~80 个」。该结论已被 §6 2026-12-21 机械复核推翻：**真缺口为 0**。§4 所述「缺失」命令已在后续批次全部落地（店铺、attack、put/wear 等）或列入永久不做清单（W5 四项、snoop、qrcode、mudcore 演示命令等），其余为架构差异（LPC 内核运行时命令无 Elixir 等价）或 EX 特有命令。

现状口径以 §6 为准。

## 5. 建议

（已被 §6 覆盖，保留作为历史参考）

1. 优先补齐核心玩家命令（buy/shop/practice/attack/drop/get/go/kill/put/wear/apprentice 等）——已全部落地，无需新增任务
2. 管理员命令根据实际运维需求选择性补齐，不必全部复制
3. W5 四项保持永久不做
4. 每个补齐的命令需写入 `docs/*移植计划*.md`

---

## 6. 2026-12-21 机械复核补记（当前状态）

§2–§5 为历史初版快照；以下为按「LPC 命令文件 basename vs EX `commands.ex` `parse/3` 字面量动词」重新机械比对后的当前判定，作为唯一现状口径。

### 6.1 玩家可见命令（`cmds/std` + `cmds/usr` + `cmds/skill` + `cmds/chat`）

差集仅 8 项，逐条判定 **0 真缺口**：

| 差集命令 | 判定 | 依据 |
|---|---|---|
| `dismiss` / `form` / `kick` / `with` | 非缺口 | 由 `team <子命令>` 覆盖（team_command 含 with/accept/refuse/dismiss/kick/form） |
| `minimal_world_v2` | 非命令 | 目录产物，minimal_world 区已列入永久不做清单 |
| `snoop` | INTENTIONAL_SKIP | W5 四项（ip/ipname/sameip/snoop）已决议永久不做 |
| `qrcode` | INTENTIONAL_SKIP | `cmds/usr/qrcode.c` 依赖外部 socket 连 `qrenco.de`（5.9.243.188:80）生成二维码，属外部服务依赖，不移植 |

§4 所列「核心玩家命令缺失 ~20 个」（buy/shop/practice/attack/drop/get/go/kill/put/wear 等）已在后续批次全部补齐：#5 店铺、#155 attack、P0-1 put、§63/§64 close/open、P2b、A-5 等；玩家可见命令表与 LPC 一一对应。

### 6.2 `mudcore/cmds/`（player 11 + wizard 30）

机械比对差集 17 项（`CRLF`/`all_inventory`/`call_other`/`children`/`colors`/`create_include`/`curl`/`emoji`/`functions`/`get_dir`/`heart_beats`/`livings`/`mudlists`/`objects`/`qrcode`/`unicode`/`users`/`variables`），判定 **INTENTIONAL_SKIP**：`mudcore/cmds/player/README.md` 明确「mudcore 框架演示用玩家指令，不建议游戏 LIB 集成」，均为 LPC 底层对象/efun/INTERMUD 调试演示命令，EX 为 Elixir/Phoenix 架构，无对应概念；`mudlists` 依赖的 `INTERMUD_D` 与既有 `mudlist`/`mudlist2` 同源（网络查询未建模，命令入口已占位）。

### 6.3 管理员/巫师命令（`cmds/adm` + `cmds/arch` + `cmds/wiz` + `cmds/imm`）

§4 所列「~80 个」中，入口与权限门类已由 Task #8 W1–W4（Mix VFS/status 替代）、P2b/P2c 命令批次（含 `f`/`sp`/`tongji`/`rinemote`/`telnet`/`updateall`/`updatei`/`edit`/`wizard` 与 11 个 `cmds/arch/` 命令）落地；剩余 `eval`/`dump`/`shutdown`/`profile`/`fcrypt`/`reclaim`/`recovermud` 等为 LPC 运行时内核操作，EX 无等价运行时，属架构差异，不单独按 LPC 复制。

---
历史审计脚本：`scripts/tmp/compare_commands.py`；结果文件：`scripts/tmp/lpc_ex_command_compare.json`
