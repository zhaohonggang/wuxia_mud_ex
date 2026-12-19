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

## 4. 结论

**命令系统存在显著差距：** LPC 310 个命令 vs EX 228 个，缺失 115 个。

其中：
- **核心玩家命令缺失 ~20 个**（buy/shop/practice/attack/drop/get/go/kill/put/wear 等），这些直接影响玩家体验，建议优先补齐
- **管理员/巫师命令缺失 ~80 个**，这些主要影响运维，可根据实际需求选择性补齐
- **W5 四项已决议永久不做**（ip/ipname/sameip/snoop）
- **EX 特有命令 33 个**，非缺口，无需处理

## 5. 建议

1. 优先补齐核心玩家命令（buy/shop/practice/attack/drop/get/go/kill/put/wear/apprentice 等）
2. 管理员命令根据实际运维需求选择性补齐，不必全部复制
3. W5 四项保持永久不做
4. 每个补齐的命令需写入 `docs/*移植计划*.md`

---
审计脚本：`scripts/tmp/compare_commands.py`
结果文件：`scripts/tmp/lpc_ex_command_compare.json`
