# Action 注册表缺口审计与移植计划

> 审计日期：2026-12-31  
> 依据：项目宪章 §0.1（完整移植、零信息丢失、发现缺口主动报告并建计划）  
> 审计工具：`python scripts/audit_action_registries.py`（读取 `MIX_ENV=test` 下 `Kantele.World.Loader.load()` 导出的真实世界数据）

## 一、审计口径与方法

按玩家输入的**真实分派顺序**对齐比较，不做「UCL verb 直接比对注册表 handler」的错位统计：

```
CommandController.recv
  → RoomActionDispatcher   : UCL room.actions[verb] = handler → RoomActionHandlers.@registry[room_id][handler]
  → NpcActionDispatcher    : UCL npc.meta.init.add_actions[verb] → NpcActionHandlers.@registry[room_id][verb]
                                                                → @global_verbs → CommandVerbs 全局命令
  → ItemActionDispatcher   : UCL item.meta.actions[].handler → ItemActionHandlers.@registry[handler]
  → RelayEmoteDispatcher → Commands.call → "What?"
```

- **房间 action** 以 `(room_id, handler)` 比对 `RoomActionHandlers.@registry`（含 `@pig_actions` / `@qiyuan_actions` 展开）。UCL 未注册的 handler 若其 verb 命中 `CommandVerbs` 全局命令，仍有全局行为兜底；否则玩家收到 "What?"。
- **NPC add_actions** 以 `(room_id, verb)` 比对 `NpcActionHandlers.@registry` + `@global_verbs` + `CommandVerbs` 全局命令。另有 `RoomActionDispatcher` 先期拦截的情况（同房间同 verb 已被房间 handler 注册）不算真缺口。
- **物品 actions** 以 handler 名比对 `ItemActionHandlers.@registry`。
- 世界数据规模：`rooms=4410`、`characters=3476`、`items=2206`；全局命令 584 个。

### 总览

| 层级 | UCL 声明 | 注册表 | 完全无兜底真缺口 | 全局命令兜底 | 注册表失效/漂移 |
|---|---|---|---|---|---|
| 房间 actions | 491 `(room,handler)` / 332 房间 | 460 `(room,handler)` / 307 房间 | **15** | 19 | 3 |
| NPC add_actions | 592 `(room,verb)` | 87 `(room,verb)` + 2 `@global_verbs` | **19** | 486 | 16（另 1 项由房间 handler 覆盖） |
| 物品 actions | 52 个不同 handler / 282 条 | 55 个 handler | **0** | — | 3（已注册但 UCL 未用） |

> 缺口语义：真缺口 = UCL 声明了该对象的私有动作，但 ex 无对应注册 handler、且无全局命令兜底 → 玩家输入该 verb 落到 `CommandView "unknown"`（"What?"），LPC 原有交互完全丢失。

---

## 二、房间 action 真缺口（15 项）

| # | 房间 | handler | verb | LPC 源 | ex 现状 / 判定 | 优先级 |
|---|---|---|---|---|---|---|
| R1 | `beijing:liandan_fang` | `do_liandan` | `liandan` | `d/beijing/liandan_fang.c` | ⚠️ 已知缺口（`docs/comments/beijing_comments.md`）：炼丹炉，检查 busy/进度/jing/qi，成功/失败/珍品分支与炼丹术提升，gameplay 相关 | P1 |
| R2 | `beijing:liandan_lin` | `do_cai` | `cai` | `d/beijing/liandan_lin.c` | ⚠️ 已知缺口：采药，检查 fighting/busy/jing/qi/caiyao 进度，随机结果 + 本草常识提升（覆盖 `liandan_lin1-8` 继承链） | P1 |
| R3 | `beijing:front_yard` | `do_jida` | `jida` | `d/beijing/front_yard.c` | ⚠️ 已知缺口：击打木人桩，练 cuff/strike，检查技能等级/qi/忙状态 | P1 |
| R4 | `beijing:front_yard2` | `do_jida` | `jida` | `d/beijing/front_yard2.c` | ⚠️ 已知缺口：同上 | P1 |
| R5 | `beijing:front_yard2` | `do_tiao` | `tiao` | `d/beijing/front_yard2.c` | ⚠️ 已知缺口：跳跃木人桩，练 dodge/bagua-bu | P1 |
| R6 | `beijing:aofu_shufang` | `do_xian` | `xian` | `d/beijing/aofu_shufang.c` | 文档称由 `turn.ex` 的 `hua`/`bashou` 分支承接，但 UCL 同时声明 `xian = "do_xian"` 且注册表无此项 → 需核对 `turn.ex` 是否完整覆盖 `xian`，否则补注册 | P2 |
| R7 | `beijing:hg_w` | `do_body` | `body` | `d/beijing/hg_w.c` | ⚠️ 已知缺口（`beijing_comments.md`）：LPC 具体行为待逐条核对 | P2 |
| R8 | `guanwai:famu` | `do_famu` | `famu` | `d/guanwai/famu.c` | ❗ 未在 `guanwai_comments.md` 单独登记，关外专项计划建议中提及；需补实现 | P1 |
| R9 | `guanwai:jingxiu` | `do_kick` | `kick` | `d/guanwai/jingxiu.c` | ⚠️ 已知缺口：同房间 `do_push`/`do_knock` 已实现，`do_kick` 未实现 | P1 |
| R10 | `guanwai:taxue` | `do_amble` | `amble` | `d/guanwai/taxue.c` | ⚠️ 已知差异（`guanwai_comments.md`）：踏雪赋，含 `is_valid`/`long` 分支 | P2 |
| R11 | `hengyang:hengyang_shop` | `play_xiao` | `play` | `clone/shop/hengyang_shop.c`（经 SHOP 继承） | **UCL 声明错挂**：LPC 本房无 `add_action("play_xiao","play")`；`play_xiao` 实为竹箫物品动作，已在 `ItemActionHandlers` 注册 → 应清理 UCL 冗余声明或登记为转换Artifact，无需新增房间 handler | P2 |
| R12 | `huanggong:shufang` | `do_press` | `press` | `d/huanggong/shufang.c` | ✅ 已判定合理跳过：`do_press` 目标 `huanggong:mishi` 在 LPC 源中不存在（空目标死内容），见 `docs/comments/huanggong_comments.md` | 结案 |
| R13 | `songshan:songshan_chufang` | `do_serve` | `serve` | `d/songshan/songshan_chufang.c` | **注册表 room_id 漂移**：`songshan_comments.md` 与 `NpcActions.Serve` 已完整实现嵩山厨房门控+馒头/清水+ricewater 计数，但注册在 `"songshan:chufang"`（房间不存在）；UCL 实际房间为 `songshan:songshan_chufang` → **改注册即生效** | **P0** |
| R14 | `tianlongsi:munitang` | `do_exit` | `exit` | `d/tianlongsi/munitang.c` | ✅ 已判定合理跳过：LPC `do_exit` 函数体为空、无语义；出口恒存在，见 `tianlongsi_comments.md` | 结案 |
| R15 | `wudu:huxue2` | `do_train` | `rain` | `d/wudu/huxue2.c` | ❗ 未登记缺口：LPC `add_action("do_train", "rain")`，同房间 `search` 已实现，`do_train` 未实现 | P1 |

### 房间项「未注册但有全局命令兜底」（19 项，非立即阻断）

| 房间 | handler | verb | 全局兜底 |
|---|---|---|---|
| `chengdu:guangchang` | `do_get` | get | get |
| `death:inn1` | `redirect_ask` | ask | ask |
| `death:sky1`–`death:sky12`（12 间） | `do_move` | up | up |
| `death:yinyangta18` | `do_fang` | put | put |
| `guanwai:huagai`, `guanwai:tiyun` | `do_yanlian` | yanlian | yanlian |
| `suzhou:suzhou_shop` | `do_put` | put | put |
| `tianlongsi:munitang` | `do_quit` | quit | quit |

> 全局兜底意味着不会落到 "What?"，但会执行通用命令而非 LPC 私有逻辑。
> **2027-01-01 复核结论**：逐条对照 LPC 源码后，19 项中 **17 项存在全局命令无法覆盖的私有语义**，
> 属于真实信息丢失缺口，已升级为 **P2-B 专项**（见 §七）；仅 `suzhou:suzhou_shop do_put`
> 经核实为 UCL 转换错挂（`clone/shop/suzhou_shop.c` 无 `add_action("do_put", "put")`）。

### 房间注册表失效条目（3 项）

| 房间 | handler | 判定 |
|---|---|---|
| `shenlong:zhang3` | `do_join` | **绑定错误**：`zhang3` 在 UCL 中是 NPC（`shenlong:zoulang` 房间），无同名房间；已实现的 `RoomActions.Shenlong.Zhang3.Join` 挂到房间注册表上永远不可达 → 应改绑到 NPC 侧 `shenlong:zoulang` / `join`（见 NPC 缺口） |
| `tianlongsi:doushuai` | `do_pushin` | 房间存在但 `actions = {}`，已注册 handler 不可达（UCL 未声明该动作） |
| `tianlongsi:sanwugong` | `do_dian` | 房间存在但 `actions = {}`，已注册 handler 不可达 |

---

## 三、NPC add_actions 真缺口（19 项）

| # | 房间 | verb | NPC | LPC 源 / ex 现状 | 分类与建议 | 优先级 |
|---|---|---|---|---|---|---|
| N1 | `beijing:dongchang` | `decide` | 海公公 | `d/beijing/npc/haigonggong.c::do_decide`；`NpcActions.Decide` 已实现 `haigonggong/3` 且 `run/2` 有 `{"decide","beijing:dongchang"}` 分支 | **纯漏注册**：在 `NpcActionHandlers.@registry["beijing:dongchang"]` 加 `"decide" => {Decide, :run}` | **P0** |
| N2 | `songshan:songshan_chufang` | `serve` | 厨师 | `d/songshan/songshan_chufang.c`；`NpcActions.Serve` 已实现，但内部硬编码 `"songshan:chufang"` 且注册表用旧 room_id | **room_id 漂移**：改 `Serve.do_serve/2` 判定与注册 room_id 为 `songshan:songshan_chufang` | **P0** |
| N3 | `tulong:was_lou4` | `yun` | 赵敏 | `d/tulong/yitian/npc/zhao.c::do_yun`；`NpcActions.Yun` 已实现 `yun roar` 广播，注册表缺本房间 | **补注册**（本房 `bi` 已注册给 `Yitian`，`yun` 不冲突） | **P0** |
| N4 | `wuguan:guofu_gate` | `yun` | 武敦儒 | `d/wuguan/npc/wudunru.c::do_yun`；`NpcActions.Yun` 通用实现可覆盖 | **补注册** | **P0** |
| N5–N9 | `beijing:qingmu_dating` / `qingmu_dayuan` / `qingmu_fang1` / `qingmu_fang2` / `qingmu_fang3`（陈近南、玄贞道长、徐天川、关安基、樊纲/祁彪清/风际中） | `join` | 天地会群 NPC | `kungfu/class/yunlong/{chen,xuanzhen,xutianchuan,guananji,fangang,qibiaoqing,fengjizhong}.c::do_join` | ❗ 未实现：`NpcActions.Join` 仅支持 `pk:entry`；需新建天地会入会 handler（按 NPC name 分派或通用门序），批量注册 5 房间 | P1 |
| N10 | `city:beimen` | `join` | 马超兴 | 对应 NPC 源 `do_join` | ❗ 未实现，需补 | P1 |
| N11 | `city:duchang` | `join` | 胖头陀 | 对应 NPC 源 `do_join` | ❗ 未实现，需补 | P1 |
| N12 | `shenlong:dating` | `flatter` | 洪安通 | `kungfu/class/shenlong/hong.c::do_flatter`；`NpcActions.XingxiuFlatter` 只服务 `xiyu:riyuedong` 丁春秋 | ❗ 未实现：需新建洪安通吹捧 handler | P1 |
| N13 | `shenlong:dating` | `join` | 洪安通 | `kungfu/class/shenlong/hong.c::do_join` | ❗ 未实现（可与 N14、`shenlong:zhang3` 一起做神龙教入教专项） | P1 |
| N14 | `shenlong:jushi` | `join` | 苏荃 | `kungfu/class/shenlong/su.c::do_join` | ❗ 未实现，同上 | P1 |
| N15–N18 | `city:leitai` | `bi` / `bihua` / `h` / `qiecuo` | 公平子 | `adm/npc/referee.c::do_bihua` / `do_halt` / `do_no`（`add_action` 注册 13 个动词） | ❗ 未实现：比武裁判全套流程（`bihua`/`bi`/`hit`/`fight`/`qiecuo`、`halt`/`h`、`beg`/`steal`/… 拒绝），需新建 `NpcActions.Referee` | P1 |
| N19 | `wuguan:guofu_gate` | `join` | 武敦儒 | `d/wuguan/npc/wudunru.c::do_join` | ❗ 未实现，需补 | P1 |

> 假阳性排除：`lingzhou:yipinjieyin` / `join` / 努儿海 —— 虽 NPC 侧未注册，但同房间 `actions = { join = "do_join" }` 且 `RoomActionHandlers` 已注册 `RoomActions.Lingzhou.Nuerhai.Join`，`RoomActionDispatcher` 先于 NPC 分派执行，实际可用，不计入 19 项真缺口。

### NPC 注册表多余/漂移条目（16 项）

| 类别 | 条目 | 说明 |
|---|---|---|
| room_id 漂移 | `songshan:chufang serve` | UCL 无此房间，实际为 `songshan:songshan_chufang` |
| 动词无 UCL 声明 | `tulong:jiulou yun`、`tulong:was_dayuan yun` | 房间存在，但当前 UCL 中对应房间的 NPC `add_actions` 均无 `yun`（`tulong:was_lou4` 的赵敏才有） |
| 峨眉跪拜残留 | `emei:{fushouan,hcaguangchang,hcazhengdian,lingwenge,qfadadian,qingyinge,wanxingan,wnadian,woyunan} kneel`（9 项） | 当前 UCL 对应房间 NPC 未声明 `kneel`；疑似旧版本 UCL 残留 |
| 雪山跪拜残留 | `xueshan:{cedian1,cedian2,dadian,shanmen} kneel`（4 项） | 同上 |

> 以上 16 项不会破坏游戏行为（注册多于声明，仅空转），但会造成 `hints` 统计与维护误导，应在 P0/P1 同时清理或核对 UCL 是否误删了 NPC `add_actions`。

### NPC 未注册但命中全局命令（486 项）

绝大多数为 `ask`/`help`/`buy`/`list`/`hire` 等通用命令，由全局命令兜底，不构成 "What?" 阻断。后续若逐项核对发现全局命令语义与 LPC 私有 `do_*` 不等价，再按地区专项登记。

---

## 四、物品 actions

- UCL 52 个不同 handler / 282 条 `meta.actions` 声明；`ItemActionHandlers.@registry` 55 个 handler。
- **未注册缺口：0**。
- 已注册但 UCL 未引用：`buzhen`、`do_apply`、`pozhen`（`do_apply` 为全局 `can_be_applied` 膏药通道，`buzhen`/`pozhen` 需核实是否为历史遗留，不影响运行）。

---

## 五、分阶段实施计划

### P0 — 纯注册修复与绑定纠错（改动小、零信息丢失收益最高）

1. `RoomActionHandlers`：`"songshan:chufang"` → `"songshan:songshan_chufang"`（`do_serve`）；同步修 `NpcActions.Serve.do_serve/2` 的 room_id 判定。
2. `NpcActionHandlers`：
   - `"beijing:dongchang"` 增 `"decide" => {Decide, :run}`；
   - `"songshan:songshan_chufang"` 增 `"serve" => {Serve, :run}`；
   - `"tulong:was_lou4"` 增 `"yun" => {Yun, :run}`；
   - `"wuguan:guofu_gate"` 增 `"yun" => {Yun, :run}`；
   - 处理 `shenlong:zhang3 do_join` 错绑：将 `RoomActions.Shenlong.Zhang3.Join` 接到 NPC `shenlong:zoulang`（先核对 UCL 中 `zhang3` 所在房间）。
3. 清理/核对 16 项 NPC 注册表多余条目与 3 项房间注册表失效条目（确认是 UCL 误删还是注册表残留）。
4. 定向测试：`mix test test/kantele/world/room_actions/ test/kantele/world/npc_actions/ test/kantele/world/item_actions/` 及对应 dispatcher 测试。

### P1 — LPC 有实现、ex 完全缺失的 handler（按地区专项推进）

| 专项 | 涉及条目 | 建议模块 |
|---|---|---|
| 北京炼丹/木人桩 | R1–R5 | `lib/kantele/world/room_actions/beijing/liandan_fang/liandan.ex`、`liandan_lin/cai.ex`、`front_yard/jida.ex`、`front_yard2/{jida,tiao}.ex` |
| 关外/五毒 | R8、R9、R15 | `guanwai/famu/famu.ex`、`guanwai/jingxiu/kick.ex`、`wudu/huxue2/train.ex` |
| 天地会入会 | N5–N9 | `lib/kantele/world/npc_actions/tiandihui_join.ex`（按 NPC 名分派，批量注册 5 房间） |
| 神龙教入教/吹捧 | N12–N14 | `lib/kantele/world/npc_actions/shenlong_join.ex`、`shenlong_flatter.ex` |
| 城门/赌场/郭府入会 | N10、N11、N19 | 视 LPC 分支复杂度归入天地会/通用入会或独立 handler |
| 公平子擂台裁判 | N15–N18 | `lib/kantele/world/npc_actions/referee.ex`（完整移植 `adm/npc/referee.c`） |

### P2 — 核对与结案项

- R6 `beijing:aofu_shufang do_xian`：核对 `turn.ex` 是否完整承接 `xian`。
- R7 `beijing:hg_w do_body`、R10 `guanwai:taxue do_amble`：逐条对照 LPC 补齐。
- R11 `hengyang:hengyang_shop play_xiao`：确认 UCL 错挂后清理声明或登记为转换器 Artifact。
- R12 / R14 已判定合理跳过，保持结案。
- 19 项「房间 handler 仅全局命令兜底」逐项核对私有语义是否等价。

---

## 六、验收标准

1. 运行 `python scripts/audit_action_registries.py`（2027-01-01 终审）：
   - 房间 actions：UCL 491 `(room,handler)` / 332 房，注册表 486 `(room,handler)` / 328 房，
     **未注册 5 项 = R11(`play_xiao` 错挂) + R12(`do_press` 空目标) + R13(`serve` 由 NPC 侧覆盖) + R14(`do_exit` 空函数) + F18(`suzhou_shop do_put` 错挂)**，
     有效真缺口 **0**；注册表多余/失效 **0**。
   - NPC add_actions：UCL 592 `(room,verb)`，注册表 100 pairs + 2 `@global_verbs`，
     **TRUE GAP 0**，注册表多余/漂移 **0**。
   - 物品 actions：UCL 52 handler / 注册表 55，**未注册 0**，多余 3（`buzhen`/`do_apply`/`pozhen` 历史项）。
2. 每个新增/修改 handler 按项目惯例配套定向测试，通过 `mix compile` 与对应 `mix test <文件>`。
3. 新增改动按 §0.4 登记 `docs/待全量回归清单.zh-CN.md`，由用户决定何时分批全量回归。

---

## 七、P2-B：「全局命令兜底」复核升级出的私有 handler 缺口（2027-01-01）

> 复核方法：逐条读 LPC `d/<zone>/<room>.c` 的 `init()` / `do_*()`，与 ex `lib/kantele/character/commands/`
> 同名全局命令比对语义。结论：**全局命令存在 ≠ 语义等价**；以下 17 项若只靠全局兜底，
> LPC 私有判定、文案、奖励与传送全部丢失，按 §0.1 必须补注册私有 handler。

| # | 房间 | handler | verb | LPC 私有语义（全局兜底缺失部分） | ex 建议模块 |
|---|---|---|---|---|---|
| F1 | `chengdu:guangchang` | `do_get` | get | `get all` 拒绝「不要贪心，还是一样一样地拣吧！」；busy/fighting 拒绝；`temp.pick_gift` 2 秒冷却（set → clear_flag）；之后 `return 0` 放行全局 get | `RoomActions.Chengdu.Guangchang.Get` |
| F2 | `death:inn1` | `redirect_ask` | ask | `ask <自身 id> about 回家` → `do_stuff`：三步文案 + `reincarnate()` + 传送到 `city:wumiao` + vision 文案；其余 `return 0` | `RoomActions.Death.Inn1.RedirectAsk` |
| F3–F14 | `death:sky1`–`death:sky12` | `do_move` | enter/jump/move/tiao/up | 仅 `arg == "yunti"` 生效：`present("tian shen")` 各层不同拦阻文案（sky1/2/3 各异，sky4–12 统一），否则播「顺着云梯轻轻一纵…」并 `move` 到下一重天（sky12 → `skylocal`）；其余 `return 0` | `RoomActions.Death.Sky.Move`（按 room_id 分派） |
| F15 | `death:yinyangta18` | `do_fang` | fang/put | busy/朱雀已现/朱雀已宰/`arg != "qise yingluo"`/无七色璎珞 五道 `notify_fail`；销毁璎珞 + vision + spawn `/d/death/npc/zhuque` | `RoomActions.Death.Yinyangta18.Fang` |
| F16 | `guanwai:huagai` | `do_yanlian` | yanlian | 仅 `arg == "daojian-guizhen"` 且 `miaojia-jian>=250` + character 光明磊落 + 无 `hujia-daofa` + 手持 blade/sword + `random(10)==1` + `shen>50000`；`temp.learn_now` 防重；3 秒一跳共 16 段对白，末段 `set_skill("hujia-daofa", 1)` | `RoomActions.Guanwai.Huagai.Yanlian` |
| F17 | `guanwai:tiyun` | `do_yanlian` | yanlian | 同上镜像条件（`hujia-daofa>=250`、`光明磊落`/`国士无双`、无 `miaojia-jian`），16 段对白后 `set_skill("miaojia-jian", 1)` | `RoomActions.Guanwai.Tiyun.Yanlian` |

### P2-B 实施结果（2027-01-01 全部完成）

| # | 落地模块 | 定向测试 |
|---|---|---|
| F1 | `RoomActions.Chengdu.Guangchang.Get`（`trap/effect` `{:set_temp,"pick_gift",1}` + 2s `{:delete_temp}`） | `test/kantele/world/room_actions/chengdu/guangchang/get_test.exs` |
| F2 | `RoomActions.Death.Inn1.RedirectAsk`（三步私聊/两条 room 广播/还阳落 `city:wumiao`/新人影 vision） | `test/kantele/world/room_actions/death/inn1/redirect_ask_test.exs` |
| F3–F14 | `RoomActions.Death.Sky.Move`（12 房共用，天神三档拦阻文案 + `{respect}` + 逐层瞬移，终点 `death:skylocal`） | `test/kantele/world/room_actions/death/sky/move_test.exs` |
| F15 | `RoomActions.Death.Yinyangta18.Fang`（五道 `notify_fail` + 销毁七色璎珞 + 两段 vision + spawn `death:zhuque`） | `test/kantele/world/room_actions/death/yinyangta18/fang_test.exs` |
| F16–F17 | `RoomActions.Guanwai.YanlianStory` + `Huagai.Yanlian` / `Tiyun.Yanlian`（16 段逐字对白、3s 一跳、`{:yanlian_step, room_id}` 伪效果、末段授技能 1 级） | `test/kantele/world/room_actions/guanwai/yanlian_story_test.exs` |

### P2-B 结案项（无需新增 handler）

- `suzhou:suzhou_shop` / `do_put` / `put`（F18）：**UCL 转换错挂**（与 R11 同类）。LPC `clone/shop/suzhou_shop.c` 继承 `SHOP`，无
  `add_action("do_put", "put")`；`do_put` 实为 `d/suzhou/obj/box.c`（钱箱物品）私有动词。全局 `put` 兜底即可。

### P2-B 验收

1. 上述 17 项均注册到 `RoomActionHandlers.@registry[room_id][handler]`，并配套定向测试。
2. 复跑 `scripts/audit_action_registries.py`：房间真缺口仅余 R11/R12/R13/R14（分别为转换错挂、空目标死内容、NPC 侧覆盖、空函数体），
   NPC 真缺口 0，注册表失效 0。
3. 新增改动登记 `docs/待全量回归清单.zh-CN.md`，由用户决定分批全量回归时机。
