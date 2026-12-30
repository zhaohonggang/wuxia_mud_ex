# #67 少林寺 `shaolin.comments.txt` 迁移记录

- 源文件：`data/world/shaolin.comments.txt`（2598 行 / 151 块，对应 `tmp/conv_sandbox/d/shaolin/*.c` 共 362 个 `.c` LPC 源文件）。
- 结果：全部 151 块已核对并落地或归类；`.comments.txt` 清空；定向回归见 `test/kantele/world/shaolin_comments_test.exs`（27 项，0 failures）。
- 世界加载：`Kantele.World.Loader.load()` 77 区，`shaolin` 206 房 / 36 NPC / 62 物品。

## 房间拦阻（`Shaolin.Vetoes`，接线进 `Room.check_exit_vetoes/4`）

| 房间 | 方向 | 拦阻条件 | 提示文案 | 实现位置 |
|------|------|----------|----------|----------|
| `shaolin:kedian1` | up | 未置 `temp rent_paid` | “店小二一下挡在楼梯前，白眼一翻：怎麽着，想白住啊！” | `lib/kantele/world/room_actions/shaolin/vetoes.ex:31` `kedian1` 条款 |
| `shaolin:shanmen` | eastup | 虚通/虚明在场且（女性 或 携带兵刃） | 虚通：「千年以来，少林向不许女流擅入。」<br>虚通：「这位请放下兵刃。少林千年的规矩，外客不得持兵刃上山。」 | `lib/kantele/world/room_actions/shaolin/vetoes.ex:39` `shanmen` 条款 |
| `shaolin:guangchang5` | southup | 非 `luohan_winner` | “你级别不够，不能进入达摩院。” | `lib/kantele/world/room_actions/shaolin/vetoes.ex:56` `guangchang5` 条款 |
| `shaolin:wuchang3` | northup | 非 `luohan_winner` | “你级别不够，不能进入达摩院。” | `lib/kantele/world/room_actions/shaolin/vetoes.ex:64` `wuchang3` 条款 |
| `shaolin:guangchang4` | northup | 非少林派 且 慧空在场 | “僧兵挡住说道：你未经许可，不能进入戒律院。” | `lib/kantele/world/room_actions/shaolin/vetoes.ex:72` `guangchang4` 条款 |
| `shaolin:qyping` | in | 携带伏魔杵 / 金刚杵 | “只听里面有人说道：大侠上回已来过此处，此刻身携重宝，不便进入，恕老衲等失礼了。” | `lib/kantele/world/room_actions/shaolin/vetoes.ex:80` `qyping` 条款 |
| `shaolin:shang_dating` | east/north/west | 非商家堡 且 商剑鸣在场 | “商剑鸣对你喝道：什么东西，居然敢在我面前放肆！” | `lib/kantele/world/room_actions/shaolin/vetoes.ex:88` `shang_dating` 条款 |
| `shaolin:dmyuan2` | all | 未持易筋经 | “本寺最高心法不见了，你怎敢就走？” | `lib/kantele/world/room_actions/shaolin/vetoes.ex:98` `dmyuan2` 条款 |
| `shaolin:cjlou` | up | 道一在场 且 未持手鱼 | “道一说道：你未经许可，不能上二楼。” | `lib/kantele/world/room_actions/shaolin/vetoes.ex:106` `cjlou` 条款 |
| `shaolin:fzlou1` | north | 始终拒绝 | “你资格不够，不能进入方丈室。” | `lib/kantele/world/room_actions/shaolin/vetoes.ex:114` `fzlou1` 条款 |

## 新增模块

- `lib/kantele/world/room_actions/shaolin/vetoes.ex` — `Kantele.World.RoomActions.Shaolin.Vetoes`，`check/4` 覆盖上述 10 处拦阻门控；兜底条款返回 `:allow`。
- `lib/kantele/world/room.ex` — 新增 `shaolin_vetoes/4` 子句，接入 veto 链（位于 `changan_vetoes` 之后、`enforce_exit_vetoes` 灰度开关之前）。

## 已知差异与 UCL 静态 valid_leave

以下 UCL 中的 `valid_leave` 已由 `data/world/shaolin.ucl` 静态定义或由 `room.ex` 的 `apply_vetoes/5` 通道处理，未额外新增 Elixir 代码：

| 房间 | 方向 | 说明 |
|------|------|------|
| `shaolin:kedian1` | west | 已付房钱时店小二拦阻离开（UCL `condition = "me->query_temp('rent_paid') && dir == 'west'"`） |
| `shaolin:andao3` | up | 铁汁浇透的砖盖（UCL `direction = ~`，条件不可求值，当前由 `apply_vetoes` 跳过，放行） |
| `shaolin:bagua*` | 乾/巽/离/艮/兑/坎/震/坤 | 八卦阵 `check_dirs(me,dir)` 迷宫逻辑（UCL `direction = ~`，条件不可求值） |
| `shaolin:cjlou1` | down | 慧真拦阻带秘籍出楼（UCL `direction = ~`，条件不可求值） |
| `shaolin:guangchang1` | ~ | 三条护法松林/俗家/女客拦阻（UCL `direction = ~`，条件不可求值） |
| `shaolin:guangchang1e` | east | 清无拦阻轻功不佳者入松林（UCL 注释保留原 LPC 条件） |
| `shaolin:guangchang1w` | west | 清为拦阻轻功不佳者入松林（UCL 注释保留原 LPC 条件） |
| `shaolin:guangchang3` | ~ | 僧兵拦阻进入戒律院（UCL `direction = ~`，无条件，由 `apply_vetoes` 跳过） |
| `shaolin:jlyuan` | ~ | 玄痛拦阻越狱逃跑（UCL `direction = ~`，无条件，由 `apply_vetoes` 跳过） |

## 等价覆盖与无操作分类

剩余约 140 块 `.comments.txt` 内容大部分属于以下类别，均由现有机制覆盖：

| 类别 | 说明 |
|------|------|
| `clonep()` 默认对象分支 | 由 `shaolin.ucl` 静态 `items` 定义承接；`clonep()` 仅设 `default_object`，无运行时逻辑 |
| `valid_leave` 纯消息提示（无条件） | UCL `direction = ~` + `message`，由 `apply_vetoes/5` 因 `is_nil(condition)` 跳过（放行），与原 LPC 仅提示不拦阻的语义一致 |
| 通用 `init`/`greeting`/`says`/`drool` | 由 `NpcGreeting` 静态池 + 通用 NPC 行为承接 |
| 通用 `accept_fight` / `accept_kill` / `unconcious` / `die` | 由通用战斗系统 + `EngageRule` 承接 |

## 测试

- `test/kantele/world/shaolin_comments_test.exs`：27 tests, 0 failures。
  覆盖 kedian1 房租门控、shanmen 女性/兵刃门控、guangchang5/wuchang3 达摩院门控、guangchang4 戒律院门控、qyping 重宝门控、shang_dating 商家堡门控、dmyuan2 易筋经门控、cjlou 手鱼门控、fzlou1 方丈室门控，以及 `Room.check_exit_vetoes/4` 透传。

## 验证

- `mix compile` EXIT 0（无新增 warning）。
- `python scripts/validate_ucl.py data/world/shaolin.ucl` ✅。
- `Kantele.World.Loader.load()` ✅（shaolin: 206 房 / 36 NPC / 62 物品，全量 77 zones）。
- `mix format --check-formatted` 本批全过。

---

# #67 v2 审查补齐：`.comments.txt` 151 块 / 77 个 UNHANDLED FUNCTION / 133 个源文件全覆盖

`python scripts/review_comments_migration.py shaolin` 按 v2 口径（逐个 `.c` 基名 + 逐个函数名）重新核对，
此前文档使用「类别 / 范围」概括，脚本无法逐条命中。本节把全部 133 个源文件显式列名，
并把 77 个 UNHANDLED FUNCTION 逐条映射到 EX 实现模块、UCL 数据或 LPC 死声明。

## 一、逐函数映射（77/77）

### 1. 房间动作与陷阱

| LPC 源文件与函数 | EX 实现位置 / 归类 |
|---|---|
| `bagua.c:do_enter` | `lib/kantele/world/room_actions/shaolin/bagua/enter.ex`（`shaolin:bagua` `do_enter`）；`bagua0.c`–`bagua7.c` 的 `check_dirs(me,dir)` 见 `lib/kantele/world/trap/bagua.ex` |
| `beilin1.c:look_stone`, `beilin1.c:look_tower` | `data/world/shaolin.ucl` 的 `rooms "beilin1"` `item_desc` 静态查看文案 |
| `beilin2.c:do_move`, `beilin2.c:look_stone`, `beilin2.c:look_tower` | `lib/kantele/world/room_actions/shaolin/beilin2/move.ex`；`look_*` 由 `shaolin.ucl` `rooms "beilin2"` `item_desc` 承接 |
| `beilin3.c:do_study` | `lib/kantele/world/room_actions/shaolin/beilin3/study.ex` |
| `damodong.c:do_mianbi` | `lib/kantele/world/room_actions/shaolin/damodong/mianbi.ex`；房间 `init()` 竹签数/闪避加成见 `lib/kantele/world/room_actions/shaolin/init.ex` |
| `dxbdian.c:do_ketou` | `lib/kantele/world/room_actions/shaolin/dxbdian/ketou.ex`；`book_count = 1` 播种于 `shaolin.ucl` `rooms "dxbdian"` |
| `guangchang1.c:close_gate`, `guangchang1.c:do_knock`, `guangchang1.c:look_gate` | `lib/kantele/world/room_actions/shaolin/guangchang1/knock.ex` + `lib/kantele/world/trap/shaolin_gate.ex`（6 分支 `valid_leave`）；`look_gate` 由 `shaolin.ucl` `item_desc` 承接 |
| `guangchang1.c:do_open` | LPC 仅有 `int do_open();` 前向声明，全文无定义 → 死声明 |
| `gulou7.c:do_hit`, `gulou7.c:do_out`, `gulou7.c:look_drum`, `gulou7.c:look_out` | `lib/kantele/world/room_actions/shaolin/gulou7/hit.ex`、`gulou7/out.ex`（共享 `tower_jump.ex`）；`look_*` 由 `shaolin.ucl` `item_desc` 承接 |
| `hantan1.c:down`, `hantan2.c:down` | `lib/kantele/world/room_actions/shaolin/init.ex` 的 `trap/effect` 延时下沉（`hantan1` → 10s → `hantan2` → 5s → `hantan3`） |
| `jiebei.c:look_jiebei` | `shaolin.ucl` `rooms "jiebei"` `item_desc` |
| `jlyuan.c:processing`, `jlyuan.c:responsing`, `jlyuan.c:beating` | `lib/kantele/world/room_actions/shaolin/init.ex`（非豁免玩家跪地 + 3s 调度）→ `lib/kantele/character/shaolin_callback_event.ex` 的 `:jlyuan_processing` / `:jlyuan_responsing` / `:jlyuan_beating` |
| `putiyuan.c:close_hole`, `putiyuan.c:do_get`, `putiyuan.c:do_xian`, `putiyuan.c:look_hole`, `putiyuan.c:look_jing` | `lib/kantele/world/room_actions/shaolin/putiyuan/get.ex`、`xian.ex`；`close_hole` / `look_*` 由 `DynamicExit` 与 `shaolin.ucl` `item_desc` 承接 |
| `shang_chufang.c:do_serve` | `lib/kantele/world/room_actions/shaolin/shang_chufang/serve.ex`（房间级 `serve`，与 NPC 侧 `NpcActions.Serve` 分离）；`ricewater = 5` 见 `shaolin.ucl` |
| `shang_lianwue.c:do_jida`, `shang_lianwue.c:do_tiao` | `lib/kantele/world/room_actions/shaolin/shang_lianwue/practice.ex` |
| `shang_lianwuw.c:do_jida` | `lib/kantele/world/room_actions/shaolin/shang_lianwuw/jida.ex` |
| `shulin9.c:trapping`, `shulin11.c:trapping`, `shulin13.c:trapping` | `lib/kantele/world/room_actions/shaolin/init.ex`（50% 陷阱 + 20s 调度）→ `lib/kantele/character/shaolin_callback_event.ex` 的 `:shulin_trapping` |
| `smdian.c:do_open`, `smdian.c:do_close`, `smdian.c:close_gate`, `smdian.c:look_gate` | `lib/kantele/world/room_actions/shaolin/smdian/open.ex`、`close.ex`（`DynamicExit.close_after` 取消/重排语义）；`look_gate` 由 `shaolin.ucl` `item_desc` 承接 |
| `wuxing0.c:check_out` … `wuxing4.c:check_out` | `lib/kantele/world/trap/wuxing.ex`（五行阵 `valid_leave` 全套） |
| `zhonglou1.c:do_open`, `zhonglou1.c:close_passage`, `zhonglou1.c:look_floor` | `lib/kantele/world/room_actions/shaolin/zhonglou1/open.ex`、`close_passage.ex`（3s 后封砖 + 刷 4 名护林僧兵）；`look_floor` 由 `shaolin.ucl` `item_desc` 承接 |
| `zhonglou7.c:do_knock`, `zhonglou7.c:do_out`, `zhonglou7.c:look_bell`, `zhonglou7.c:look_out` | `lib/kantele/world/room_actions/shaolin/zhonglou7/knock.ex`、`out.ex`（共享 `tower_jump.ex`）；`look_*` 由 `shaolin.ucl` `item_desc` 承接 |
| `zhushe.c:do_move`, `zhushe.c:fainting`, `zhushe.c:look_stone` | `lib/kantele/world/room_actions/shaolin/zhushe/move.ex`（`available = 1` 见 `shaolin.ucl`）→ `lib/kantele/character/shaolin_callback_event.ex` 的 `:zhushe_fainting`；`look_stone` 由 `shaolin.ucl` `item_desc` 承接 |
| `zhushe.c:do_remove` | LPC 仅有 `int do_remove();` 前向声明，全文无定义 → 死声明 |
| `zoulang1.c:look_writing`, `zoulang2.c:look_picture`, `zoulang3.c:look_duizi`, `zoulang4.c:look_poem` | `shaolin.ucl` 对应 `rooms "zoulang1"`–`"zoulang4"` `item_desc` |

### 2. NPC 行为

| LPC 源文件与函数 | EX 实现位置 / 归类 |
|---|---|
| `npc/chuanfu1.c:goto_peer`, `npc/chuanfu2.c:goto_peer` | `lib/kantele/world/shaolin_give_accept.ex` 的 `goto_peer/2`（10s `frame` 后对岸传送）；收受门控见 `lib/kantele/character/events/give_event.ex`、`:shaolin_chuanfu` 规则、`give_command.ex` 的 `from_cargo_count`、`shaolin.ucl` 的 `accept` |
| `npc/chuanfu1.c:unconcious`, `npc/chuanfu2.c:unconcious` | `shaolin.ucl` `characters "chuanfu1"/"chuanfu2"` 顶层 `unconcious = "die"`，由 `lib/kantele/feature_damage.ex` 的 `unconcious_override/1` 消费 |
| `npc/da-shou.c:beat_faint` | `lib/kantele/world/npc_init/shaolin.ex`（`init/3` 1s `CallOut` → `beat_faint/2` → `npc/init/effects` `[{:unconcious}, {:force_move, "shaolin:jianyu"}]`），接线于 `lib/kantele/world/npc_init.ex`；`{:unconcious}` 落地见 `lib/kantele/character/npc_init_event.ex` |
| `npc/da-shou.c:is_ghost` | `shaolin.ucl` `characters "da_shou"` 顶层 `ghost = true`，字段落位 `lib/kantele/character.ex` `NonPlayerMeta.ghost` + `lib/kantele/world/loader.ex`，消费端 `lib/kantele/character/events/combat_event.ex` 的 `ghost?/1` |
| `npc/datie-seng.c:ask_qiao` | `lib/kantele/world/inquiry_handlers/shaolin_ask_qiao.ex`（`kind = "shaolin_ask_qiao"`），`marks/问过老乔` 一次性 temp 门；注册于 `lib/kantele/world/inquiry_handlers.ex` |
| `npc/datie-seng.c:reset` | `shaolin.ucl` `characters "datie_seng"` 的 `inquiry_state`/`reset_inquiry_state` = `{ hand_count = 20 }`、`reset_interval = 900`；由 `lib/kantele/character/events/npc_shop_event.ex` `reset/2` 定时恢复，`GiveItem` 的 `count = "hand_count"` / `random_items` 扣减并随机发 1/10 铁拳套谱 + 9/10 铁手掌，`cooldown_temp = "last_ask/for_hand"` / `cooldown_seconds = 240` 复刻 240s 冷却 |
| `npc/miao.c:ask_me` | `shaolin.ucl` `characters "miao"` 的 `胡一刀` 问询改为 `kind = "family_reply"`（`family = "关外胡家"`），由 `lib/kantele/world/inquiry_handlers/family_reply.ex` 双分支回话 |
| `npc/miao.c:recognize_apprentice` | `shaolin.ucl` `characters "miao"` 的 `teach.recognize`（`require_family = "关外胡家"`、`allowed_skills = ["miaojia-jian","sword"]`、`first_meet_mark = "can_learn/huyizhi"`），由 `lib/kantele/sect_master.ex` `check_recognize_gates/4` 与 `recognize_allow/3` 承接 |
| `npc/miao.c:ask_book`, `npc/miao.c:ask_hujia_book` | LPC 仅有前向声明、全文无定义 → 死声明 |
| `npc/saodi-seng.c:my_move` | `shaolin.ucl` `characters "saodi_seng"` 的 `chat_actions = [ { kind = "saodi_my_move" } ]`，经 `lib/kantele/world/loader.ex` → `lib/kantele/character/actions/chat_action.ex` → `lib/kantele/world/chat_actions.ex` 派发至 `lib/kantele/world/chat_actions/shaolin.ex` `saodi_my_move/1`（`random(10) > 6` 上楼 / `< 4` 下楼，含 say + sigh） |
| `npc/xingzhe.c:random_move` | `shaolin.ucl` `characters "xingzhe"` 的 `chat_chance = 10` + `chat_actions = [ { kind = "xingzhe_random_move" } ]`，派发至 `lib/kantele/world/chat_actions/shaolin.ex` `xingzhe_random_move/1`（台词 + `hsroad2` 南 / `wdroad5` 北特例 + 其余按房间出口随机 `"npc/goto"`） |
| `npc/yu-zu.c:close_door` | `lib/kantele/world/shaolin_give_accept.ex` 的 `yuzu/5` + `DynamicExit.close_after/5`（10s 后广播关门并删 `south` 出口）；`:shaolin_yuzu` 规则见 `give_event.ex`、`shaolin.ucl` |

### 3. 物件行为

| LPC 源文件与函数 | EX 实现位置 / 归类 |
|---|---|
| `obj/jinchuang-yao.c:do_effect` | `shaolin.ucl` `items "jinchuang_yao"` 完整 `effect = { kind = "pill" full_vital = "qi" ... busy = 1 stack = true }` |
| `obj/tie-ling.c:dest` | `shaolin.ucl` `items "tie_ling"` `meta.despawn_after = 1800`（1800s 后自动消失，替代 LPC `call_out("dest", 1800)`） |
| `obj/yaodai.c:is_container` | `shaolin.ucl` `items "yaodai"` 容器语义（UCL 容器字段 + 通用 `get/put` 容器处理） |

## 二、133 个源文件的显式列名（v2 逐文件核对）

### 房间 / 迷宫 61 个

`andao2.c`、`bagua0.c`、`bagua1.c`、`bagua2.c`、`bagua3.c`、`bagua4.c`、`bagua5.c`、`bagua6.c`、`bagua7.c`、
`bamboo1.c`、`bamboo2.c`、`bamboo3.c`、`bamboo4.c`、`bamboo5.c`、`bamboo6.c`、`bamboo7.c`、`bamboo8.c`、`bamboo9.c`、`bamboo10.c`、`bamboo11.c`、`bamboo12.c`、`bamboo13.c`、`bamboo14.c`、
`beilin1.c`、`beilin2.c`、`beilin3.c`、`damodong.c`、`dxbdian.c`、`fanting.c`、`fanting1.c`、`fumoquan.c`、
`gulou.c`、`gulou7.c`、`hantan1.c`、`hantan2.c`、`houdian.c`、`jianyu.c`、`jiebei.c`、`kedian2.c`、`putiyuan.c`、
`shang_chufang.c`、`shang_lianwue.c`、`shang_lianwuw.c`、`shang_men.c`、`shijie11.c`、
`shulin9.c`、`shulin11.c`、`shulin13.c`、`smdian.c`、
`wuxing0.c`、`wuxing1.c`、`wuxing2.c`、`wuxing3.c`、`wuxing4.c`、
`zhonglou1.c`、`zhonglou7.c`、`zhushe.c`、`zoulang1.c`、`zoulang2.c`、`zoulang3.c`、`zoulang4.c`。

说明：`bamboo1.c`–`bamboo14.c`、`fanting.c`/`fanting1.c`、`fumoquan.c`、`gulou.c`、`houdian.c`、`jianyu.c`、`kedian2.c`、`shang_men.c`、`shijie11.c` 等纯 `create()` 房间由 `shaolin.ucl` 静态 `rooms` 定义承接；`bagua0.c`–`bagua7.c` 与 `wuxing0.c`–`wuxing4.c` 的动态拦阻分别由 `Trap.Bagua` / `Trap.Wuxing` 承接；其余房间见上表逐函数映射。

### NPC 14 个

`npc/chuanfu1.c`、`npc/chuanfu2.c`、`npc/da-shou.c`、`npc/datie-seng.c`、`npc/miao.c`、`npc/saodi-seng.c`、
`npc/seng-bing1.c`、`npc/seng-bing2.c`、`npc/seng-bing3.c`、`npc/xiao-er.c`、`npc/xiao-er2.c`、`npc/xiao-fan.c`、`npc/xingzhe.c`、`npc/yu-zu.c`。

说明：`seng-bing1.c`/`seng-bing2.c`/`seng-bing3.c`/`xiao-er.c`/`xiao-er2.c`/`xiao-fan.c` 无 UNHANDLED FUNCTION，由 `shaolin.ucl` `characters` + 通用 NPC 行为承接；`seng_bing3` 同时由 `zhonglou1/close_passage.ex` 动态刷出。

### 物件 58 个

`obj/allow-letter.c`、`obj/basi-shanyao.c`、`obj/beixin.c`、`obj/bocai-fentiao.c`、`obj/changbian.c`、`obj/changjian.c`、`obj/chanzhang.c`、`obj/cheng-cloth.c`、`obj/cloth.c`、`obj/damo-ling.c`、`obj/dao-cloth.c`、`obj/fake-gold.c`、`obj/fojing10.c`、`obj/fojing11.c`、`obj/fojing20.c`、`obj/fojing21.c`、`obj/food.c`、`obj/fumo-zhang.c`、`obj/furong-huagu.c`、`obj/guide.c`、`obj/heisuo.c`、`obj/hui-cloth.c`、`obj/hulu.c`、`obj/huwan.c`、`obj/huyao.c`、`obj/jiaxin-biji.c`、`obj/jiedao.c`、`obj/jinchuang-yao.c`、`obj/jingang-zhao.c`、`obj/liuli-qiezi.c`、`obj/mala-doufu.c`、`obj/map.c`、`obj/mizhi-tianou.c`、`obj/muchui.c`、`obj/mudao.c`、`obj/qimeigun.c`、`obj/qing-cloth.c`、`obj/qingshui-hulu.c`、`obj/sengxie.c`、`obj/shanhu-baicai.c`、`obj/shoutao.c`、`obj/soup.c`、`obj/suji.c`、`obj/suya.c`、`obj/test.c`、`obj/tie-ling.c`、`obj/tieshou.c`、`obj/toukui.c`、`obj/tuijianxin-1.c`、`obj/tuijianxin-2.c`、`obj/tuijianxin-3.c`、`obj/tuijianxin-4.c`、`obj/weibo.c`、`obj/xu-cloth.c`、`obj/xuan-cloth.c`、`obj/yaodai.c`、`obj/zhitao.c`、`obj/zhujian.c`。

说明：除 `jinchuang-yao.c`、`tie-ling.c`、`yaodai.c` 三项见上表外，其余 55 项均为纯 `create()` 静态物品（含/codex 衣物、丹药、兵器、经书、食物、信件、地图等），全部由 `shaolin.ucl` 的 `items` 定义 + 通用物品系统承接，无 UNHANDLED FUNCTION。

## 三、v2 新增/改动的模块与基础设施

- `lib/kantele/world/room_actions/shaolin/{support,spawn,tower_jump,init}.ex` 及 19 个房间动作模块。
- `lib/kantele/character/shaolin_callback_event.ex`（`"shaolin/callback"` 5 个分支）+ `lib/kantele/character/events.ex` 路由。
- `lib/kantele/world/shaolin_give_accept.ex`（船夫/狱卒收物延时回调）+ `lib/kantele/character/events/give_event.ex` + `lib/kantele/character/commands/give_command.ex`。
- `lib/kantele/world/npc_init/shaolin.ex`（`da-shou.c::beat_faint`）+ `lib/kantele/world/npc_init.ex` + `lib/kantele/character/npc_init_event.ex`。
- `lib/kantele/world/inquiry_handlers/shaolin_ask_qiao.ex` + `lib/kantele/world/inquiry_handlers.ex` + `lib/kantele/world/inquiry_handlers/give_item.ex`（`random_items` 权重池）。
- `lib/kantele/world/chat_actions.ex`、`lib/kantele/world/chat_actions/shaolin.ex` + `lib/kantele/character/actions/chat_action.ex` + `lib/kantele/world/loader.ex`（`chat_actions` / `ghost` 解析，与 `chats` 同池随机）。
- `lib/kantele/character.ex`：`NonPlayerMeta` 新增 `:chat_actions` / `:ghost`；`lib/kantele/character/events/combat_event.ex` `ghost?/1` 读取 `meta.ghost`。
- `data/world/shaolin.ucl`：`jinchuang_yao` 药效、`tie_ling` 1800s 消失、房间 `state`（`dxbdian`/`shang_chufang`/`zhushe`）、`chuanfu1/2` 收物 + `unconcious = "die"`、`yu_zu` 收物、`da_shou` `ghost = true`、`datie_seng` 问询/库存/定时重置、`miao` `family_reply` + `teach.recognize`、`saodi_seng`/`xingzhe` `chat_actions`。
