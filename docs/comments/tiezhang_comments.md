# tiezhang.comments.txt 迁移记录（#51，813 行）

`data/world/tiezhang.comments.txt` 共 813 行，约 60 个 LPC 源文件块（房间 18、NPC 4、物品 38），均已逐条核对。
本轮补齐/重写了 12 处实现：

1. **荒草路荆棘**（`hclu` / `hclu_2` / `hclu_3` / `hclu_4`）：`Trap.TiezhangThorns` + `trap.ex` 识别 `tiezhang_thorns(`；按方向扣 qi 50 并给行动者「双腿被荆棘刺破」文案，不拦移动。`Trap.dispatch/3` 增加 `direction` 过滤，避免同房多条同条件陷阱在一次移动中重复触发。
2. **广场守卫**（`guangchang`）：`Trap.TiezhangGuards.guangchang/3`，`northup` 且非铁掌帮、冯勇在场、无 `move_party/绝情谷--铁掌帮` 时拦阻（含 `RANK_D->query_respect` 敬称）。UCL `valid_leave` 改走 trap。
3. **山门守卫**（`shanmen`）：`Trap.TiezhangGuards.shanmen/3`，`northup` 且非铁掌帮、`combat_exp >= 10000`、黑衣帮众在场时拦阻。UCL `valid_leave` 改走 trap。
4. **密室瀑布冲出**（`mishi` `init`）：`RoomItemInit.on_enter/3` 对 `dodge <= 30` 的玩家扣 qi 50 伤害 + 50 伤、播报后移至 `tiezhang:hhyuan_3`，并给行动者与目标房旁观文案。
5. **假山跃瀑**（`hhyuan_3` `do_cross`）：`RoomActions.Tiezhang.Hhyuan3.Cross`，忠实保留原版 `init()` 注释掉 action 且 `arg != "瀑布" || arg != "pubu"` 恒真 → 恒返回「你要往哪儿穿？」。
6. **练功房插铁沙**（`lgfang` `do_cha`）：`RoomActions.Tiezhang.Lgfang.Cha`，完整门控链（living / arg=="huo" / busy / strike<30 / strike>100 / can_improve / qi<40），成功扣 qi 30、按 con*2 次提升 strike、随机 busy、广播 + 私有文案。
7. **拇指峰采气**（`mzfeng` `do_caiqi`）：`RoomActions.Tiezhang.Mzfeng.Caiqi`，完整门控链（living / arg=="song" / busy / force>100 / force<30 / can_improve / jing<40），成功扣 jing 30、按 div(con*2,3) 次提升 force、随机 busy、广播。
8. **石室嵌手印**（`shishi` `do_qian`）：`RoomActions.Tiezhang.Shishi.Qian`，arg=="shouyin"、tie-zhang<50 文案、`mishi_book == 1` 时递减房间 state 并发 `tiezhang:zhangpu`，否则「什么也没有」。
9. **坟场推碑**（`wmfeng` `do_move` / `close_passage`）：既有 `RoomActions.Tiezhang.Wmfeng.Move` 已覆盖（str>=30、force>=100、开 `enter`→`shijie_1`、10 秒自动合回）；`look_bei` 由 UCL `item_desc.bei` 静态覆盖。
10. **骸骨挪动**（`haigu` / `haigu_1`）：新增 `ItemActions.TiezhangHaigu`，`haigu` 按 `wumu_shanshui` temp 分支（已持书劝退 / 给 `wumu_yishu` 并 `destruct` / 毒气 `last_damage_from="中毒"` + `die`）；`haigu_1` 钢针 `unconcious` + 移至 `shanlu_6`。UCL 物品 `actions` 改为列表语法并注册 `do_move_haigu` / `do_move_haigu_1`。
11. **山水画 / 武穆遗书 / 鱼肠剑 / 铁掌掌谱**：重写 `TiezhangShanshuiJiao`（液体实例递减 + `wumu_shanshui` temp + 空容器/无容器文案）、`TiezhangWumuYishuDu`（`mark/+int` 幂等 + int+1）、`TiezhangYcjJian`（晕倒 + 移至 `shanlu_6`，剑留原地）、`TiezhangZhangpuDu`（pigging/busy/fighting/literate/jing/等级区间/neili 档位/combat_exp/随机旁观/jing-25/neili 扣减/int+10 次 improve）。
12. **骸骨容器初始化**（`haigu1` / `haigu2` `init`）：`RoomItemInit.ensure_tiezhang_haigu_init/1` 通用扫描房间内 `tiezhang:haigu1` / `tiezhang:haigu2` 实例，首次进入时分别装入 `clone_lib:parry_book` / `city:duanjian` 并置 `init=1`。
13. **明教弟子 init/moving**（`dizi` / `dizi1`）：`NpcInit` 增加两级警告（`warned` / `stay`，上限 3 / 10）、越界后 `call_out hiting_ob` 双向开战，再接 `moving_ob` 随机台词（原版 `moving_ob` 的 `ob = this_player()` 在 call_out 上下文恒为 0，故忠实保留为只说一句、不传送）。
14. **顾炎武 / 店小二**：`gu` 的 inquiries（含「上官剑南」`ask_jiannan` 发字帖、`ask_wumu` 武穆遗书、`ask_yishu` 遗书内容）、`teach.recognize` 学费档位（50/100/500/1000/5000 文）与 `xiaoer` 的 `greetings` / `goods` 均已由 UCL 静态配置 + 既有 NPC 系统覆盖。

其余块为物品 `create()` 的 `clonep()` 分支（属性静态数据由 UCL 等价覆盖）与 `look_*` 静态 `item_desc`，无缺口。`.comments.txt` 已清空（0 字节）。

## 块覆盖一览表

| # | LPC 源文件 | Zone | 原注释类型 | ex 实现位置 | 状态 |
|---|-----------|------|-----------|------------|------|
| 1 | `d/tiezhang/dezj.c` | tiezhang | valid_leave (`mayi zhanglao` + dir in) | `data/world/tiezhang.ucl` `rooms.dezj.valid_leave`（LpcCondition 可求解） | ✅ UCL 静态覆盖 |
| 2 | `d/tiezhang/guangchang.c` | tiezhang | valid_leave | `lib/kantele/world/trap/tiezhang_guards.ex` + `trap.ex` + UCL `guangchang.valid_leave` | ✅ 已注册 |
| 3 | `d/tiezhang/hclu-2.c` | tiezhang | valid_leave（荆棘） | `lib/kantele/world/trap/tiezhang_thorns.ex` + UCL `valid_leave` | ✅ 已注册 |
| 4 | `d/tiezhang/hclu-3.c` | tiezhang | valid_leave（荆棘） | 同上 | ✅ 已注册 |
| 5 | `d/tiezhang/hclu-4.c` | tiezhang | valid_leave（荆棘） | 同上 | ✅ 已注册 |
| 6 | `d/tiezhang/hclu.c` | tiezhang | valid_leave（荆棘） | 同上 | ✅ 已注册 |
| 7 | `d/tiezhang/hhyuan-3.c` | tiezhang | do_cross / look_pubu | `lib/kantele/world/room_actions/tiezhang/hhyuan_3/cross.ex`；`look_pubu` → UCL `item_desc.pubu` | ✅ 已注册 |
| 8 | `d/tiezhang/kedian.c` | tiezhang | valid_leave（rent_paid） | `data/world/tiezhang.ucl` `rooms.kedian.valid_leave`（LpcCondition 可求解） | ✅ UCL 静态覆盖 |
| 9 | `d/tiezhang/lgfang.c` | tiezhang | do_cha | `lib/kantele/world/room_actions/tiezhang/lgfang/cha.ex` + `room_action_handlers.ex` | ✅ 已注册 |
| 10 | `d/tiezhang/mishi.c` | tiezhang | do_open / init | `lib/kantele/world/room_actions/tiezhang/mishi/open.ex`；`init` → `lib/kantele/world/room_item_init.ex` `on_enter("tiezhang:mishi")` | ✅ 已注册 |
| 11 | `d/tiezhang/mzfeng.c` | tiezhang | do_caiqi | `lib/kantele/world/room_actions/tiezhang/mzfeng/caiqi.ex` + `room_action_handlers.ex` | ✅ 已注册 |
| 12 | `d/tiezhang/pingtai.c` | tiezhang | look_ditu | UCL `rooms.pingtai.item_desc.map` | ✅ UCL 静态覆盖 |
| 13 | `d/tiezhang/shanlu-7.c` | tiezhang | look_dazi | UCL `rooms.shanlu_7.item_desc.dazi` | ✅ UCL 静态覆盖 |
| 14 | `d/tiezhang/shanmen.c` | tiezhang | valid_leave / paizi mapping | `trap/tiezhang_guards.ex` + `trap.ex` + UCL `shanmen.valid_leave`；`item_desc.paizi` 已清理 ANSI 转义 | ✅ 已注册 |
| 15 | `d/tiezhang/shishi.c` | tiezhang | do_qian | `lib/kantele/world/room_actions/tiezhang/shishi/qian.ex` + `room_action_handlers.ex` | ✅ 已注册 |
| 16 | `d/tiezhang/wmfeng.c` | tiezhang | close_passage / do_move / look_bei | `lib/kantele/world/room_actions/tiezhang/wmfeng/move.ex` + `MoveStone`；`look_bei` → UCL `item_desc.bei` | ✅ 已注册 |
| 17 | `d/tiezhang/wztang.c` | tiezhang | look_bian | UCL `rooms.wztang.item_desc.bian` | ✅ UCL 静态覆盖 |
| 18 | `d/tiezhang/npc/dizi.c` | tiezhang | init / hiting_ob / moving_ob | `lib/kantele/world/npc_init.ex`（`dizi_init?` / `hiting_ob/2` / `moving_ob/2`） | ✅ 已注册（孤儿 NPC，未摆房） |
| 19 | `d/tiezhang/npc/dizi1.c` | tiezhang | init / hiting_ob / moving_ob | 同上（stay 上限 10，令 `shenhuo ling`） | ✅ 已注册（孤儿 NPC，未摆房） |
| 20 | `d/tiezhang/npc/gu.c` | tiezhang | recognize_apprentice / `ask_jiannan` / `ask_wumu` / `ask_yishu` | UCL `characters.gu`（`inquiries` + `teach.recognize.tuition_tiers`） | ✅ UCL 静态覆盖 |
| 21 | `d/tiezhang/npc/xiaoer.c` | tiezhang | greeting / init | UCL `characters.xiaoer`（`greetings` / `goods` / `init.add_actions`） | ✅ UCL 静态覆盖 |
| 22 | `d/tiezhang/npc/obj/black-cloth.c` | tiezhang | create 分支 | UCL `items.black_cloth` | ✅ UCL 静态覆盖 |
| 23 | `d/tiezhang/npc/obj/green-cloth.c` | tiezhang | create 分支 | UCL `items.green_cloth` | ✅ UCL 静态覆盖 |
| 24 | `d/tiezhang/npc/obj/hupi.c` | tiezhang | create 分支 | UCL `items.hupi` | ✅ UCL 静态覆盖 |
| 25 | `d/tiezhang/obj/axe.c` | tiezhang | create 分支 | UCL `items.axe` | ✅ UCL 静态覆盖 |
| 26 | `d/tiezhang/obj/changbian.c` | tiezhang | create 分支 | UCL `items.changbian` | ✅ UCL 静态覆盖 |
| 27 | `d/tiezhang/obj/fan.c` | tiezhang | create 分支 | UCL `items.fan` | ✅ UCL 静态覆盖 |
| 28 | `d/tiezhang/obj/gangdao.c` | tiezhang | create 分支 | UCL `items.gangdao` | ✅ UCL 静态覆盖 |
| 29 | `d/tiezhang/obj/gangjian.c` | tiezhang | create 分支 | UCL `items.gangjian` | ✅ UCL 静态覆盖 |
| 30 | `d/tiezhang/obj/gangzhang.c` | tiezhang | create 分支 | UCL `items.gangzhang` | ✅ UCL 静态覆盖 |
| 31 | `d/tiezhang/obj/haigu-1.c` | tiezhang | do_move / create | `lib/kantele/world/item_actions/tiezhang_haigu.ex` + `item_action_handlers.ex` + UCL `items.haigu_1.actions` | ✅ 已注册 |
| 32 | `d/tiezhang/obj/haigu.c` | tiezhang | do_move / create | 同上（`items.haigu.actions`） | ✅ 已注册 |
| 33 | `d/tiezhang/obj/haigu1.c` | tiezhang | init / create | `lib/kantele/world/room_item_init.ex` `ensure_tiezhang_haigu_init/1` | ✅ 已注册 |
| 34 | `d/tiezhang/obj/haigu2.c` | tiezhang | init / create | 同上 | ✅ 已注册 |
| 35 | `d/tiezhang/obj/hsnr.c` | tiezhang | create 分支 | UCL `items.hsnr` | ✅ UCL 静态覆盖 |
| 36 | `d/tiezhang/obj/qingshui-hulu.c` | tiezhang | create 分支 | UCL `items.qingshui_hulu`（`meta.liquid`） | ✅ UCL 静态覆盖 |
| 37 | `d/tiezhang/obj/ruzhu.c` | tiezhang | create 分支 | UCL `items.ruzhu` | ✅ UCL 静态覆盖 |
| 38 | `d/tiezhang/obj/shanshui.c` | tiezhang | do_jiao / create | `lib/kantele/world/item_actions/tiezhang_shanshui_jiao.ex` + `item_action_handlers.ex` + UCL `items.shanshui.actions` | ✅ 已注册 |
| 39 | `d/tiezhang/obj/wumu-yishu.c` | tiezhang | do_du / create | `lib/kantele/world/item_actions/tiezhang_wumu_yishu_du.ex` + `item_action_handlers.ex` + UCL `items.wumu_yishu.actions` | ✅ 已注册 |
| 40 | `d/tiezhang/obj/ycj.c` | tiezhang | do_jian / create | `lib/kantele/world/item_actions/tiezhang_ycj_jian.ex` + `item_action_handlers.ex` + UCL `items.ycj.actions` | ✅ 已注册 |
| 41 | `d/tiezhang/obj/zhangpu.c` | tiezhang | do_du / create | `lib/kantele/world/item_actions/tiezhang_zhangpu_du.ex` + `item_action_handlers.ex` + UCL `items.zhangpu.actions` | ✅ 已注册 |
| 42 | `d/tiezhang/obj/zitie.c` | tiezhang | create / setup | UCL `items.zitie` | ✅ UCL 静态覆盖 |

> 说明：上表按 LPC 源文件聚合，共 42 个源文件块（注释文件里的空行分段不计）。

## 已实现的 engine 代码

| 文件 | 模块 | 作用 |
|------|------|------|
| `lib/kantele/world/trap/tiezhang_thorns.ex` | `Kantele.World.Trap.TiezhangThorns` | 荒草路四房荆棘：扣 qi 50 + 行动者文案，不拦移动 |
| `lib/kantele/world/trap/tiezhang_guards.ex` | `Kantele.World.Trap.TiezhangGuards` | 广场冯勇门禁、山门黑衣帮众门禁 |
| `lib/kantele/world/trap.ex` | `Kantele.World.Trap` | 识别 `tiezhang_*` 条件并路由；`dispatch/3` 按 `valid_leave.direction` 过滤 |
| `lib/kantele/world/room_item_init.ex` | `Kantele.World.RoomItemInit` | 密室 `dodge <= 30` 瀑布冲出；`haigu1`/`haigu2` 容器首次装填 |
| `lib/kantele/world/item_actions/tiezhang_haigu.ex` | `Kantele.World.ItemActions.TiezhangHaigu` | `haigu` 挪动三态、`haigu_1` 钢针晕倒移送 |
| `lib/kantele/world/item_actions/tiezhang_shanshui_jiao.ex` | `Kantele.World.ItemActions.TiezhangShanshuiJiao` | 山水画倒水显字（液体实例递减） |
| `lib/kantele/world/item_actions/tiezhang_wumu_yishu_du.ex` | `Kantele.World.ItemActions.TiezhangWumuYishuDu` | 武穆遗书研读（int+1，`mark/+int` 幂等） |
| `lib/kantele/world/item_actions/tiezhang_ycj_jian.ex` | `Kantele.World.ItemActions.TiezhangYcjJian` | 鱼肠剑拾取触发钢针晕倒并移送 `shanlu_6` |
| `lib/kantele/world/item_actions/tiezhang_zhangpu_du.ex` | `Kantele.World.ItemActions.TiezhangZhangpuDu` | 铁掌掌谱研读完整门控与技能提升 |
| `lib/kantele/world/item_action_handlers.ex` | `Kantele.World.ItemActionHandlers` | 注册 6 个物品 handler |
| `lib/kantele/world/room_actions/tiezhang/lgfang/cha.ex` | `Kantele.World.RoomActions.Tiezhang.Lgfang.Cha` | 练功房插铁沙练掌 |
| `lib/kantele/world/room_actions/tiezhang/mzfeng/caiqi.ex` | `Kantele.World.RoomActions.Tiezhang.Mzfeng.Caiqi` | 拇指峰采气练内功 |
| `lib/kantele/world/room_actions/tiezhang/shishi/qian.ex` | `Kantele.World.RoomActions.Tiezhang.Shishi.Qian` | 石室嵌手印取掌谱 |
| `lib/kantele/world/room_actions/tiezhang/hhyuan_3/cross.ex` | `Kantele.World.RoomActions.Tiezhang.Hhyuan3.Cross` | 假山穿瀑（忠实保留恒失败） |
| `lib/kantele/world/room_actions/helpers.ex` | `Kantele.World.RoomActions.Helpers` | `current/1` 公开、`broadcast_except/3` 补充 |
| `lib/kantele/world/npc_init.ex` | `Kantele.World.NpcInit` | `dizi`/`dizi1` 警告、开战、`moving_ob` 台词 |
| `data/world/tiezhang.ucl` | — | 物品 `actions` 列表化、`guangchang`/`shanmen` valid_leave、`haigu`/`haigu_1` actions、`paizi` 清理 |

## 已知差异与说明

1. **dizi / dizi1 为孤儿定义**：LPC 原版把明教光明顶守卫复制到 `d/tiezhang/npc/`，但全库没有任何房间摆放它们；`moving_ob` 中 `ob = this_player()` 在 call_out 上下文取到 0，`!living(ob)` 恒真。ex 忠实实现（只说一句随机台词，不传送到不存在的 `/u/qingyun/mingjiao/jianyu`）。
2. **guangchang 冯勇**：`feng yong` 在 LPC 全库没有 NPC 定义，因此广场门禁实际恒不触发；trap 仍按原条件完整实现（name/aliases 在场匹配）。
3. **hclu 荆棘**：`TiezhangThorns.evaluate/3` 返回 `{:allow, effects}`，伤害由角色进程 `TrapEvent` 落地；`Trap.dispatch/3` 新增方向过滤，保证一次移动只触发对应方向的那一条。
4. **hhyuan_3 do_cross**：原版 `init()` 中 `add_action` 被注释且 `arg != "瀑布" || arg != "pubu"` 恒真，故穿瀑在 LPC 中不可达；ex 保留「你要往哪儿穿？」。
5. **mishi do_open / wmfeng do_move / lgfang 等**：`notify_fail` 在 ex 中直接 `render_to_player`（与既有房间 handler 一致）；`start_busy(random(2))` 传 0 时按 `Combat.start_busy/2` 约定不设忙。
6. **物品 create() 的 clonep() 分支**：均为静态属性/默认值，由 UCL `items` 字段等价覆盖；`look_*` 类 `item_desc` 为静态文本，由 UCL `item_desc` 覆盖（转换器已折叠换行）。
7. **zhangpu 第二处 `if (!id(arg))`**：位于 busy/fighting 之后，但函数开头已有 `if (!id(arg)) return 0;`，该分支为死代码；ex 入口即按 `Item.matches?/2` 判定，未单独实现死分支。
8. **dezj / kedian valid_leave**：条件仅含 `present`/`query_temp`/`dir`，由 `LpcCondition` 在 `enforce_exit_vetoes` 开关开启时生效（全局默认关闭，与既有房间一致）。

## 验收

- `mix compile` 退出码 0（无新增警告；预有警告在未动文件）
- `python scripts/validate_ucl.py data/world/tiezhang.ucl` → ✅ All checks passed
- `data/world/tiezhang.comments.txt` 已清空（0 字节）
- 新增/重写 engine 模块 11 个，注册物品 handler 6 个、房间 handler 4 个、trap 3 个
- 回归测试：`test/kantele/world/tiezhang_comments_test.exs`
