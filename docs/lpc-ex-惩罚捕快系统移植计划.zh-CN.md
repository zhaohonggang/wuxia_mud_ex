# LPC → EX 惩罚/捕快系统移植计划（P11 缺口补齐）

> 对应 LPC `adm/daemons/punishd.c`。P11 T4-T6（惩罚者 NPC 行为、捕快、门派追杀 family_punish）已落地并通过测试（62 tests / 0 failures）。本计划针对剩余缺口：`need_punish` 屠戮惩罚目标未派发通用惩罚者。

## 1. 缺口说明

### LPC 原行为（`adm/daemons/punishd.c::monitor()`）

`monitor()` 每 `180 + random(60)` 秒扫描一次在线玩家，分三路派发：

1. **屠戮惩罚**：`combat_exp >= 100000 && combat/need_punish && !is_in_prison() && !is_ghost() && !wizardp() && environment()`
   - 目标按 `combat_exp` 降序排列
   - 从 `punishers` = (`CLASS_D("xiakedao") + "/zhangsan"`, `CLASS_D("xiakedao") + "/lisi"`) 中随机选一个**尚未加载**的通用惩罚者，调用 `punisher->start_punish(target, msg)` 追杀

2. **通缉抓捕**：`combat_exp < 300000 && query_condition("killer") && !is_ghost() && !is_in_prison() && !wizardp() && environment()`
   - 从 `catchers` = (`CLASS_D("misc") + "/zhang"`) 中随机选一个，调用 `punisher->start_catch(target)`

3. **门派追杀**（`family_punish()`）：`combat_exp >= 100000 && !no_fight && mapp(betrayer)`
   - 从 `family_punishers` 中按门派选惩罚者，每人每轮只派一个

### EX 现状

- `lib/kantele/world/punish_daemon.ex` `do_scan/1` 已正确筛选出 `punish_targets`（`need_punish`）和 `catch_targets`（`killer`）
- `dispatch_round/2` 只调用了 `family_punish/2`（门派追杀）和 `dispatch_catchers/1`（通缉抓捕）
- **`punish_targets`（屠戮惩罚）被计算并存入 state，但从未派发任何通用惩罚者** —— 与 LPC 第 1 路不符
- EX 世界数据中**没有** `xiakedao/zhangsan`、`xiakedao/lisi` 通用惩罚者 NPC（`data/world/xiakedao.ucl` 中仅有 `xiakedao_zhangsan2` 任务引用，无 `zhangsan`/`lisi` 角色块）
- `lib/kantele/world/npc_actions/punisher.ex` 已实现 `start_punish/2` 并支持 `punisher/kind == "xiakedao"`，但 PunishDaemon 不会为其 spawn 实例

### 影响

设置了 `combat/need_punish` 的高经验玩家（屠戶）不会被通用惩罚者追杀，玩家可逃脱应有的惩罚，违背“零信息丢失”原则。

## 2. 移植目标

在 EX 中复现 LPC `monitor()` 的第 1 路：筛选出 `need_punish` 目标后，从通用惩罚者池中随机选一个可用实例，派发 `start_punish` 追杀。

## 3. 实施步骤

### 3.1 补齐通用惩罚者 NPC 数据

在 `data/world/xiakedao.ucl`（或新增 `characters` 块）中定义两个通用惩罚者：

- `xiakedao/zhangsan`（张三）
- `xiakedao/lisi`（李四）

参考 LPC `CLASS_D("xiakedao") + "/zhangsan"`，设置：
- `id`: `characters.xiakedao_zhangsan` / `characters.xiakedao_lisi`
- `zone`: xiakedao（侠客岛）
- `env[:punisher/kind]`: `"xiakedao"`（供 `Punisher.npc_kind/1` 识别）
- 适当的武功/属性，使其具备追杀能力

### 3.2 PunishDaemon 增加通用惩罚者派发

在 `lib/kantele/world/punish_daemon.ex`：

1. 新增 `@generic_punishers` 属性，列表为 `["punisher_xiakedao_zhangsan", "punisher_xiakedao_lisi"]`（与 LPC `punishers` 对应，使用 EX NPC id 前缀 `punisher:`）
2. 在 `dispatch_round/2` 中，当 `result.scanned_at` 非 nil 时，增加对 `result.punish_targets` 的处理：
   - 按 LPC 逻辑：目标按 `combat_exp` 降序（`do_scan` 已排序）
   - 过滤出当前未在线的通用惩罚者（对应 LPC `filter_array(punishers, (: ! find_object($1) :)`）
   - 为每个目标随机选一个可用惩罚者，调用 `dispatch_family_punisher`-style 注入或直接 `spawn_generic_punisher/3`
   - 每个惩罚者只用一次（`aviable -= {punisher}`）
3. 新增 `spawn_generic_punisher/3`，复用 `spawn_punisher` 的 spawn 流程，发送 `punisher/start_punish` 事件（data 带 `target`、`family: "xiakedao"`、`msg: need_punish_reason`）

### 3.3 依赖注入支持（测试用）

在 `@default_deps` 和 `start_link` 选项中，增加可注入的 `:dispatch_generic_punisher`（`fun(target, reason, punisher_id) -> any`），供测试注入派发；未注入时走真实 spawn 流程。

### 3.4 测试

新增 `test/kantele/world/punish_daemon_generic_punisher_test.exs`，覆盖：

- `need_punish` 目标（`combat_exp >= 100_000` 且 `need_punish` 非空）会派发通用惩罚者
- 通用惩罚者按 `combat_exp` 降序匹配目标
- 已在线的惩罚者实例被跳过（对应 LPC `! find_object`）
- 每个通用惩罚者每轮只派一次
- 无可用通用惩罚者时不崩溃，目标保留在 `punish_targets`
- 依赖注入 `:dispatch_generic_punisher` 可被测试拦截

## 4. 验收标准

- `mix compile` 通过（exit code 0）
- `mix format --check-formatted` 通过
- `mix credo` 无新增警告
- `mix test test/kantele/world/punish_daemon_generic_punisher_test.exs` 0 failures
- 现有 P11 测试（`punish_daemon_test.exs`、`punish_daemon_family_punish_test.exs`、`punisher_test.exs`、`combat_punish_count_test.exs`）继续 0 failures
- 手工/定向验证：设置 `combat/need_punish` 的高经验玩家会被张三或李四追杀

## 5. 关联文件

- LPC 源：`C:\files\git\mud\adm\daemons\punishd.c`（`monitor()` 第 1 路、`punishers` 数组）
- EX 实现：`lib/kantele/world/punish_daemon.ex`（`dispatch_round/2`、`do_scan/1`）
- EX NPC 行为：`lib/kantele/world/npc_actions/punisher.ex`（`start_punish/2`）
- 世界数据：`data/world/xiakedao.ucl`（新增 zhangsan/lisi 角色块）
- 测试：`test/kantele/world/punish_daemon_test.exs`（现有筛选测试，保持绿）

## 6. 优先级与状态

P11 其余部分（T4-T6）已落地并验证。本缺口（屠戮惩罚通用惩罚者派发）**已实施并验证**（72 tests / 0 failures，含新增 10 个通用惩罚者测试）。世界数据 `clone_lib.ucl` 中已有 `punisher_xiakedao_zhangsan`/`punisher_xiakedao_lisi`，代码层 `PunishDaemon.dispatch_round/2` 现已派发通用惩罚者。
