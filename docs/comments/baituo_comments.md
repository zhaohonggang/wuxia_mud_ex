# baituo.comments.txt 迁移记录（#52，821 行 / 42 块）

`data/world/baituo.comments.txt` 共 821 行，42 个 LPC 源文件块（房间 4、NPC 10、物品 28），已逐块对照 LPC 源码、UCL 数据和 Elixir 引擎核对。

## 本轮实现与补齐（按主题）

### 一、房间（4 块）

1. **`cave.c` `valid_leave`**：UCL `rooms.cave.valid_leave` 保留 `dir == "in" && present("mang she", environment(me))` 的 LpcCondition，由 `ExitVetoContext` 执行；蟒蛇在场时拦「蟒蛇盘在岩洞口，将路封了个严实。\n」。
2. **`damen.c` `valid_leave`**：`rooms.damen` 的 `north` 出口已由 `guarder` + `guarded_exit` 链路处理（`permit_pass`）。
3. **`ximen.c` `valid_leave`**：`rooms.ximen.valid_leave` 补齐 `dir == "west" && (int)me->query("combat_exp") < 600 && guarder` 条件；condition 中的裸变量 `guarder` 由 `ExitVetoContext` 预置为「同房是否有 `men wei`」（`guarder_present?/2`）。`east` 继续走 `guarder->permit_pass`。同步修正 `guarded_exit_runtime_test.exs` 中「往西不设卡」的过期断言。
4. **`neishi.c` `init` / `do_move`**：既有 `RoomActions.Baituo.Neishi.Move` 实现花盆开关 `baituo:midao`；本轮将 `born_family/1` 改为读 `Helpers.current(conn)`，避免 `put_character` 链式调用时读到旧快照。

### 二、NPC（10 块）

5. **`jinhua.c` `accept_object` / `unconcious`**：新增 `Kantele.World.JinhuaAccept`（`GiveEvent` 注册 `{:jinhua_shoe}`）。门序：错物「你给我这个东西干嘛？」→ `gold_times < 1`「我已经有绣花鞋了。」→ 成功播三段文案（捧鞋落泪 / 见笑了钱箱在床下 / 搬出钱箱一大堆白银）、发 20 两白银（2000 铜钱）、销毁绣花鞋实例、金花 `meta.env["gold_times"] = 0`。UCL `accept` 由泛 `any` 改为 `jinhua_shoe`，并补 `env.gold_times = 1`。`unconcious` 由 `Damage.unconcious/1` 通用处理承载，无独立 EX 模块。
6. **`li.c` `attempt_apprentice`**：UCL `characters.li.apprentice` 配置 `deny_all = true` + `deny_msg_by_born`（`"欧阳世家"` → 「呵呵，我不收徒，去找欧阳庄主吧。」；`"*"` → 「你是哪里来的？居然敢来白驼山添乱？」）。
7. **`menwei.c` `greeting`**：新增 `NpcGreeting.BaituoMenwei`，按 LPC `check_family(ob, "欧阳世家")` 与 `(int)ob->query("shen") > 200` 条件选台词；UCL 原本两条都放静态 `greetings` 池随机抽的偏差已消除。
8. **`shanzei2.c` `init`**：新增 `NpcInit.Baituo`（`NpcInit.init/3` 接入），玩家进屋 `call_out("kill_ob", 1, ob)` 无条件开战。
9. **`lingshe.c` `init` / `convert` / `die` / `unconcious`**：`init()` 同时保留 `SnakeInit` 的 `::init()` 通用蛇毒/雄黄门与自有分支（非欧阳世家且**房间**无 `xiong huang` → 1 拍后 `kill_ob`）；`convert` 走 `NpcActions.ConvertBian` 并按 LPC 精确化（见第 17 条）。UCL 补 `env.is_snake = 1`。`die`/`unconcious` 由 `Damage.die/1` + `Damage.unconcious/1` 通用处理承载，无独立 EX 模块。
10. **`snake.c` `init` / `convert` / `die`**：同 `lingshe`，自有分支为 `family != "欧阳世家" && random(kar + per) < 30` → 1 拍后 `kill_ob`。UCL 补 `env.is_snake = 1`。`die` 由 `Damage.die/1` 通用处理承载，无独立 EX 模块。
11. **`snaker.c` `accept_fight`**：新增 `Kantele.NPC.BaituoSnaker.engage_decide/3`（`EngageRule` 动态分派）。场内无 `mang she` 且 `snake_mount <= 0` → 「嗯…今天俺没抄家伙，算了吧。」并 `{:deny, "看起来舞蛇人并不想跟你较量。\n"}`；`snake_mount > 0` → 「竟敢跟老子过不去，尝尝蛇的厉害。」、在玩家房间 `spawn clone_lib:mangshe` 并 `kill_ob` 玩家、`snake_mount - 1`、仍拒直接切磋；有 `mang she` 在场 → 「舞蛇人大怒道：让你小子尝尝老子的厉害。」并 `:allow`。UCL 补 `env.snake_mount = 3`。
12. **`trainer.c` `attempt_apprentice` / `accept_fight`**：UCL `apprentice` 配置 `deny_all = true` + `deny_msg_by_born`；新增 `Kantele.NPC.BaituoTrainer.engage_decide/3`，非欧阳世家 shake + 「哪里来的家伙居然敢来白驼山添乱？」并拒，欧阳世家「这个…你还是自己去练习吧。」放行。
13. **`smith.c`**：`job`/`工作` 已由 UCL `smith_job` + `Kantele.World.InquiryHandlers.SmithJob` 覆盖；`repair`/`修理` 回话与 `vendor_goods` 由 UCL 覆盖。
14. **`zhangma.c` `inquiry_hua`**：新增 `Kantele.World.InquiryHandlers.BaituoZhangma`（`InquiryHandlers` 注册 `"zhangma_hua"`）。UCL `inquiry_state.shoe = 1`、`inquiries["金花"] = { kind = "zhangma_hua" count = "shoe" }`；`shoe >= 1` 播两段发鞋文案、`Helpers.give_item("baituo:shoe")` 并 `npc/inquiry_consume` 归零，回「请你无论如何要交到她手里。」；`shoe == 0` 播「今日我已经托人去寻找了」并回「唉…也不知道现在她到底怎么样了。」

### 三、物品（28 块）

15. **`fen.c` `do_effect`**：`ItemEats` 注册 `"baituo:fen"` → `ItemEats.BaituoFen`。UCL 补 `name = "蛇胆粉"`、`only_do_effect = 1`。`eff_qi >= max_qi - 20` 映射为 `max_qi >= base_qi - 20`（满气血拒服）；否则 1/2 假粉「觉得象是土豆粉，连呼上当」或 `qi +30` / `eff_qi +20`「顿觉真气上涌，精神好了些」，均销毁物品。
16. **`jindan.c` / `qingdan.c` `do_eat`**：新增 `ItemActions.BaituoEat`（handler `do_eat_jindan` / `do_eat_qingdan`），`id(arg)` 命中 → 「你找死啊。」；否则 `:not_handled` 放行全局 `eat`。
17. **`lingshezhang.c` / `shezhang.c` `convert`**：按 LPC 逐条重写 `ItemActions.ConvertBian`，并将 UCL `actions[].verb` 从 `"convert"` 修正为真实命令动词 `"bian"`。门序：参数须为 `shezhang`/`staff`/`zhang` → 门派非欧阳世家「你不能化杖为蛇。」→ `jing < 100`「你的精力不够。」→ 未携带对应杖「你身上没有灵蛇杖/蛇杖。」→ 技能失败（灵蛇杖 `training < 70+random(70)`；蛇杖 `random(training) < 20`）播「手舞足蹈，好像发疯一般。」并 `receive_damage(:jing, 95)` 且保杖 → 成功播「猛地往地上一摔，将蛇杖化为一条灵蛇/毒蛇。」、移除杖实例并从 UCL 原型 spawn `baituo:lingshe` / `baituo:snake`。同步更新 3 个旧测试（`item_actions_convert_bian_test.exs` / `integration_convert_spawn_test.exs` / `loader_dynamic_spawn_test.exs`）。
18. **`shedangao.c` `do_eat`**：`BaituoEat` handler `do_eat_shedangao`。`max_jing >= 200 || max_qi >= 200` → 「你吃『蛇胆膏』已无效用！」；否则 `max_jing < 180` 时 `max_jing/jing/max_qi/qi` 各 +10、否则各 +2，播 vision「顿觉一股浩荡真气直涌上来，精，气大增...」并销毁。
19. **`shenshe.c` `do_home`**：新增 `ItemActions.BaituoHome`。`env->short != "大沙漠"` → 「使用引路神蛇必须在西域沙漠。」；`family != "欧阳世家"` → 「你挠挠脑袋，不知道怎么使用「引路神蛇」。」；成功播 `$N从怀中掏出「引路神蛇」…` 并 `Helpers.move_to("baituo:damen")`。
20. **`zhulou.c` `reject` / `no_limit_amount` / `do_catch` / `do_free` / `is_container`**：
    - `Item.Meta` 与 `Loader.parse_item_meta/2` 新增 `reject`、`no_limit_amount`；UCL 补 `reject = { snake_msg = "请用捕捉(catch | buzhuo)指令。" other_msg = "这竹篓是用来捉蛇的。" }`、`no_limit_amount = 1`。
    - `ItemCommand.put_rejection/7` 增加 `reject` 分支：按被放对象 `race == "蛇类"` 选错物文案。
    - 新增 `ItemActions.BaituoZhulou`（`do_catch_zhulou` / `do_free_zhulou`），完整实现可达门序（busy/exercising → fighting → 缺参 → 目标不在 → 非蛇类 → keeper 拒）。
    - `is_container()` 返回 `1`，由 UCL 物品元数据直接承载，无独立 EX 模块。
    - **原版不可达分支说明**：全 LPC 树仅 `zhulou.c` 读取 `query("keeper")`，无任何 `set("keeper", ...)`，故 `keeper != me->query("id")` 恒真；`who_breed`/`bt_snake`/`snake->move(obj)`/`all_inventory(obj)` 放蛇成功链在原版永远不可达。ex 忠实保留所有可达门与 keeper 拒收文案，并在 keeper 门后显式提示活蛇进容器不建模。
21. **`mangshe_dan.c` / `shedan.c`**：UCL 补 `medicine = 1`（`mangshe_dan` 另保 `no_cleanup = 1`），保留原版 aliases（`mangshe_dan` 与 `shedan` 共用 `"shedan"` / `"dan"`）。`delete_benefit`（`mangshe_dan`）由 UCL 元数据直接承载，无独立 EX 模块。`cure_ob` 全 LPC 树无任何调用点；`shedan.c::effect_in_liquid` 仅由 `inherit/medicine/powder.c::do_pour` 写入 `liquid/drink_func`，而全 LPC 树 `cmds/` 与 `inherit/` 均无 `drink_func` 调用点。两者在原版即为不可达回调，登记为已知差异；`mangshe_dan.c::decay()` 的 120 秒定时破裂依赖通用物品计时器，EX 尚无该机制（同属已知差异）。

其余 20 余个物品块 `obj/*.c`（`baipao`/`bowl`/`cake`/`caomei`/`chai`/`chaidao`/`dadao`/`doujiang`/`key`/`qingpao`/`shebian`/`shepi`/`sherou`/`shoe`/`tiezheng`/`turou`/`zheng` 等）均为 `create()` 的 `clonep()` 分支与静态属性，UCL 已等价覆盖，无行为缺口。

## 变更文件清单

| 类型 | 文件 | 内容 |
|---|---|---|
| UCL | `data/world/baituo.ucl` | `reject`/`no_limit_amount`、物品 actions、`only_do_effect`、`env`、`accept`/`apprentice`/`engage`/`inquiries`/`inquiry_state`、verb `bian` |
| 引擎 | `lib/kantele/world/item.ex`, `loader.ex` | `Item.Meta` 新增 `reject`/`no_limit_amount` 与 `parse_reject/1`、`jinhua_shoe` 白名单 |
| 引擎 | `lib/kantele/world/exit_veto_context.ex` | `vars["guarder"]` 预置 |
| 引擎 | `lib/kantele/character/commands/item_command.ex` | `put_rejection/7` 容器 `reject` 分支 |
| 引擎 | `lib/kantele/world/item_eats.ex` | `BaituoFen` 与 handler 注册 |
| 新增 | `lib/kantele/world/item_actions/baituo_{eat,home,zhulou}.ex` | 私有 eat / home / catch / free |
| 重写 | `lib/kantele/world/item_actions/convert_bian.ex` | 按 LPC 逐条重写 |
| 引擎 | `lib/kantele/world/item_action_handlers.ex` | 6 个新 handler 注册 |
| 新增 | `lib/kantele/world/jinhua_accept.ex` | 金花收绣花鞋 |
| 引擎 | `lib/kantele/character/events/give_event.ex` | `{:jinhua_shoe}` 分派 |
| 新增 | `lib/kantele/world/inquiry_handlers/baituo_zhangma.ex` | 张妈「金花」问询 |
| 引擎 | `lib/kantele/world/inquiry_handlers.ex` | `"zhangma_hua"` 注册 |
| 引擎 | `lib/kantele/world/npc_greeting.ex` | `BaituoMenwei` 条件问候 |
| 新增 | `lib/kantele/world/npc_init/baituo.ex` | 山贼/灵蛇/毒蛇 init 开战 |
| 引擎 | `lib/kantele/world/npc_init.ex` | `baituo_init?` 接入 |
| 新增 | `lib/kantele/npc/baituo_{snaker,trainer}.ex` | 舞蛇人/教练 accept_fight |
| 引擎 | `lib/kantele/npc/engage_rule.ex` | 2 个动态 handler 注册 |
| 引擎 | `lib/kantele/world/room_actions/baituo/neishi/move.ex` | `Helpers.current(conn)` |
| 测试 | `test/kantele/world/baituo_comments_test.exs` | 18 个定向回归测试 |
| 测试 | `test/kantele/world/{item_actions_convert_bian,integration_convert_spawn,loader_dynamic_spawn,guarded_exit_runtime}_test.exs` | 同步 #52 精确语义 |

## 验收

- `python scripts/validate_ucl.py data/world/baituo.ucl` → ✅ All checks passed
- `mix compile` → exit 0
- `mix test test/kantele/world/baituo_comments_test.exs` → 18 tests, 0 failures
- `mix test test/kantele/world/item_actions_convert_bian_test.exs test/kantele/world/integration_convert_spawn_test.exs test/kantele/world/loader_dynamic_spawn_test.exs` → 13 tests, 0 failures
- `data/world/baituo.comments.txt` 已清空（0 字节）

## 已知差异（原版不可达 / 引擎未建模）

1. `zhulou.c` 的 `keeper` 恒未设置，活蛇进容器链在原版不可达；ex 保留全部可达门与拒收文案。
2. `mangshe-dan.c::cure_ob` / `decay`、`shedan.c::cure_ob` / `effect_in_liquid` 在原版无调用点（或 `drink_func` 无消费端）；UCL 元数据已保留，ex 未实现不可达回调与通用物品定时任务。
