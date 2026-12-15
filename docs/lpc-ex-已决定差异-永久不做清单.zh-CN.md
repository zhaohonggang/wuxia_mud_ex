# LPC 与 EX 已决定差异 — 永久不做清单

> **本文档用途**：记录 LPC 原版中有、EX 端已**决定永不实现**的差异项。
>
> **写入规则（铁律，不可违反）**：
> 1. **只有用户明确同意后，才能向本文档写入新项。** 助手不得自行增添。
> 2. **写入本文档的项，即决定永久不做。** 不再作为待办项（Task）、不再出现在移植计划的「待实现」清单中，不再跟踪进度。
> 3. 若未来用户改变主意，需先从本文档移除该项，才能重新立项实施。
>
> **现状**：ex ≥ LPC 原则仍适用于所有**未列入本清单**的 LPC 内容；本清单内的项是例外，由用户显式豁免。

---

## 已决定永不实施的差异项

| # | 差异项 | LPC 对应位置 | EX 决策 | 原因 / 备注 | 决策日期 |
|---|--------|-------------|---------|------------|----------|
| 1 | **tell 跨 MUD**（`@mud` / GTELL） | `cmds/std/tell.c` L27-34、L88-137（`remote_tell/7`、`GTELL->send_gtell`） | ❌ 永不实现 | ex 暂无 intermud 网络层，无跨 MUD 服务器连接；优先级低，用户确认不做。 | 2026-12-12 |
| 2 | **build**（`WizArch.not_modeled` 占位） | LPC 巫师构建/重启相关机制 | ❌ 永不实现 | 标记为 `WizArch.not_modeled` 占位，用户确认「确认不做」，全库唯一未迁移项。 | 2026-12-12 |
| 3 | **tell 离线回落**（`MESSAGE_D->send_msg_to` 等价） | `cmds/std/tell.c` L39-40 | ❌ 永不实现 | ex 暂无离线信箱/离线消息投递机制，无跨会话消息存储；用户确认不做。 | 2026-12-12 |
| 4 | **whisper scheme 扣精**（jing ≥100，扣 50） | `cmds/std/whisper.c` L41-46 | ❌ 永不实现 | ex scheme 系统使用 `conn.private[:scheme]` 作为运行态，与 whisper 检查所需的 `meta.temp["doing"]` 字段不一致；ex 暂无 scheme 命令触发此分支，用户确认不做。 | 2026-12-12 |
| 5 | **minimal_world 区（含 NPC 张铁生等商品）** | `d/minimal_world/*.c` — zone 不存在于 EX，NPC `张铁生` 的 vendor_goods（changjian/bupao/baozi/jiedusan）无迁移目标 | ❌ 永不实现 | minimal_world 是 LPC 新手区，EX 中无对应区文件，该区 NPC 及商品不予迁移；用户确认不做。 | 2026-12-13 |
| 6 | **`ip`（按 IP 分组统计在线玩家）** | `cmds/wiz/ip.c` — `users()` + `query_ip_number()` | ❌ 永不实现 | EX 的 `Kalevala.Character` / 连接层没有 IP 字段，也没有 `query_ip_number()` 等价访问器；为统计而采集并展示玩家 IP 会扩大隐私数据面。用户确认列入永久不做。 | 2026-12-14 |
| 7 | **`ipname`（查询玩家 IP 与地理位置）** | `cmds/wiz/ipname.c` — `query_ip_number()` + `IP_D->seek_ip_address()` | ❌ 永不实现 | 除缺少 IP 访问器外，EX 也没有 LPC `IP_D` 地理库；源码中该命令无显式权限门，直接移植存在额外隐私风险。用户确认列入永久不做。 | 2026-12-14 |
| 8 | **`sameip`（按 `last_from` 查同地址账号）** | `cmds/arch/sameip.c` — 遍历 `DATA_DIR + "login/"` 存档的 `last_from` | ❌ 永不实现 | EX 无 `last_from` 持久化、无登录存档 VFS，且底层仍是缺失的 IP 访问器；完整移植需新增全量账号 IP 采集，隐私面过大。用户确认列入永久不做。 | 2026-12-14 |
| 9 | **`snoop`（监听目标收到的消息 / `-i` 查看监听关系）** | `cmds/usr/snoop.c` — `snoop()`、`query_snooping/query_snoop`、写含 IP 的 `log/snoop` | ❌ 永不实现 | EX 仅有 `Kantele.Output.Snoop` 格式化层，没有输出旁路、`can_snoop` 状态与审计日志；监听玩家消息属高隐私能力，用户确认列入永久不做。 | 2026-12-14 |
| 10 | **`suicide`（自杀删档全流程）** | `cmds/usr/suicide.c`（157 行：busy/带活人守卫 → `-f` 管理密码二次校验 → 15 秒 `slow_suicide`/`halt_suicide` 倒计时 → rumor + `log_file("static/suicide")` → `tell_room` 化作轻烟 → `UPDATE_D->remove_user(id)` 级联删档） | ❌ 永不实现 | 用户明确指示列入永久不做清单，今后不要再碰。备注：此前会话已在工作树写入的 suicide 倒计时改动（`SuicideStepEvent` 等）未提交、未验证，后续不得再作待办推进；如需恢复必须先从本清单移除。 | 2026-12-14 |

---

## 如何添加新项（仅限用户操作）

如需将新的 LPC→EX 差异项记为「永久不做」，请：

1. 明确告知助手该项的 LPC 源位置与不做原因；
2. 助手将在本文档追加一行表格，并同步从相关移植计划文档中将其状态标记为「❌ 永不做」并从待办清单移除；
3. 之后该项不再出现在任何待办、任务或回归测试范围内。
