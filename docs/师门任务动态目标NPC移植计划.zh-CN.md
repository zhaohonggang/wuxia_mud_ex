# 师门任务动态目标 NPC 移植计划（N3-npc 生产侧）

> 立项日期：2026-12-22
> 状态：**消费侧已落地**（`Kantele.World.QuestTarget` + `rideto npc` 全量 LPC 语义）；
> **生产侧阶段 A–C 全部落地**（`QuestTargetNPC` 动态目标实体 / `SectQuest` 接受派发 /
> `QuestCommand` 端到端接线 / 交付·取消·过期生命周期）；阶段 D 回归与文档归档（本轮完成）。
> 审计标准：LPC → EX 完整移植，零信息丢失；不简化、不保真降级。
> LPC 权威源：`adm/daemons/questd.c`、`clone/generate/killed.c`、`clone/generate/killed_super.c`、`clone/misc/yinzongxiang.c`、`feature/master.c`、`cmds/usr/rideto.c`。

---

## 1. 背景：为什么「消费侧」与「生产侧」要分层

`rideto npc`（`cmds/usr/rideto.c:232-239`）的完整语义分两段：

1. **消费侧**（`rideto npc` + `yinzongxiang.c::find_room`）：
   - 检查背包中是否有 `神魂引踪香`（`present("yinzong xiang", me)`）；
   - 读玩家 `quest["id"]`（`me->query("quest")["id"]`）；
   - `find_living(quest["id"])` → `environment(npc)` 拿目标 NPC 当前所在房间；
   - 播引踪香燃烧文案 + `destruct(this_object())` 消耗香 → 传送到该房间。

2. **生产侧**（`adm/daemons/questd.c`）：由门派任务使在接受师门任务时**动态创建**目标 NPC、
   写入玩家 `quest["id"]`、让其在各房间游走、并在交付/过期时销毁。

EX 当前已有引踪香物品（`clone_lib:yinzongxiang`，心魔战败发放，见
`combat_event.ex:2597`），但**没有**生产侧「动态生成师门任务目标 NPC + 写 `quest/id`」的子系统，
因此消费侧此前只能落在「任务目标无影无踪」文案。

**分层决策（2026-12-22）**：

- 消费侧已**完整落地**：新建 `Kantele.World.QuestTarget`（`id → 房间` 运行时注册表），
  `rideto_command.ex` 已按 LPC 逐条对齐全部门控、文案、引踪香消耗与传送。
  `QuestTarget` 提供 `register/2`、`move/2`、`unregister/1`、`find_room/1`、`clear_all/0`，
  等价于 LPC `find_living + environment(npc)` 的索引能力。
- 生产侧作为**独立子系统**按本计划推进；落地后只需在 `place_npc` / `random_move` / `destruct`
  处接线 `QuestTarget.register/move/unregister`，消费侧无需改动。

---

## 2. LPC 生产侧逐条梳理

### 2.1 任务接受（`adm/daemons/questd.c:398-799`）

`accept_ask` 在通过门序（同门 → 未 `out_family` → `combat_exp>=50000` → `score>=100` →
写标记 → 正/邪/中立三分支 → 赠册 → rumor）后，进入师门任务派发（`questd.c:615-799`）：

1. **门派历练门**（618-651）：`myfam && !who->query("out_family")` → 劝先外出历练；
   `score < 100` → 劝增阅历；`is_good/is_bad` 正邪冲突 → 大怒拒绝。
2. **任务等级**（653-659）：
   ```
   reborn = who->query("reborn/count");
   level = who->query_temp("quest/next_level");
   if (level < 0 || level > MAX_QUEST_LEVEL) level = 0;
   level += reborn;
   ```
3. **目标 NPC 生成**（660-678）：
   - 转世超级 NPC 分支：`who->query("reborn") && combat_exp > 800000 && random(50) <= reborn`
     → `new(CLASS_D("generate") + "/killed_super.c")` + `set_temp("super", reborn)` +
     `set("can_learn/dugu-jiujian/nothing", 1)`；
   - 否则 `new(CLASS_D("generate") + "/killed.c")`。
   - `NPC_D->place_npc(ob, <区域限制>)`：
     - `combat_exp < 500000` → `{"大理一带", "终南山", "关外", "西域"}`
     - `combat_exp < 800000` → `{"大理一带", "终南山", "西域"}`
     - 否则 `0`（不限）
   - `NPC_D->set_from_me(ob, who, 100)`（按接受者等级缩放 NPC 属性）
   - `add_temp("apply/...")` 按 `level` 增强攻/闪/招架/伤害/护甲：
     - `force_skill * (level - 1) / 15` 加到 attack / dodge / parry
     - `damage` / `unarmed_damage` += `5 + level * 7`
     - `armor` += `10 + level * 15`
   - `ob->set_temp("quester", who->query("id"))`（任务归属）
   - `NPC_D->random_move(ob)`（首次随机落点），`place = ob->query("place")`。
4. **正邪 shen 设定 + 任务对白**（682-713）：
   - `me->is_good()` → `ob->set("shen", -combat_exp/2000)`，少林派专用文案 vs 通用文案；
   - `me->is_bad()` → `ob->set("shen", +combat_exp/2000)`；
   - 中立 → `ob->set("shen_type", 0)` + `ob->set("shen", 0)`。
5. **等级附加对白**（715-736）：level 0/2/3 各一句 `$N/$n` vision 文案。
6. **目标逃逸重定位**（738-768）：`level > 0 && random(10) == 1` → 播「失踪」消息 +
   三种 `flee_msg` 之一 → `ob->random_place(flee_msg)`（重新随机落点）。
7. **写入玩家 quest mapping**（771-787）：
   ```
   who->set("quest/family", fam);
   who->set("quest/master_name", me->name());
   who->set("quest/master_id", me->query("id"));
   who->set("quest/name", ob->name());
   who->set("quest/id", ob->query("id"));
   who->set("quest/level", level);
   who->set("quest/place", place);
   who->set("quest/time", time());
   who->set("quest/limit", (time()/ONE_DAY + (place=="西域" ? 3 : 2)) * ONE_DAY - 1);
   ```
   （游戏时间 60 倍，1 天 = 24 分钟，期限较原版缩短）
8. **截止日期提示 + busy**（788-799）：`CHINESE_D->chinese_monthday(t)` 提醒期限；`who->start_busy(1)`。

### 2.2 任务交付 / 过期 / 取消

- `feature/master.c:50` 与 `adm/daemons/giftd.c:294`：`who->delete("quest")` 清空玩家 quest mapping。
- `questd.c:1376-1385`（取消分支）：
  ```
  ob = find_living(q["id"]);
  map_delete(dbase, "quest");
  if (!ob || ob->query_temp("quester") != who->query("id")) return 1;
  if (environment(ob)) message_vision(...走掉了..., ob);
  destruct(ob);
  ```
  即按 `quest["id"]` 找回目标 NPC、校验 `quester` 归属、销毁目标。
- 玩家击杀目标 NPC 后由 `killed.c` 的 `die()` 触发交付流程（与 `quest/type == "kill"` 联动）。

### 2.3 与 `rideto npc` 消费侧的契约

```
生产侧 place_npc / random_move / random_place  ──▶ QuestTarget.register(id, room) / move(id, room)
生产侧 destruct(ob)                            ──▶ QuestTarget.unregister(id)
接受任务 who->set("quest/id", ob->query("id")) ──▶ TreeMap.set(meta.env, [:quest, :id], id)
rideto npc                                     ──▶ TreeMap.query(env, [:quest, :id]) → QuestTarget.find_room(id)
```

---

## 3. EX 现状与复用点

| LPC | EX 现状 | 可复用 |
|---|---|---|
| `who->set("quest/id", ...)` | `meta.env`（`Records.save` 落盘、重登恢复，原子键）+ `Kantele.Util.TreeMap.set/3` | ✅ 已具备 |
| `find_living` + `environment(npc)` | `Kantele.World.QuestTarget.find_room/1`（本轮新增，受监督 ETS 注册表） | ✅ 已具备 |
| `NPC_D->place_npc` / `random_move` | `Kantele.World.QuestDaemon` + `lib/kantele/quest/generator/*` 已有房间/NPC 候选池与落位逻辑（8 种开放任务） | 🟡 需扩展动态目标 NPC 实体 |
| `clone/generate/killed.c`（动态可战斗目标 NPC） | EX NPC 走 UCL 静态定义 + 房间进程；**动态生成可战斗 NPC 实例**尚未建模 | 🔴 需设计 |
| `NPC_D->set_from_me` / `add_temp("apply/...")` | `meta.stats` / `meta.combat.temp` 已有属性与战斗加成结构 | 🟡 需接动态缩放 |
| `quest/limit` 过期回收 | `QuestDaemon` 心跳已有 `check_timeout` / 过期回收框架 | 🟡 需纳入 `quest/id` 清理 |
| `CHINESE_D->chinese_monthday` | `Kantele.Util.ChineseNumber` / 农历历法（#1847）已落地 | ✅ 已具备 |

> 与 `docs/lpc-ex-任务系统审计差异报告.zh-CN.md` §5「残留设计差异（NEEDS_DESIGN）」同属
> 「LPC 动态生成目标 NPC 链」引擎级缺口，须单独立项，不随开放任务 8 品种自动闭合。

---

## 4. 实施阶段与验收标准

### 阶段 A：动态任务目标 NPC 实体与落位 ✅（2026-12-22 完成）
- 设计 EX 侧「动态生成任务目标 NPC」的载体（房间进程内临时 NPC 实例 vs 独立 NPC GenServer），
  使其可被 `find_living(id)` 等价定位、可被房间 `look` / 战斗 / 击杀钩子识别。
- 落地 `place_npc`（区域限制 `{大理一带,终南山,关外,西域}` + `set_from_me` 属性缩放 +
  `add_temp("apply/...")` 等级加成）与 `random_move` / `random_place`。
- 每次落位/移动同步 `QuestTarget.register/move(id, room_id)`。
- **验收**：动态目标 NPC 生成后，`QuestTarget.find_room(id)` 返回其所在房间；移动后返回新房间。

> **落地记录**：`lib/kantele/world/quest_target_npc.ex` + `test/kantele/world/quest_target_npc_test.exs`
> （21 tests / 0 failures，seed 0；与 `rideto_command_test.exs` 相邻 52/0）。
> - 载体：`%Kalevala.Character{}` + `%NonPlayerMeta{}`（`brain` 在角色层，NullNode），
>   经 `Kalevala.World.start_character/2` 启动（与 `room.ex:5881` 同款）；
>   `spawn/1` 负责 `QuestTarget.register`，失败时回滚 `unregister`。
> - `@places` 完整对齐 LPC `npcd.c:20-218` 30 地点 / 141 房间（长安四城门归一为 EX 下划线 id）。
> - `allowed_places/1` 三档、`place_npc/1` 落位、`random_move/3`（MAX_MOVED=5 折返 + no_fight 排除）、
>   `dest_time/2`（西域 4320 / 很远的地方 1800 / 其余 2880）。
> - `build_spec/1` 忠实对齐 `npcd.c:301-331 init_npc_skill`（立方根技能等级）、
>   `npcd.c:448-497 set_from_me`（40 点四维 + reborn*2）、`killed.c:39-136`（气血/内力/精力/道学加气、
>   jiali、breakup/animaout）、`questd.c:671-710`（apply 按 level、shen 正邪符号）。
> - `move/2`、`despawn/1` 同步 `QuestTarget`；阶段 B/C 只需在师门任务接受/交付链调用 `spawn/1` 与 `despawn/1`。

### 阶段 B：师门任务接受派发（`questd.c:615-799`）✅（2026-12-22 完成）
- 门派任务使 `ask_quest` 接入 `accept_ask` 师门任务分支：门序、正邪冲突、等级、转世超级 NPC、
  区域限制、正邪 shen、三档对白、逃逸重定位、`quest/*` 全字段写入 `meta.env`、截止日期提示。
- **验收**：接受师门任务后 `meta.env[:quest]` 含 `id`/`name`/`type`/`family`/`master_name`/
  `master_id`/`level`/`place`/`time`/`limit`；`rideto npc` 可从 `quest/id` 定位并按 LPC 消耗引踪香。

> **落地记录**：`lib/kantele/world/sect_quest.ex`（`accept/3` 纯门序推演 + 书信/追杀双分支），
> `lib/kantele/character/commands/quest_command.ex`（`quest <NPC>` / 裸 `quest` / `quest cancel`
> 对应 LPC `cmds/usr/quest.c`），`lib/kantele/character/commands.ex`（`quest` 解析可选 `:arg`）。
> 覆盖 LPC `questd.c:474-799` 全部前置门（门派 / `quest_gift` / 已有 quest / NPC 重伤 /
> `combat_exp<10000` / `quest/assist`）、`combat_exp<100000` 书信分支（`receiver.c` + `letter` +
> `quest/info`）与 `>=100000` 追杀分支（正/邪/中立三派对白、少林专属文案、level 附加对白、
> `level>0 && random(10)==1` 逃逸重定位）。`quest/limit` 用 `ONE_DAY=1440`，
> `chinese_monthday` 复用 `GameTime.Calendar` + `ChineseNumber`。
> 测试：`test/kantele/world/sect_quest_test.exs` 22 tests、`test/kantele/character/commands/quest_sect_command_test.exs` 7 tests。

### 阶段 C：交付 / 过期 / 取消生命周期 ✅（2026-12-22 完成）
- 击杀目标 NPC → 交付奖励 + 清 `meta.env[:quest]` + `QuestTarget.unregister(id)`；
- 取消任务（`cancel_quest`）/ 超时（`QuestDaemon` 心跳）→ 同样清 `quest` 与 `QuestTarget`，
  并校验 `quester == 玩家 id`（对应 `questd.c:1378`）。
- **验收**：交付/取消/过期后 `rideto npc` 持香报「你的任务目标早就无影无踪了」，
  无残留 `QuestTarget` 条目（不泄漏 ETS）。

> **落地记录**：
> - `SectQuest.on_target_killed/2`（对应 `killed.c:505-510` 打 `quest/notice="die"`）、
>   `deliver/3`（`killed.c:573-590` + `questd.c:803-1270` 按 `quest/level` 缩放的 exp/pot/weiwang/score/gongxian、
>   递增 `quest_count`、写 `temp["quest/next_level"]`）、`cancel/3`（区分已杀/放弃文案）、
>   `check_timeout/2`、`clear_quest_env/1`。
> - `CombatEvent.die/3` 调 `notify_quest_target_killed/1`：注销 `QuestTarget` 并向在线属主发
>   `quest/target-killed`；`QuestEvent.target_killed/2` 打 `quest/notice="die"`。
> - `QuestCommand` 在 `quest/notice=="die"` 时优先走 `deliver_quest/4` 结算奖励并清 quest；
>   `quest cancel` 走 `SectQuest.cancel/3` + `QuestTargetNPC.despawn/1`。
> - `QuestDaemon.run_round/1` 每轮调 `expire_sect_quests/0`，扫描在线玩家 `quest/limit`，
>   逾期发 `quest/expired` → `QuestEvent.expired/2` 清 quest 与 `QuestTarget`。

### 阶段 D：回归与文档 ✅（2026-12-22 完成）
- 定向测试覆盖阶段 A–C 全链 + `rideto npc` 端到端：86 tests / 0 failures（seed 0/1），
  相邻任务与战斗事件 56 tests / 0 failures；`mix compile`、`mix format --check-formatted` 通过。
- 按 §0.4 分批回归登记在 `docs/待全量回归清单.zh-CN.md`（待用户授权）。
- 回填 `docs/lpc-ex-任务系统审计差异报告.zh-CN.md` §5 与 `docs/黑森林虚拟迷宫VRM移植计划.zh-CN.md` §九 N3。

---

## 5. 本轮（2026-12-22）已完成范围

**消费侧 100% 完成（0 缺口）**：

- 新增 `lib/kantele/world/quest_target.ex`（`Kalevala.Cache` 模式，已在 `lib/kantele/world.ex` 监督树注册）；
- `lib/kantele/character/commands/rideto_command.ex`：
  - `npc` 分支按 `yinzongxiang.c::find_room` + `rideto.c:232-244` 逐条对齐：
    无香 → 「缺少神魂引踪香」；无 `quest/id` → 「你没有任务在身，折腾个啥。」+「坐骑变得迷茫」；
    目标已消失 → 「你的任务目标早就无影无踪了，还是想想其它办法吧。」+「坐骑变得迷茫」；
    命中 → 引踪香燃烧四句文案 + `destruct`（背包移除 `clone_lib:yinzongxiang` + `Records.save`）+ 传送；
  - 补 `do_rideto` 离开/到达的房间 vision 广播（对应 `rideto.c:246-255`）；
  - `quest/id` 从 `meta.env` 经 `TreeMap.query(env, [:quest, :id])` 读取，与 LPC `set("quest/id")` 同形。
- `test/kantele/character/commands/rideto_command_test.exs` 扩至 31 tests（种子 0/1/2 全绿），
  覆盖 `QuestTarget.register/move/unregister/find_room`、引踪香消耗、目标移动/注销、全部分支文案。

**生产侧阶段 A 已完成（2026-12-22）**：

- `lib/kantele/world/quest_target_npc.ex`：`@places` 30 地点 / 141 房间、`allowed_places/1`、
  `place_npc/1`、`random_move/3`、`reverse_dir/1`、`dest_time/2`、`build_spec/1`、
  `derive_vitals/1`、`build_character/2`、`spawn/1`、`move/2`、`despawn/1`。
- `test/kantele/world/quest_target_npc_test.exs` 21 tests / 0 failures（seed 0），
  与 `rideto_command_test.exs` 相邻 52/0；`mix compile`、`mix format --check-formatted` 通过。

**生产侧阶段 B、C 已完成（2026-12-22）**：

- `lib/kantele/world/sect_quest.ex`：`accept/3`（全门序 + 书信/追杀双分支）、`status/2`、
  `on_target_killed/2`、`deliver/3`、`cancel/3`、`check_timeout/2`、`clear_quest_env/1`、
  `quest_limit/2`、`chinese_monthday/1`。
- `lib/kantele/character/commands/quest_command.ex`：`quest <NPC>` / 裸 `quest` / `quest cancel` 端到端接线；
  `lib/kantele/character/commands.ex` 解析可选 `:arg`。
- `lib/kantele/character/events.ex` + `quest_event.ex`：`quest/target-killed`、`quest/expired` 事件；
  `combat_event.ex`：`notify_quest_target_killed/1`；`quest_daemon.ex`：`expire_sect_quests/0`。
- 测试：`test/kantele/world/sect_quest_test.exs`（22 tests）、
  `test/kantele/character/commands/quest_sect_command_test.exs`（7 tests）；
  与阶段 A / `rideto_command_test.exs` / `quest_command_test.exs` / `quest_daemon_test.exs` 合计
  86 tests / 0 failures（seed 0/1），相邻任务与战斗事件 56/0。

**本计划 A–D 全部完成，零剩余缺口。**
