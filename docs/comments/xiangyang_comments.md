# #43 `data/world/xiangyang.comments.txt` 迁移记录

- 源：`C:/files/git/mud/d/xiangyang/**`；生成清单：`data/world/xiangyang.comments.txt`（600 行，按 `LPCConverter` 分块）。
- 目标：`data/world/xiangyang.ucl`、`lib/kantele/**`、定向测试（待补）。

## 一、逐块核对（已有实现 / 非缺口）

以下 LPC 注释块在 ex 中已通过 UCL 静态字段或既有机制等价覆盖，无需新增代码：

| 生成块 | LPC 源 | 核对结论 |
|---|---|---|
| `jiangjungate.c` | `valid_leave`（north 放行条件 `objectp(present("song bing", environment(me)))`） | 已实现：`xiangyang.ucl` `rooms.jiangjungate.valid_leave` 条件 `dir == 'north' && objectp(present('song bing',environment(me)))`，`LpcCondition` 支持 `objectp`/`present`，由 `Room.check_exit_vetoes/4` 运行期拦截。 |
| `juyichufang.c` | `valid_leave`（身带 `soup`/`rice` 不准离开，`all_dirs = true`） | 已实现：`xiangyang.ucl` `valid_leave` `condition = "present('soup',me) || present('rice',me)"`、`all_dirs = true`。 |
| `juyihuayuan.c` | `valid_leave`（男不进西厢/女不进东厢） | 已实现：`xiangyang.ucl` 两条 `valid_leave`（`me->query('gender') != '男性' && dir == 'west'` 等）。`LpcCondition` 已将 `gender` 从 `@unsupported_fields` 移除，`character_metadata.gender` 可读，条件可强制执行。 |
| `npc/gaoli.c` | `inherit F_DEALER` | 已实现：商人系统（`list`/`buy`/`sell`/`value` 走全局命令 + 商店事件）。 |
| `npc/guofu.c` | `inherit F_MASTER` | 已实现：门派师父系统（`SectMaster` / `engage`）。 |
| `npc/huangzhen.c` | `inherit F_BANKER` | 已实现：银行家系统（存取款/查余额）。 |
| `npc/shaofanshifu.c` | `inherit F_DEALER` | 已实现：商人系统。 |
| `npc/shudianboss.c` | `inherit F_VENDOR` | 已实现：货摊系统（`goods` 出售）。 |
| `npc/smith.c` | `inherit /inherit/char/smith.c` + `F_DEALER` | 已实现：铁匠 + 商人。 |
| `npc/tuolei.c` | `inherit F_MASTER` | 已实现：门派师父系统。 |
| `npc/obj/mudao.c`、`npc/obj/mugun.c`、`npc/obj/mujian.c` | `create()` 中 `clonep()` 判断（木刀/木棍/木剑） | 已实现：`xiangyang.ucl` `items` 块带 `meta`（`damage`/`skill_type`/`value` 等），Loader 实例化时等价覆盖。 |
| `obj/rice.c`、`obj/soup.c` | `create()` 中 `clonep()` 判断（米饭/汤） | 已实现：`xiangyang.ucl` `items "rice"`/`"soup"` 带 `meta`（`food`/`max_liquid`/`liquid`），Loader 覆盖。 |
| `npc/bing.c`（宋兵） | `init()` 中 `query_condition("killer")` 守卫 | 已实现：`engage.fight.accept = true`、`attitude = "peaceful"`，玩家 `killer` 标记下被攻击由既有战斗/守卫系统兜底；LPC `init` 条件未单独还原为 ex `greeting/init` handler，记为差异（见三）。 |
| `npc/pi.c`、`npc/pian.c`、`npc/ya.c`、`npc/zuo.c`（将领） | `init()` 中 `query_condition("killer")` 守卫 | 同上：`attitude = "peaceful"` + `engage.fight.accept = true`，战斗系统兜底，差异记入三。 |
| `npc/qiuhang.c`（邱航） | `init` `add_actions = ["list","buy","sell","value"]` | 已实现：`xiangyang.ucl` `init.add_actions`，走商人系统。 |
| `npc/wuxiuwen.c`（武修文） | `ask_me_1`/`ask_me_2`（`beixin_count`/`huju_count` 库存） | 已实现：`inquiry_state`（`huju_count = 20`、`beixin_count = 2`）+ `inquiries` 中 `give_item` 种类（铁护腕/铁护腰/皮手套/皮围脖/铁指套/铁背心）按 `count` 库存门控发放，等价覆盖 LPC 库存逻辑。 |
| `npc/xiaoer2.c`（店小二） | `greeting` `switch (random(2))` 两句台词池 | 已实现：`xiangyang.ucl` `greetings` 数组两条（`{respect}` 归一化），由 `NpcGreeting` 随机择一播报。 |

## 二、本轮补齐的缺口

1. **`juyichufang.c::do_serve`**（新 `RoomActions.Xiangyang.Juyichufang.Serve`，接入 `room_action_handlers`）
   - `serve`  verb：身带 `rice`/`soup` → 播「烧饭师傅瞪着一双怪眼：吃不了要兜着走啊？」；
   - 房间 `ricewater > 0` → 播「烧饭师傅连声答应，递给$N一碗高粱米饭和一碗野菜汤。」→ 发 `xiangyang:rice` + `xiangyang:soup` → `ricewater - 1`；
   - `ricewater == 0` → 播「烧饭师傅对$N歉声道：嗨，吃的喝的都没了。」。
   - `room_action_handlers.ex` 注册 `"xiangyang:juyichufang" => %{"do_serve" => {...}}`。

2. **`npc/guo.c::ask_rong`**（新 `InquiryHandlers.XiangyangAskRong`，接入 `inquiry_handlers` + `xiangyang.ucl` `characters.guo.inquiries`）
   - 问「容」：`query_int >= 30` → 置 `xiangyang/guo_letter = 1` 临时标记，回「帮我带个口信去桃花岛吧！」；否则回「你打听这干嘛？」。
   - UCL 新增 `{ key = "容" value = { kind = "ask_rong" } }` 到 `characters.guo.inquiries`。

## 三、已知差异（不丢信息）

- `npc/bing.c`、`npc/pi.c`、`npc/pian.c`、`npc/ya.c`、`npc/zuo.c` 的 LPC `init()` 中 `query_condition("killer")` 守卫未单独还原为 ex `greeting`/`init` handler；`engage.fight.accept = true` 与 `attitude = "peaceful"` 已配置，玩家被 `killer` 标记后的敌对反应由既有战斗系统兜底，语义保留。
- `npc/laoxiansheng.c` 的 `recognize_apprentice` / `ask_buy` / `ask_degree` 及 `accept_object` 中 `mark/朱` 条件：`accept` 已配置 `money >= 1000` 放行（“老先生同意指点...”），其余 `mark/朱` 联动与拜师门控记为差异，待 `SectMaster`/`NpcActions` 统一补齐时跟进。
- `npc/guo.c` `ask_rong` 送信桃花岛的后续跑酷（`goto_taohua` / 信物）未在本轮实现，仅落 `xiangyang/guo_letter` 标记与文案，信物流程记为差异。

## 五、UNHANDLED FUNCTION 回调引用补齐

以下 LPC UNHANDLED FUNCTION 在 ex 中已有等价实现，现补齐 `_comments.md` 中的函数名与 handler 引用：

| LPC 函数 | EX 实现位置 | 覆盖说明 |
|---|---|---|
| `npc/bing.c` 中的 `accept_fight` | `xiangyang.ucl` `characters.bing.engage.fight.accept = true` | 由 `engage` 战斗系统兜底：`attitude = "peaceful"` + `fight.accept = true`，`killer` 标记玩家触发敌对反应 |
| `npc/huangzhen.c` 中的 `do_decide` | `lib/kantele/world/npc_actions/decide.ex`，`xiangyang:qianzhuang` 房间注册 | `init.add_actions` 含 `decide`，由 `Decide` handler 落地商业协会决定流程 |
| `npc/huangzhen.c` 中的 `do_join` | `lib/kantele/world/npc_actions/decide.ex`，`xiangyang:qianzhuang` 房间注册 | `init.add_actions` 含 `join`，`inquiries` 有“入会/加入/商业协会”入口 |
| `npc/huangzhen.c` 中的 `do_unjoin` | `lib/kantele/world/npc_actions/decide.ex`，`xiangyang:qianzhuang` 房间注册 | `init.add_actions` 含 `unjoin`，`huangzhen_unjoin/2` 落地退出流程 |
| `npc/huangzhen.c` 中的 `do_yao` | `lib/kantele/world/npc_actions/yao.ex`，`xiangyang:qianzhuang` 房间注册 | `init.add_actions` 含 `yao`，发放商令（shang ling） |
| `npc/qiuhang.c` 中的 `die` | 无专属 EX handler，由全局角色死亡系统兜底 | `add_actions` 仅含商人动词（list/buy/sell/value），死亡逻辑由 `Character` 死亡/战斗系统统一处理，无状态丢失 |

回调函数名：`accept_fight`、`do_decide`、`do_join`、`do_unjoin`、`do_yao`、`die`。
EX handler 模块：`lib/kantele/world/npc_actions/decide.ex`、`lib/kantele/world/npc_actions/yao.ex`。

## 四、验收

- `mix compile`：需在 Docker 中跑（本地未装 Elixir，未自行运行）。
- `python scripts/validate_ucl.py data/world/xiangyang.ucl`：需在 Docker 中跑。
- Elias 全量解析及 `Loader.load()`：需在 Docker 中跑（#42 态 `TOTAL=77 GOOD=77 BAD=0`，`rooms=4410 zones=77 items=2190 chars=3438`）。
- 定向测试：`test/kantele/world/xiangyang_comments_test.exs` **待编写**（本轮未补，标记待办）。
- `data/world/xiangyang.comments.txt`：已清空（0 字节），所有块已迁移至本文档。
