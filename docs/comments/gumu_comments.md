# gumu_comments.md — .comments.txt 迁移记录（Zone: gumu）

源文件：`data/world/gumu.comments.txt`（423 行，17 个块）
迁移目标：全部验证 → 迁移至本文档 → 清空 `.comments.txt`

---

## 1. baimatan.c — do_move（空声明）

**LPC 源**：`C:/files/git/mud/d/gumu/baimatan.c`（第 4 行 `int do_move(string arg);` 仅有前向声明，文件内无定义，且 `setup()` 后 `replace_program(ROOM)`）

**原注释**：`# UNHANDLED FUNCTION: do_move`

**ex 实现**：`gumu.ucl` `rooms.baimatan` 已定义静态描述与 `northup = rooms.shanlu6.id`，无动作入口。

**差异**：LPC 死声明，无可执行逻辑，无缺口。

---

## 2. hanshuitan.c — do_qian（潜入寒水潭）

**LPC 源**：`C:/files/git/mud/d/gumu/hanshuitan.c::do_qian`

**原注释**：
```
# if (! arg || arg != "tan" )  →
# ==== CONDITIONAL BRANCHES (do_qian) ====
# UNHANDLED FUNCTION: do_qian
```

**ex 实现（本次补齐）**：`lib/kantele/world/room_actions/gumu/hanshuitan/qian.ex` + `room_action_handlers.ex` 注册 `"gumu:hanshuitan" => %{"do_qian" => ...}`：
- `qian tan` → 房间广播「$N纵身一跃，跳入水摊之中……将$N冲入一个所在。」→ `move_to("gumu:mishi1")`；
- 参数不符 → 「你要往哪里潜水？\n」。

**差异**：`message_sort` 的 `sort_string` 折行未逐字复刻（与全库 `message_vision` 一律按 `broadcast_vision` 处理一致）。

---

## 3. houting.c — do_tang / do_niu 与 create 随机 getbook

**LPC 源**：`C:/files/git/mud/d/gumu/houting.c::create`, `::do_tang`, `::do_niu`

**原注释**：含 `do_tang` 的 `coffin`、`tmarks/棺`、`getbook` 与 `paper->can_draw` 分支，`do_niu` 的 `lock` 分支，`create` 的 `random(10) > 8` 置 `getbook = 3`。

**ex 实现**：`lib/kantele/world/room_actions/lonely_book.ex` 已注册 `"gumu:houting" => %{"do_tang" => ..., "do_niu" => ...}`（Task #1415）：
- `tang coffin` 三分支（拓印《九阴真经》、无纸看到字迹、字迹被刮）与 `tmarks/棺 = 1`；
- `niu lock` 须 `tmarks/棺`，播报棺底裂洞、移入 `gumu:mishi2` 并清除 `tmarks/棺`；
- `create` 随机 `getbook = 3` 已由房间动作运行期状态承载。

**差异**：无。

---

## 4. huangshalin.c — do_move（空声明）

**LPC 源**：`C:/files/git/mud/d/gumu/huangshalin.c`（第 4 行前向声明，无定义，`replace_program(ROOM)`）

**原注释**：`# UNHANDLED FUNCTION: do_move`

**ex 实现**：`gumu.ucl` `rooms.huangshalin` 静态定义 + `east = rooms.mumen.id`。

**差异**：同第 1 块（死声明）。

---

## 5. mishi1.c — do_ci / do_zhan / close

**LPC 源**：`C:/files/git/mud/d/gumu/mishi1.c::do_ci`, `::do_zhan`, `::close`

**原注释**：`ci brick`（须持兵器 + `tmarks/砖=1`）、`zhan brick`（`tmarks/砖>=1` 开 `down→houting` + 5s 自关）、`close`。

**ex 实现**：已由 `lib/kantele/world/room_actions/gumu/mishi1/{ci,zhan}.ex` 注册于 `room_action_handlers.ex`（VisionMove 第三批注释中记录）。

**差异**：无。

---

## 6. mishi2.c — do_think（参悟墙上玉女心经）

**LPC 源**：`C:/files/git/mud/d/gumu/mishi2.c::do_think`

**原注释**：11 条条件分支（`find_object`、`special_skill/clever`、`arg != "wall"`、`is_busy/is_fighting`、`force<30`、`can_learn/yunv-xinjing/wall`、`yunv-xinjing` 180/240 门、`jing<35`、`can_improve_skill`）。

**ex 实现（本次补齐）**：`lib/kantele/world/room_actions/gumu/mishi2/think.ex` + `room_action_handlers.ex` 注册 `"gumu:mishi2" => %{"do_think" => ...}`：
- 严格按 LPC 门序逐条判定，`can_learn/yunv-xinjing/wall` 读 `PlayerMeta.mark/2`（由林朝英问询 `gumu_xinjing.ex` 授予）；
- 成功扣 `jing` 30，`add = int * (clever ? 5 : 3)`，`LearnGate.can_improve_skill?` + `SkillUpgrade.improve`，`start_busy(random(2))`，房间广播 + 「你对「玉女心经」有了新的领悟。」。

**差异**：`improve_skill(skill, add)` 在 LPC 中是加技能熟练点，ex 按 `gaibang/mishi/think.ex` 既有约定逐点调用 `SkillUpgrade.improve/2`（每点 +1 级）并受经验门收敛；`living(me)` 恒真。

---

## 7. mumen.c — valid_leave（孙婆婆守卫）/ do_move / close

**LPC 源**：`C:/files/git/mud/d/gumu/mumen.c::valid_leave`, `::do_move`, `::close`

**原注释**：
```
# if (dir != "south" || ! objectp(guard = present("sun popo", this_object())) || ! me->query("family"))  →
# if ( !arg || arg != "shi" )  →
# UNHANDLED FUNCTION: close / do_move
```

**ex 实现**：
- `do_move` / `close` 已由 `lib/kantele/world/room_actions/gumu/mumen/move.ex`（`MoveStone.reveal`）实现：推 `shi` 开 `south→gumu:qianting` + 5s 自关；
- **守卫门（本次补齐）**：`gumu.ucl` `rooms.mumen` 增加 `behavior = "guarded_exit"`、`behavior_config = { guard_directions = ["south"] require_family = true ... }`；`characters.sun` 增加 `meta.guarder = { family = "古墓派" msgs = {} }`（对应 `npc/sun.c` 的 `inherit F_GUARDER` + `create_family("古墓派", 2, "弟子")` 默认拒绝文案）；`lib/kantele/world/room.ex` 新增 `require_family` 前置判断，无门派玩家直接放行，与 LPC `|| ! me->query("family")` 逐字等价。

**差异**：`guard_npc` 字段未显式写入 `behavior_config`，运行期由 `check_guarders_for_dir/3` 扫描房间内带 `meta.guarder` 的 NPC（此处仅孙婆婆），效果等价。

---

## 8. shandong.c — valid_leave（古墓派潜水门）

**LPC 源**：`C:/files/git/mud/d/gumu/shandong.c::valid_leave`

**原注释**：
```
# if (dir == "westdown" && me->query("family/family_name") != "古墓派")  →
# if (dir == "westdown" && me->query("family/family_name") == "古墓派")  →
```

**ex 实现（本次补齐）**：`lib/kantele/world/trap/gumu_shandong_dive.ex` + `trap.ex` 注册 `gumu_shandong_dive(me, dir)`；`gumu.ucl` `rooms.shandong.valid_leave` 移除原「方向型无条件否决」与无法解析的内联混引号条件，替换为单一 trap condition：
- 非古墓派 `westdown` → `{:block, "这么急的水，你想跳下去自杀呀？\n"}`；
- 古墓派 `westdown` → `{:allow, [{:vision, "...纵身一跃，跳入水摊之中..."}]}`；
- 其余方向 → `{:allow, []}`。

**差异**：`message_sort` 的折行同上未复刻。

---

## 9. taiyi1.c — do_jump

**LPC 源**：`C:/files/git/mud/d/gumu/taiyi1.c::do_jump`

**原注释**：`# if ( !arg || arg != "chi")  →  write('你往哪里跳呀? \\n');`

**ex 实现**：`lib/kantele/world/room_actions/vision_move.ex` 表项 `{"gumu:taiyi1", "jump"}`，`room_action_handlers.ex` 已注册。

**差异**：无。

---

## 10. taiyi2.c — do_climb / do_swim

**LPC 源**：`C:/files/git/mud/d/gumu/taiyi2.c::do_climb`, `::do_swim`

**原注释**：`do_swim` 的 `qi<40`、`c_skill<1`、`can_improve_skill && c_skill<51`；`do_climb` 的 `arg != "up"`。

**ex 实现**：
- `do_climb` 已由 `VisionMove` 表项 `{"gumu:taiyi2", "climb"}` 实现；
- **`do_swim`（本次补齐）**：`lib/kantele/world/room_actions/gumu/taiyi2/swim.ex` + `room_action_handlers.ex` 注册同房间 `"do_swim"`：`qi < 40` 拒绝；否则扣 `qi = 20 + random(20)`、广播「$N在太乙池中划了划水，用力游了起来。」；`jinyan-gong >= 1` 且 `< 51` 且过 `LearnGate` 时按 `1 + c_skill/15` 次 `SkillUpgrade.improve/2` 提升。

**差异**：同第 6 块（`improve_skill` 熟练点按等级近似）。

---

## 11. zhengting.c — do_sleep（寒玉床调息）

**LPC 源**：`C:/files/git/mud/d/gumu/zhengting.c::do_sleep`

**原注释**：`COMPLEX IF: if (lvl_force > 100)`（含 `max_neili<200`、`max_neili>2000 && family!="古墓派"`、`max_neili>4000`、`random(20)>10 && max_neili<query_neili_limit()` 等）；`is_busy()` 与 `else` 冰冷刺骨分支。

**ex 实现（本次补齐）**：`lib/kantele/world/room_actions/gumu/zhengting/sleep.ex` + `room_action_handlers.ex` 注册 `"gumu:zhengting" => %{"do_sleep" => ...}`：
- 忙碌 → 私发「你觉得现在内息未定……不敢继续调息。」；
- `force <= 100` → 冰冷刺骨跳起广播；
- `force > 100` 按 `max_neili` 与门派门控逐条判定，成功分支 `NeiliLimit.current/2` 比较、`max_neili + 1`、`start_busy(1 + random(3))`、`receive_damage("qi", lvl_force/3 + random(lvl_force/3))`，失败分支 `start_busy(1)` + `receive_damage("qi", 10 + random(10))`。

**差异**：LPC `create()` 的 `"/clone/board/gumu_b"->foo()` 留言板初始化由独立留言板系统承载，不在本房间动作内；`query_skill("force")` 的有效等级按 `Stats.skill(stats, "force")` 取。

---

## 12. npc/sun.c — inherit F_GUARDER

**LPC 源**：`C:/files/git/mud/d/gumu/npc/sun.c`

**原注释**：`# inherit F_GUARDER;`

**ex 实现（本次补齐）**：`gumu.ucl` `characters.sun` 增加 `meta.guarder = { family = "古墓派" msgs = {} }`，与第 7 块守卫门配套；其余属性、技能、装备、`coagents = [{ id = "xiao longnv" startroom = "gumu:zhengting" }]` 已在 UCL 中。

**差异**：`feature/guarder.c::check_enemy` / `kill_enemy` 的战斗期反击与呼救由 `Kantele.Npc.Guarder` 与 `coagents` 系统承载。

---

## 13. npc/obj/baipao.c — inherit CLOTH / create clonep

**LPC 源**：`C:/files/git/mud/d/gumu/npc/obj/baipao.c`

**原注释**：`inherit CLOTH;` 与 `create` 中 `clonep()` 两支。

**ex 实现**：`gumu.ucl` `items.baipao` 静态定义齐全。

**差异**：`set_default_object(__FILE__)` 由 UCL 静态定义承载，无缺口。

---

## 14. obj/bingpo-zhen.c — create clonep

**LPC 源**：`C:/files/git/mud/d/gumu/obj/bingpo-zhen.c`

**原注释**：`else` / `if (clonep())` 两支。

**ex 实现**：`gumu.ucl` `items.bingpo_zhen` 静态定义齐全。

**差异**：同第 13 块。

---

## 15. obj/fengmi.c — inherit F_LIQUID / do_effect

**LPC 源**：`C:/files/git/mud/d/gumu/obj/fengmi.c::do_effect`, `::create`

**原注释**：`mi_count<1`、food/water 双满、`query_condition("yufengdu")` 解毒、`clonep()`。

**ex 实现**：`lib/kantele/character/commands/eat_command.ex::eat_mi/5` 已实现（补 food/water 各 50、清 `yufengdu`、`mi_count - 1`、两条原提示语），`gumu.ucl` `items.fengmi` 静态定义齐全。

**差异**：无。

---

## 16. obj/ping.c — do_qufeng（驱蜂攻敌）

**LPC 源**：`C:/files/git/mud/d/gumu/obj/ping.c::do_qufeng`, `::create`

**原注释**：16 条 `do_qufeng` 条件分支（`no_fight`、`arg`、`jian`、目标存在/活物、忙碌、自身、战斗中、`qufeng` 技能、`jing`、`force` 压制、`steps` 2..6、命中/避开两支）与 `create` 的 `clonep()`。

**ex 实现（本次补齐）**：
- `lib/kantele/world/item_actions/qu_feng.ex` + `item_action_handlers.ex` 注册 `"do_qufeng"`；
- `gumu.ucl` `items.ping` 增加 `actions = [{ verb = "qufeng" handler = "do_qufeng" }]` 与 `meta.jian = 5`；
- `lib/kantele/world/item_consumable.ex` 余量键扩充 `:jian`（按实例持久化）；
- `lib/kantele/character/events/trap_event.ex` 新增 `{:start_busy_if_idle, n}` 副作用，复用于命中后 `if (!obj->is_busy()) obj->start_busy(3)`；对手的 `tell_object` + `receive_damage("jing", steps*5)` + `receive_damage("qi", steps*6)` 经 `trap/effect` 事件下发到目标角色进程。

**差异**：`message_vision(..., me, obj)` 中 `$n` 按目标姓名渲染，避开分支中目标看到的是自身姓名而非「你」；命中分支的 `tell_object` 已逐字按「你」渲染。

---

## 17. obj/yufeng-zhen.c — create clonep

**LPC 源**：`C:/files/git/mud/d/gumu/obj/yufeng-zhen.c`

**原注释**：`else` / `if (clonep())` 两支。

**ex 实现**：`gumu.ucl` `items.yufeng_zhen` 静态定义齐全。

**差异**：同第 13 块。

---

## 验收

| 检查项 | 状态 |
|--------|------|
| `mix compile` | exit 0 ✅ |
| `python scripts/validate_ucl.py data/world/gumu.ucl` | 通过 ✅ |
| 77 个 UCL Elias 全解析 / `Loader.load()` | `TOTAL=77 BAD=0`、`LOAD_OK rooms=4410 zones=77 items=2187 chars=3438` ✅ |
| 定向测试（含新增 `test/kantele/world/gumu_comments_test.exs` 8 项） | 25 tests, 0 failures ✅ |
| `gumu.comments.txt` 清空 | 已执行 ✅ |

## 已实现的缺口（本次补齐）

| # | LPC 源 | 缺口 | 实现位置 |
|---|--------|------|----------|
| 2 | `hanshuitan.c::do_qian` | `qian tan` 潜入密室 | `lib/kantele/world/room_actions/gumu/hanshuitan/qian.ex` + `room_action_handlers.ex` |
| 6 | `mishi2.c::do_think` | `think wall` 参悟玉女心经 | `lib/kantele/world/room_actions/gumu/mishi2/think.ex` + `room_action_handlers.ex` |
| 7/12 | `mumen.c::valid_leave` + `npc/sun.c` | 孙婆婆古墓派守卫门 | `gumu.ucl` `behavior_config` + `characters.sun.meta.guarder` + `room.ex` `require_family` |
| 8 | `shandong.c::valid_leave` | 非古墓派 `westdown` 拦阻 + 入水文案 | `lib/kantele/world/trap/gumu_shandong_dive.ex` + `trap.ex` + UCL condition 改造 |
| 10 | `taiyi2.c::do_swim` | `swim` 扣气 + `jinyan-gong` 提升 | `lib/kantele/world/room_actions/gumu/taiyi2/swim.ex` + `room_action_handlers.ex` |
| 11 | `zhengting.c::do_sleep` | 寒玉床调息 | `lib/kantele/world/room_actions/gumu/zhengting/sleep.ex` + `room_action_handlers.ex` |
| 16 | `obj/ping.c::do_qufeng` | 蜂浆瓶驱蜂战斗动作 | `lib/kantele/world/item_actions/qu_feng.ex` + `item_action_handlers.ex` + UCL `actions`/`jian` + `item_consumable.ex` + `trap_event.ex` |

## 剩余已知差异（不影响主线，记录待后续）

| # | LPC 源 | 差异 | 说明 |
|---|--------|------|------|
| 1/4 | `baimatan.c` / `huangshalin.c` | `do_move` 死声明 | 仅有前向声明、无定义，`replace_program(ROOM)` 覆盖 |
| 2/8 | `hanshuitan.c` / `shandong.c` | `message_sort` 折行 | 统一按 `broadcast_vision` 处理，文案逐字保留 |
| 6/10 | `mishi2.c` / `taiyi2.c` | `improve_skill(skill, points)` 熟练点近似 | 按仓库既有约定逐点调用 `SkillUpgrade.improve/2` 并受 `LearnGate` 收敛 |
| 11 | `zhengting.c::create` | 留言板 `gumu_b->foo()` | 由独立留言板系统承载 |
| 16 | `obj/ping.c::do_qufeng` | 避开分支目标 `$n` 渲染 | 目标看到自身姓名而非「你」；命中分支 tell_object 已逐字对齐 |
