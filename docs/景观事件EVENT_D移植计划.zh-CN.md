# 景观事件（EVENT_D）移植计划

> 状态：S1–S5 已完成（2026-12-14 建立并完成）；未 commit / push。
> 目标：把 LPC `adm/daemons/eventd.c` 与 `adm/daemons/event/{emei,huanggs,qiantang,tianchi,wuliang}.c` 按原语义完整移植到 EX，零信息丢失。
> 约束：仅定向测试；不自行全量回归；commit/push 需用户明确授权。

## 一、审计结论

### 1. LPC 权威源

- `adm/daemons/eventd.c`：事件登记表、心跳触发、`at_when/5`、`at_after/5`、启动后 15 秒收集事件。
- `adm/daemons/event/emei.c`：峨嵋金顶日出。
- `adm/daemons/event/huanggs.c`：黄果树瀑流。
- `adm/daemons/event/qiantang.c`：钱塘江潮信（三段状态机）。
- `adm/daemons/event/tianchi.c`：长白山天池夜陨。
- `adm/daemons/event/wuliang.c`：无量山玉壁剑舞。
- `adm/daemons/mapd.c::record_rumor/3`、`cmds/std/map.c::map_rumor/2`：地图册传闻记录与阅读。

### 2. EX 现状（确认真实缺口）

- `lib/ex_venture/application.ex` 无 EVENT_D 等价 GenServer。
- `lib/kantele/character/commands/map_command.ex` 目前只发 `zone-map/look`，无 `map <传闻>` 分支。
- 五个目标房间已存在：`emei:jinding`、`dali:huanggs`、`hangzhou:qiantang`、`guanwai:tianchi1`、`wanjiegu:wlhoushan`。
- `Kantele.Character.Reborn` 的 `@clear_env_keys` 已含 `:rumor` / `:map`，转世清档口径可复用。
- 可复用原语：`GameTime.game_localtime/0`、`SeasonEvent` 的链式 tick、
  `Stats.improve_potential/3`、`LearnGate.improve_skill/2`、`Stats.learn_perform/2`、
  `Kantele.Communication.announce("rumor", text)`、`Kalevala.Event` 角色进程投递。

## 二、LPC 语义要点（逐项保留）

### 1. 调度器 `eventd.c`

1. `create()` 设定 `seteuid(ROOT_UID)` 与频道标识「事件精灵」，广播 `事件系统已经启动。`。
2. 扫描 `EVENT_DIR/*.c`，析构旧事件对象，清空 `event_list`。
3. 启动 15 秒后调用 `collect_all_event()`（启动瞬间 `NATURE_D->query_localtime()` 为空）。
4. `set_heart_beat(60)`：每 60 秒比较一次游戏时钟键。
5. 键计算：

   ```c
   tnow = lt[LT_YEAR] * 1000000 +
          lt[LT_MON]  * 10000 +
          lt[LT_MDAY] * 100 +
          lt[LT_HOUR];
   ```

6. `tnow >= tt` 时**先从 event_list 删除，再触发**，避免重入重复触发；触发异常写 `static/event` 日志。
7. `at_when/5` 仅允许 euid 为 ROOT 的对象登记；EX 为内部守护进程，不开放外部注册。
8. `at_after/5` 负数=绝对值，非负数=相对当前时间相加；LPC `LT_MON` 为 C `localtime` 的 0–11。

### 2. 月份语义（不可"修正"）

- LPC 事件脚本用 `month = -7` 表示 **8 月**（0-based），`day = -17` 表示 17 日。
- EX `GameTime.Calendar.localtime/1` 的 `month` 是 1–12；移植时先把当前月份转成 LPC 0-based，
  在 LPC 空间计算键，再比较。**不做月份归一化**，保留 LPC 的跨年数值键行为。
- `at_after(1, -7, -17, -12, STATUS_PROMPT)` 即「明年 8 月 17 日 12:00 提示」；
  随后 `at_after(0, 0, 1, -18, STATUS_START)` 得 8 月 18 日 18:00 起潮。

### 3. 五个事件与奖励

| 事件 | 房间 | 首次登记 | 分支（random） | 记录 topic |
|---|---|---|---|---|
| 峨嵋日出 | `emei:jinding` | `(0,0,1,-5)` | `r==0` 佛光；`r<250` 日出；否则失败 | 峨嵋佛光 / 峨嵋日出 |
| 黄果树瀑流 | `dali:huanggs` | `(0,0,1,-5)` | `r==0` 激流；`r<250` 瀑布；否则失败 | 黄果树激流 / 黄果树瀑布 |
| 钱塘江潮信 | `hangzhou:qiantang` | `(1,-7,-17,-12,PROMPT)` | PROMPT→START→END→下一年 | 钱塘江潮信 |
| 长白山天池夜陨 | `guanwai:tianchi1` | `(0,0,1,-1)` | `r==0` 流星雨；`r<40` 夜空流星；否则失败 | 天池流星雨 / 夜空流星 |
| 无量山玉壁剑舞 | `wanjiegu:wlhoushan` | `(0,0,-15,-23)` | `r==0` 剑舞；`r<60` 仙影；否则失败 | 无量山玉壁剑舞 / 无量山玉壁仙影 |

关键奖励：

- 峨嵋佛光：`potential +5000`，佛学/大乘/喇嘛技能 `>=50` 时 `set_skill(lvl+1)`。
- 峨嵋日出：`improve_potential(1000 + random(100))`。
- 黄果树激流：`combat_exp +5000`、`potential +3000`；普通瀑流 `improve_potential(1000+random(100))` + `combat_exp +2000+random(200)`。
- 钱塘江起潮：仅 `combat_exp >= 10000` 的玩家获奖；`combat_exp +5000+random(5000)`、
  `improve_potential(3000+random(500))`、`improve_skill("force", 10000+random(10000))`。
- 天池流星雨：`potential +3000`、`combat_exp +5000`；`dodge`/`throwing` 达 80 且
  `can_improve_skill` 时 `improve_skill(..., 80000)`；`born_family == "关外胡家"` 且
  `mantian-xing >= 80` 且未习得 `can_perform/mantian-xing/xing` 时领悟绝技。
- 天池夜空流星：`improve_skill("throwing", 15000)`。
- 无量山剑舞：`potential +3000`、`combat_exp +10000`；`combat_exp <= 2000000` 时
  `sword`/`dodge` 达 80 且可提升则 `+40000`，`martial-cognize` 达 80 且可提升则 `+20000`。
- 无量山仙影：`improve_experience(2000 + random(500))`。

**重要映射**：LPC `improve_skill(skill, N)` 的 `N` 是**技能经验点**，单次调用最多升 1 级
（`feature/skill.c:287-343`），不是"升 N 级"。EX 用 `LearnGate.improve_skill/2`（先过 can_improve 门再 +1）。
`improve_experience` 是 LPC `user.c` 的另一条成长曲线，EX Stats 未建模该字段；本批用
`meta.env[:experience] / [:learned_experience]` 按 LPC `query_experience_limit()` 公式保存，
避免丢数据，且不复用 `potential`（两者语义不同）。

### 4. 地图册传闻

`MAP_D->record_rumor(obs, topic, event_ob)`：

1. 只对 `out_family` 玩家记录；
2. 同 topic 已记录则跳过；
3. 写 `rumor/<topic>` = 事件对象，`query_detail(topic)` 提供文本；
4. 提示逐字为：

   ```text
   你掏出地图册，翻到最后面，写下了有关『<topic>』的记录。
   ```

`map <topic>` 阅读逐字为：

```text
你翻到地图册的后面，仔细阅读有关『<topic>』的记载。
<WHT><query_detail(topic)><NOR>
```

EX 以 `meta.env[:rumor]` 嵌套 map（string topic → detail 文本）实现：
顶层 `:rumor` 原子键可被 Reborn 清除，topic 用字符串键避免 `String.to_atom` 用户输入。

## 三、关键映射表

| LPC | EX |
|---|---|
| `EVENT_D->at_when/at_after` | `Kantele.World.LandscapeEvent.at_after/2` + Daemon `event_list` |
| `set_heart_beat(60)` | `Scheduler.schedule_once` 链式 tick（`cycle_ms` 默认 60000，可注入） |
| `event->trigger_event(para)` | `LandscapeEvent.trigger/4` 纯函数产出 actions |
| `EVENT_DIR/*.c::create_event()` | `LandscapeEvent.next_schedule/3` |
| `all_inventory(room) + playerp + living` | `Presence.characters()` 按 `room_id` 过滤 + id 前缀 `player:` |
| `message("vision", msg, obs)` | 对每个目标投递 `{:text, msg}` |
| `CHANNEL_D->do_channel(..., "rumor", ...)` | `Kantele.Communication.announce("rumor", text)` |
| `ob->add("potential", n)` | `{:add_potential, n}` |
| `ob->improve_potential(n)` | `{:improve_potential, n}`（`Stats.improve_potential/3`） |
| `ob->improve_skill(s, N)` | `{:lpc_improve_skill, s}`（+1 级，带 can_improve 门） |
| `ob->improve_experience(n)` | `{:improve_experience, n}`（env 中的 LPC 经验曲线） |
| `MAP_D->record_rumor` | `meta.env[:rumor][topic] = detail` |
| `rumor[arg]->query_detail(arg)` | `MapCommand.run/2` 读取同一份 detail 文本 |

## 四、实施决策

1. 守护进程不开放外部事件注册：LPC 的 ROOT-euid 限制在 EX 由模块私有实现保证。
2. 触发前先删登记项，且 `catch` 异常只记日志，保留 LPC 的重入防护语义。
3. 触发后一律调用该事件的 `create_event()`（钱塘江 STATUS_END 的 fall-through 也如此）。
4. 目标筛选：在线玩家 + 房间 id 匹配 + `Carry.living?/1`；`meta.env` 保留 `out_family` / `born_family` / `rumor`。
5. 传闻细节在记录时固化为文本（LPC 是事件对象引用），内容取 `query_detail/1` 逐字文本，
   事件对象析构后仍可查询，语义等价且避免 atom 泄漏。
6. `can_perform/mantian-xing/xing` 按 EX 现有 `can_perform/<skill>/<mark>` 约定写 `meta.env` 平铺字符串键。

## 五、实施批次

| 批次 | 范围 | 验收 |
|---|---|---|
| S1 | 审计 LPC 源、确认 EX 缺口、建立本计划 | 已完成；房间 ID 与消费链均已核对 |
| S2 | 新增 `Kantele.World.LandscapeEvent` 纯函数与 `LandscapeEventDaemon` GenServer；调度/分支/随机/续约可注入 | 纯函数与 daemon 定向测试 |
| S3 | 新增玩家侧 `character/landscape_reward` 事件与路由：奖励、绝技、传闻记录 | 玩家侧定向测试（奖励/门/去重） |
| S4 | 接通 `map <topic>` 传闻查询、事件路由、监督树 | `map` 与路由定向测试；裸 `map` 行为不回归 |
| S5 | 文档、随机种子矩阵、`mix compile`、相邻定向测试、归档 | 无新增红；未授权不 commit/push |

## 六、验收记录（2026-12-14）

- **S2**：新增 `Kantele.World.LandscapeEvent`（LPC 时间键/0-based month、`at_after`、
  五事件三分支文案与奖励、qiantang 三态状态机、九个 `query_detail` 文本）与
  `Kantele.World.LandscapeEventDaemon`（15 秒延迟收集、60 秒链式心跳、先删后触发、
  `now`/`rng`/`find_targets`/`dispatch`/`announce`/`room_loaded?` 可注入、异常记日志）。
- **S3**：新增 `Kantele.Character.LandscapeRewardEvent`，在玩家进程内落地
  `add_potential` / `add_combat_exp` / `improve_potential` / `improve_experience` /
  `lpc_improve_skill` / `set_skill_if_at_least` / `learn_perform_if` / `record_rumor`。
  `improve_experience` 按 LPC `query_experience_limit()` 公式落到
  `meta.env[:experience]` / `[:learned_experience]`（保留原版 `p>80000→8000` 写法）；
  地图册传闻以 `meta.env[:rumor]` 嵌套 map 保存，`out_family` 与重复记录门均按 LPC 保留。
- **S4**：`character/landscape_reward` 注册在玩家首段 `scope(Kantele.Character)`；
  `MapCommand` 增加 `map <传闻>` 分支（白色 + NOR 逐字输出），裸 `map`/未知 topic
  仍走 `zone-map/look`；`LandscapeEventDaemon` 已接入监督树；`Reborn` 清档补入
  `:experience` / `:learned_experience`。
- **定向测试**：
  - `landscape_event_test.exs` + `landscape_reward_test.exs` + `map_command_test.exs`
    → **25 tests / 0 failures**（seed 0/1/2）。
  - 相邻 `news_command_test.exs` + `reborn_test.exs` + `reborn_includes_gate_test.exs`
    + `map_command_test.exs` → **45 tests / 0 failures**。
  - `mix compile` 通过，改动模块无新增编译告警。
- 未跑全量回归；未 commit / push。
