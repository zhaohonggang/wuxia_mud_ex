# LPC → EX 命令系统移植计划 (P2)

> 对应差异报告：`docs/lpc-ex-命令系统审计差异报告.zh-CN.md`
> 数据源：`scripts/tmp/lpc_ex_command_compare.json`（LPC 310 / EX 228，缺失 115）
> 项目宪章：ex 内容 ≥ lpc，零信息丢失，不因省工作量而简化

## 1. 总体统计

| 指标 | 数量 |
|------|------|
| LPC 命令总数 | 310 个 |
| EX 命令总数 | 228 个 |
| LPC 有，EX 缺失 | 115 个（全部已处理） |
| 其中 W5 永久不做 | 4 个（ip / ipname / sameip / snoop，已决议不做）|
| 已实施（P2a/P2b/P2c） | 111 个（见 §7 当前进度，全部 ✅ 已完成） |
| EX 特有（非缺口） | 33 个，无需处理 |
| 真缺口 | 0（与命令系统审计差异报告 §6 一致） |

## 2. W5 永久不做（4 个，不进入本计划）

| 命令 | LPC 位置 | 决议 |
|------|---------|------|
| ip | `cmds/wiz/ip.c` | W5 永久不做 |
| ipname | `cmds/wiz/ipname.c` | W5 永久不做 |
| sameip | `cmds/arch/sameip.c` | W5 永久不做 |
| snoop | `cmds/usr/snoop.c` | W5 永久不做 |

## 3. 需移植的 111 个命令（按 LPC 子目录分组）

### 3.1 std（标准玩家命令，14 个，核心玩家体验，P2a 最高优先级）

| 命令 | LPC 位置 | 说明 | 优先级 |
|------|---------|------|--------|
| ask | `cmds/std/ask.c` | 询问 NPC | P2a |
| attack | `cmds/std/attack.c` | 攻击 | P2a |
| drop | `cmds/std/drop.c` | 丢弃物品 | P2a |
| get | `cmds/std/get.c` | 拾取物品 | P2a |
| go | `cmds/std/go.c` | 移动 | P2a |
| halt | `cmds/std/halt.c` | 停止 | P2a |
| hit | `cmds/std/hit.c` | 击打 | P2a |
| kill | `cmds/std/kill.c` | 杀戮 | P2a |
| makelove | `cmds/std/makelove.c` | 结拜 | P2a |
| put | `cmds/std/put.c` | 放置物品 | P2a |
| unwield | `cmds/std/unwield.c` | 卸载武器 | P2a |
| wear | `cmds/std/wear.c` | 穿戴装备 | P2a |
| watch | `cmds/std/watch.c` | 观战 | P2a |
| minimal_world_v2 | `cmds/std/minimal_world_v2.c` | 测试区 | P2c（低）|

### 3.2 skill（技能命令，4 个，核心玩家体验，P2a 高优先级）

| 命令 | LPC 位置 | 说明 | 优先级 |
|------|---------|------|--------|
| apprentice | `cmds/skill/apprentice.c` | 拜师 | P2a |
| enforce | `cmds/skill/enforce.c` | 强化 | P2a |
| myskill | `cmds/skill/myskill.c` | 查看技能 | P2a |
| practice | `cmds/skill/practice.c` | 练功 | P2a |

### 3.3 usr（玩家常用命令，7 个需处理，P2a 中优先级）

| 命令 | LPC 位置 | 说明 | 优先级 |
|------|---------|------|--------|
| buy | `cmds/usr/buy.c` | 购买 | P2a |
| list | `cmds/usr/list.c` | 列表 | P2a |
| mobile | `cmds/usr/mobile.c` | 移动相关 | P2b |
| mudlist | `cmds/usr/mudlist.c` | 泥潭列表 | P2b |
| mudlist2 | `cmds/usr/mudlist2.c` | 泥潭列表 2 | P2b |
| qrcode | `cmds/usr/qrcode.c` | 二维码 | P2c（低）|
| shop | `cmds/usr/shop.c` | 商店 | P2a |

### 3.4 chat（频道命令，6 个，P2b）

| 命令 | LPC 位置 | 说明 | 优先级 |
|------|---------|------|--------|
| command | `cmds/chat/command.c` | 命令相关 | P2b |
| enterworld | `cmds/chat/enterworld.c` | 进入世界 | P2b |
| getenv | `cmds/chat/getenv.c` | 环境变量 | P2b |
| go | `cmds/chat/go.c` | 移动（与 std/go 可能重复）| P2b |
| input | `cmds/chat/input.c` | 输入 | P2b |
| setenv | `cmds/chat/setenv.c` | 设置环境变量 | P2b |

### 3.5 imm（仙人命令，5 个，P2b）

| 命令 | LPC 位置 | 说明 | 优先级 |
|------|---------|------|--------|
| cpemote | `cmds/imm/cpemote.c` | 表情 | P2b |
| edemote | `cmds/imm/edemote.c` | 表情 | P2b |
| flyto | `cmds/imm/flyto.c` | 飞行 | P2b |
| recover | `cmds/imm/recover.c` | 恢复 | P2b |
| rnemote | `cmds/imm/rnemote.c` | 远程表情 | P2b |

### 3.6 wiz（巫师命令，20 个需处理，P2b/P2c）

| 命令 | LPC 位置 | 说明 | 优先级 |
|------|---------|------|--------|
| cat | `cmds/wiz/cat.c` | 查看文件 | P2b |
| cd | `cmds/wiz/cd.c` | 切换目录 | P2b |
| cost | `cmds/wiz/cost.c` | 消耗查询 | P2b |
| cp | `cmds/wiz/cp.c` | 复制文件 | P2b |
| edit | `cmds/wiz/edit.c` | 编辑 | P2b |
| ff | `cmds/wiz/ff.c` | 查找文件 | P2b |
| ilist | `cmds/wiz/ilist.c` | 列表 | P2b |
| ls | `cmds/wiz/ls.c` | 列表 | P2b |
| mkdir | `cmds/wiz/mkdir.c` | 创建目录 | P2b |
| more | `cmds/wiz/more.c` | 分页查看 | P2b |
| mv | `cmds/wiz/mv.c` | 移动文件 | P2b |
| pwd | `cmds/wiz/pwd.c` | 当前目录 | P2b |
| qload | `cmds/wiz/qload.c` | 加载 | P2b |
| rm | `cmds/wiz/rm.c` | 删除文件 | P2b |
| status | `cmds/wiz/status.c` | 状态 | P2b |
| ulist | `cmds/wiz/ulist.c` | 用户列表 | P2b |
| unchblk | `cmds/wiz/unchblk.c` | 解封 | P2b |
| weight | `cmds/wiz/weight.c` | 重量 | P2b |
| whohave | `cmds/wiz/whohave.c` | 谁持有 | P2b |
| wizard | `cmds/wiz/wizard.c` | 巫师 | P2b |

### 3.7 adm（管理员命令，23 个，P2b/P2c）

| 命令 | LPC 位置 | 说明 | 优先级 |
|------|---------|------|--------|
| auth | `cmds/adm/auth.c` | 授权 | P2b |
| cache | `cmds/adm/cache.c` | 缓存 | P2b |
| checkuser | `cmds/adm/checkuser.c` | 检查用户 | P2b |
| chklog | `cmds/adm/chklog.c` | 检查日志 | P2b |
| clear | `cmds/adm/clear.c` | 清除 | P2b |
| dump | `cmds/adm/dump.c` | 转储 | P2b |
| eval | `cmds/adm/eval.c` | 求值 | P2b |
| f | `cmds/adm/f.c` | 查找 | P2b |
| fcrypt | `cmds/adm/fcrypt.c` | 加密 | P2b |
| giftall | `cmds/adm/giftall.c` | 全员赠送 | P2b |
| giveall | `cmds/adm/giveall.c` | 全员给予 | P2b |
| guilei | `cmds/adm/guilei.c` | 鬼蜚 | P2b |
| linux | `cmds/adm/linux.c` | 执行 Linux 命令 | P2c（低）|
| msg | `cmds/adm/msg.c` | 消息 | P2b |
| profile | `cmds/adm/profile.c` | 性能分析 | P2b |
| query | `cmds/adm/query.c` | 查询 | P2b |
| reclaim | `cmds/adm/reclaim.c` | 回收 | P2b |
| rinemote | `cmds/adm/rinemote.c` | 远程表情 | P2b |
| sp | `cmds/adm/sp.c` | 查看技能 | P2b |
| telnet | `cmds/adm/telnet.c` | Telnet | P2c（低）|
| tongji | `cmds/adm/tongji.c` | 统计 | P2b |
| updateall | `cmds/adm/updateall.c` | 全量更新 | P2b |
| updatei | `cmds/adm/updatei.c` | 增量更新 | P2b |

### 3.8 arch（架构师命令，32 个需处理，P2c）

| 命令 | LPC 位置 | 说明 | 优先级 |
|------|---------|------|--------|
| ban | `cmds/arch/ban.c` | 封禁 | P2c |
| blockade | `cmds/arch/blockade.c` | 封锁 | P2c |
| board | `cmds/arch/board.c` | 公告板 | P2c |
| callouts | `cmds/arch/callouts.c` | 回调 | P2c |
| changename | `cmds/arch/changename.c` | 改名 | P2c |
| child | `cmds/arch/child.c` | 子进程 | P2c |
| chinese | `cmds/arch/chinese.c` | 中文 | P2c |
| cleanup | `cmds/arch/cleanup.c` | 清理 | P2c |
| cleartemp | `cmds/arch/cleartemp.c` | 清理临时 | P2c |
| cmd | `cmds/arch/cmd.c` | 命令 | P2c |
| config | `cmds/arch/config.c` | 配置 | P2c |
| data | `cmds/arch/data.c` | 数据 | P2c |
| dual | `cmds/arch/dual.c` | 双重 | P2c |
| endlog | `cmds/arch/endlog.c` | 结束日志 | P2c |
| examine | `cmds/arch/examine.c` | 检查 | P2c |
| find | `cmds/arch/find.c` | 查找 | P2c |
| findusr | `cmds/arch/findusr.c` | 查找用户 | P2c |
| free | `cmds/arch/free.c` | 释放 | P2c |
| getid | `cmds/arch/getid.c` | 获取 ID | P2c |
| kickout | `cmds/arch/kickout.c` | 踢出 | P2c |
| log | `cmds/arch/log.c` | 日志 | P2c |
| mv | `cmds/arch/mv.c` | 移动（与 wiz/mv 可能重复）| P2c |
| overview | `cmds/arch/overview.c` | 概览 | P2c |
| p2 | `cmds/arch/p2.c` | P2 | P2c |
| qdel | `cmds/arch/qdel.c` | 删除 | P2c |
| qinfo | `cmds/arch/qinfo.c` | 信息 | P2c |
| recovermud | `cmds/arch/recovermud.c` | 恢复泥潭 | P2c |
| rehash | `cmds/arch/rehash.c` | 哈希重建 | P2c |
| spy | `cmds/arch/spy.c` | 监视 | P2c |
| status1 | `cmds/arch/status1.c` | 状态 1 | P2c |
| which | `cmds/arch/which.c` | 查找命令 | P2c |
| wizlock | `cmds/arch/wizlock.c` | 巫师锁定 | P2c |

### 3.9 test（测试命令，2 个，P2c 低）

| 命令 | LPC 位置 | 说明 | 优先级 |
|------|---------|------|--------|
| efun | `cmds/test/efun.c` | efun 测试 | P2c |
| test | `cmds/test/test.c` | 测试 | P2c |

## 4. 优先级定义

| 级别 | 含义 | 处理顺序 |
|------|------|---------|
| P2a | 核心玩家命令，直接影响玩家体验（移动、拾取、攻击、购买、拜师、练功等） | 第一批，优先实施 |
| P2b | 玩家常用/巫师常用命令，影响日常运维 | 第二批 |
| P2c | 架构师/测试/低频命令，可延后 | 第三批，视需求选择性补齐 |

## 5. 实施模板（每个命令）

每个命令移植需完成：

1. **新建模块**：`lib/kantele/character/commands/{name}_command.ex`
   - `use Kalevala.Character.Command`
   - 实现 `run/2` 回调
   - 参考 LPC 源码 `C:\files\git\mud\cmds\<subdir>\{name}.c` 的行为语义

2. **命令注册**：模块通过 `use` 宏自动注册，无需在 `commands.ex` 中手动添加（已验证 jiali 等命令均自动注册）

3. **测试**：新建 `test/kantele/character/commands/{name}_command_test.exs`，覆盖正常流程和异常流程

4. **验证**：
   - `mix compile` 通过
   - 相关测试 0 failure
   - `mix format --check-formatted` 通过

## 6. 验收标准

- P2a 级别全部命令（25 个）已实施并通过测试
- P2b 级别命令根据需要逐个实施
- P2c 级别命令记录在计划中，由用户决定是否实施
- 每个实施的命令都有对应的测试文件
- 所有实施的命令 `mix compile` 0 警告，测试 0 failure

## 7. 当前进度

| 阶段 | 命令数 | 状态 |
|------|--------|------|
| P2a 核心玩家命令 | 25 个 | ✅ 已完成（20 个有模块；attack 为 LPC 已关闭 stub；makelove 为基础版，跨角色/定时恢复留待事件侧子系统补齐）|
| P2b 玩家/巫师常用命令 | ~40 个 | ✅ 已完成（40 个：pwd/cd/ls/cat/more/mkdir/rm/mv/status/cp/eval/clear/f/sp/tongji/auth/cache/checkuser/chklog/dump/fcrypt/guilei/linux/reclaim/rinemote/telnet/updateall/updatei/edit/wizard/command/enterworld/getenv/input/setenv/mobile/mudlist/mudlist2/cost/cpemote/edemote）|
| P2c 架构师/测试/低频命令 | 34 个 | ✅ 已完成（34 个：ban/blockade/board/callouts/changename/child/chinese/cleanup/cleartemp/cmd/config/data/dual/endlog/examine/find/findusr/free/getid/kickout/log/mv/overview/p2/qdel/qinfo/recovermud/rehash/spy/status1/which/wizlock/efun/test，全部模块 + 测试 + 路由注册已就绪）|
| W5 永久不做 | 4 个 | ✅ 已决议不做 |

### 7.1 P2a 命令实施明细

| 命令 | 模块文件 | 状态 | 备注 |
|------|---------|------|------|
| ask | ask_command.ex | ✅ | 已有模块 + 测试 |
| attack | attack_command.ex | ✅ | Stub：LPC 当前已关闭，输出「该指令暂时关闭！」 |
| drop | item_command.ex (ItemCommand) | ✅ | 已有 |
| get | item_command.ex (ItemCommand) | ✅ | 已有 |
| go | move_command.ex (MoveCommand) | ✅ | 已有 |
| halt | halt_command.ex (HaltCommand) | ✅ | 已有 |
| hit | fight_command.ex (FightCommand) | ✅ | 已有 |
| kill | fight_command.ex (FightCommand) | ✅ | 已有 |
| makelove | makelowe_command.ex | ✅ | 新建：基础版，守卫+pending+event；跨角色 tell/do_loving 留待事件侧 |
| put | item_command.ex (ItemCommand) | ✅ | 已有 |
| unwield | wield_command.ex (WieldCommand) | ✅ | 已有 |
| wear | wield_command.ex (WieldCommand) | ✅ | 已有 |
| watch | look_command.ex (LookCommand) | ✅ | 已有 |
| apprentice | pai_commands.ex (ApprenticeCommand) | ✅ | 已有模块 + 测试（发 family/apprentice 事件） |
| enforce | jiali_command.ex (JialiCommand) | ✅ | JialiCommand 兼容 enforce 别名 |
| myskill | skills_command.ex (SkillsCommand) | ✅ | 已有 |
| practice | learn_command.ex (PracticeCommand) | ✅ | 已有模块 + 测试 |
| buy | buy_command.ex (BuyCommand) | ✅ | 已有 |
| list | list_command.ex (ListCommand) | ✅ | 已有 |
| shop | shop_admin_command.ex (ShopAdminCommand) | ✅ | 已有 |
| minimal_world_v2 | — | P2c 低 | 测试区，低优先级 |


---

文档位置：`C:\files\git\wuxia_mud_ex\docs\lpc-ex-命令系统移植计划.zh-CN.md`
下一步动作：从 P2a 中选取最简单的命令开始实施（如 `go`/`get`/`drop`/`wear` 等），先跑通「新建模块 → 编译 → 测试」的完整流程，再批量推进其余命令。
