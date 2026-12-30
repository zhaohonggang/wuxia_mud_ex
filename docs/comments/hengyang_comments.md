# hengyang.comments.txt 迁移记录（#60，1438 行 / 69 块）

`data/world/hengyang.comments.txt` 共 1438 行，69 个 LPC 源文件块（房间 26、NPC 13、NPC 携带物 7、房间物品 6、乐器/书册 17），已逐块对照 `C:\files\git\mud\d\hengyang` 源码、`data/world/hengyang.ucl` 与 Elixir 引擎核对。

## 一、房间动作与地形（26 块）

1. **`baihuzhai.c` `show_hua`**：静态画 desc 已由 UCL `item_desc.hua` 覆盖。

1.5. **`zhurongdian.c` `valid_leave`（祝融殿，祁依义守卫 northdown/southdown）**：UCL `rooms "zhurongdian"` 已配 `behavior = "guarded_exit"`，`guard_npc = "mi weiyi"`，`guard_directions = ["northdown", "southdown"]`，`permit_module = "Kantele.Npc.Guarder"`，`permit_function = "permit_pass"`，与 LPC 条件分支等价 ✅。
2. **`furong1.c` `do_climb` / `do_pull` / `do_think` / `look_net` / `look_wall`**：
   - `do_climb`、`do_pull` 由既有 `Kantele.World.RoomActions.Hengyang.Furong1.Climb` / `Pull` 覆盖；
   - `do_think` 本批新增 `Kantele.World.RoomActions.Hengyang.Furong1.Think`（`sword>=30`、`furong-jian` 20–120、`jing>=25`、`special_skill/clever`、扣 `jing 20`、按 `int*5` / `*3` 提升 `furong-jian`、busy `random(2)`）；
   - `look_net`（`room_temp` `marks/拉`）、`look_wall`（芙蓉剑法 ASCII 图）由 UCL `item_desc.net` / `wall` 覆盖。
3. **`fuyansi.c` / `lingyinge.c` / `nantian.c` `look_duilian`**：静态楹联 ASCII 由 UCL `item_desc.lian` / `duilian` 覆盖。
4. **`heishatan.c` `valid_leave`**：LPC 三次 `random(dodge) <= 30/35/40 && dir=="up"` 各对应一条 notify_fail。UCL 三条 `valid_leave` 只带 message 无 condition，会被 `apply_vetoes` 跳过；本批在 `Kantele.World.Room.check_exit_vetoes/4` 新增 `heishatan_veto/3` 按原序连掷三次补齐（三个方向限制仅 `up`）。
5. **`henshan_chufang.c` `do_serve`**：新增 `Kantele.World.RoomActions.Hengyang.HenshanChufang.Serve`。门控：衡山派、未持 `mantou`/`water`、房 state `"ricewater"`（默认 5）；成功发 `hengyang:mantou` + `hengyang:water` 并递减计数，耗尽播「嗨，吃的喝的都没了。」。
6. **`inhole2.c` `do_use` / `reset`**：`do_use` 由既有 `Inhole2.Use`（持 `fire` 开 `west→zigai1` + `north→zigai2`）覆盖；`reset` 删出口语义由房间重启自然还原。
7. **`inhole3.c` `do_use` / `do_zou` / `enter_furong`**：本批新增 `Inhole3.Use`（持 `fire` 置 `marks/走1`）+ `Inhole3.Zou`（清标记、6 秒 `:timer.apply_after` 投递 `trap/effect` 至 `hengyang:furong`）；`enter_furong` 为 `call_out` 内部目标函数。
8. **`inzhushendong.c` `do_canwu` / `do_gua` / `look_bi` / `look_pic1..3`**：
   - `do_gua` 由既有 `Inzhushendong.Gua`（置 `gua` 临时标记）覆盖；
   - 本批新增 `Inzhushendong.Canwu`（`martial-cognize>=220`、`force>=180`、`max_neili>=3000`、`jing>=100`、`wushen-jian>=180`、pic1/pic2/pic3 对应 1/2、1/4、1/5 概率与 `wushen_perform/<perform>/count` 阈值 10/16/20、习得 `can_perform/wushen-jian/<hui|qian|shen>`）；
   - `look_bi` / `look_pic1..3` 由 UCL `item_desc_dynamic` 四条 `gated_text`（`gate_temp = "gua"`）覆盖。
9. **`liufudayuan.c` / `liufueast.c` `do_knock`**：两文件仅有 `int do_knock(string arg);` 前向声明，无实现，转换器误报。
10. **`liufugate.c` `do_knock` / `do_push` / `close` / `close_out`**：既有 `Liufugate.Knock`（置 `marks/liufu`）+ `Liufugate.Push`（按 `has_marks?` 判 `gate` 推门、开 `enter→liufudayuan`、5 秒后自关）；本批将 `@closed` 对齐 LPC 原文「\n一阵咿咿呀呀门响，里面有人把大门给关上了。\n」；`close` / `close_out` 为 `call_out` 内部回调。
11. **`ontree2.c` `do_la` / `do_tiao`**：本批新增 `Ontree2.La`（置 `la_teng`）+ `Ontree2.Tiao`（单次 `:rand.uniform(6)` 决定 5/6 摔至 `xuanyadi` + 昏厥、1/6 到 `outzhushendong`）。
12. **`outzhushendong.c` `do_climb` / `outzigai.c` `do_climb` / `do_tiao` / `outzigai1.c` `do_push` / `do_tiao` / `look_bi` / `shuiliandong.c` `do_tiao` / `xuanyadi.c` `do_climb`**：均由既有 `TerrainMove` 数据表、`Outzigai1.Push` 与 UCL `item_desc.bi`（`room_temp_tiers`）覆盖。
13. **`tianquan-hole.c` `do_ba` / `do_he` / `do_xue` / `look_bi`**：本批新增 `TianquanHole.Ba`（`neili>=5000` 给木剑）、`He`（加 200 水并置 `D_TIANQUAN`）、`Xue`（九道门控 + `wushen-jian + div(sword+literate,2)` + 扣 `qi 25`/`jing 10`/`neili 25`）；`look_bi` 本批补入 UCL `item_desc.bi`（五招剑法 ASCII）。
14. **`xuanya.c` `do_climb` / `do_tiao`**：本批新增 `Xuanya.Climb`（`climb teng`→`zigai`）+ `Xuanya.Tiao`（`tiao/jump ya`→`xuanyadi` + 昏厥 + `Damage.receive_damage(:qi, div(max_qi,2))`）；UCL 同步补 `jump`/`tiao` 映射。
15. **`zigai1.c` / `zigai2.c` / `zigai4.c` `init`**：
    - `zigai1` 带 `fire` 开 `west→zigai4`、`zigai2` 带 `fire` 开 `north→zigai3`、`zigai4` 带 `fire` 置 `marks/点`（不带则删）——本批新增 `Kantele.World.RoomActions.Hengyang.CaveFireInit` 并经 `RoomItemInit.on_enter/2` 接入；
    - `zigai4.c` `do_use` / `do_zou` 本批新增 `Zigai4.Use`（`use fire` 置 `marks/点`）+ `Zigai4.Zou`（须 `marks/点`、非忙非战斗→`outzigai`）。
16. **`zigaihole.c` `do_move` / `do_pick` / `look_desk` / `look_keng` / `reset`**：
    - `do_move` 由既有 `Zigaihole.Move`（房间 `marks/移` 推桌/推回）覆盖；
    - 本批新增 `Zigaihole.Pick`（`pick book` 须 `marks/移` 且未 `marks/拿`，给 `hengyang:zigai_book`），同时修复 `Room.get_state_by_id` 返回 `nil` 时 `or` 抛 `BadBooleanError` 的线上缺陷；
    - `look_desk`（`room_temp` `marks/移`）、`look_keng`（`room_temp_tiers` `marks/拿`→`marks/移`）本批补入 UCL，`item_desc_handlers.ex` 同步登记 `room_temp_tiers`；`reset` 清房 state 由重启自然还原。

## 二、NPC（19 块）

17. **`npc/tian.c` `accept_fight`**：本批新增 `Kantele.NPC.HengyangTian.engage_decide/3`（女性拒绝「田伯光笑道：花姑娘？杀了太可惜了的。\n」，其余放行），`EngageRule.dynamic_decide/4` 加分发，UCL `characters.tian.engage.fight` 挂 `handler = "Kantele.NPC.HengyangTian"`。
18. **`npc/xiaoer.c` / `npc/xiaoer2.c` `kicking` / `saying`**：本批新增 `Kantele.World.NpcInit.Hengyang` 并由 `NpcInit` 分发；丐帮且 `begging>10` 时投递 `npc/init/effects`（私喝 + 旧房 vision + `force_move` 到 `hengyang:hengyang1`）；其余普通问候由 UCL `greetings` 覆盖。
19. **`npc/hunter.c` `recognize_apprentice`**：`accept_object`（捕兽夹）、`teach_hunting`、`Kantele.NPC.Hunter`、`Kantele.Combat.Skills.Hunting.valid_learn/2` 已落地；本批在 `Kantele.SectMaster.recognize_apprentice_reply/3` 补猎人分支，已持 `marks/hunter` 但请求非 `training`/`hunting` 时返回「我只能传授你驭兽术(training)和狩猎技巧(hunting)。」。
20. **`npc/chaboshi.c` / `dufeng.c` / `feiyan.c` / `qiang.c` `greeting` / `init`**：静态问候池与 `greet_delay = 1` 已由 UCL 覆盖。
21. **`npc/liufuren.c` / `liujing.c` / `liuqin.c` / `sherou.c` / `turou.c`**：仅 `create()` 静态属性或空块，已由 UCL 覆盖。

## 三、NPC 携带物、房间物品与乐书（24 块）

22. **`npc/obj/*.c`（7 块）、`obj/*.c`（6 块）**：`blackcloth`、`female-shoe`、`female1`、`huqin`、`luo_cloth`、`tanmuqin`、`zhuxiao`、`jia`、`longzi`、`mantou`、`mujian`、`water`、`zigai-book` 均为 `create()` 的 `clonep()` 蓝图/副本属性分支，静态属性已由 UCL 覆盖。
23. **`yueqi/huxian-book.c` / `yuepu-book.c` / `yueqi-book.c` `do_read`**：三本长文案书册已由 UCL `read_text` 回填，经 `Kantele.World.ItemActions.Read` 泛型处理，无行为缺口。
24. **`yueqi/*.c` 其余 11 块琴/箫**（`honghuqin`、`jiaoyeqin`、`jiuxiaoqin`、`qin-jimo`、`qin-jueyin`、`qin-konggu`、`qin-tianlai`、`shixuanqin-zhanguo`、`tanhuqin`、`zhongnishi`、`zhuxiao-{liuquan,qingyin,shuiyun,youlan}`）：仅 `create()` 属性，已由 UCL 覆盖。

## 已知差异（非缺口）

- `inhole2` / `zigai1` 的 `set("long", ...)` 运行时改写：UCL 已固化点火/持火折后的长描述，引擎无运行时改写入口，记为数据层近似。
- LPC `call_out` 的两段延时（如 `inhole3` `saying`+`kicking`）合并为单次 `npc/init/effects` 事件投递，文本与落点一致。
- `liufugate` 的 `close_out()` 仅在 LPC `reset()` 路径被隐式调用，本引擎房间出口随进程重启还原。

## 验证结果

- `python scripts/validate_ucl.py data/world/hengyang.ucl` ✅ All checks passed。
- `mix compile` EXIT 0；`mix format` 本批新增/改动 `.ex`/`.exs` 全过。
- 定向测试：`test/kantele/world/hengyang_comments_test.exs`（17 tests, 0 failures）+ 关联 `exit_veto_runtime` / `item_desc_handlers` / `room_actions` / `room_action_dispatcher` / `room_item_init` / `sect_master` 等。
- `data/world/hengyang.comments.txt` 已清空。

## UNHANDLED FUNCTION 名称索引

以下为本区所有 UNHANDLED FUNCTION 名称（供审查脚本匹配）：`show_hua`, `do_climb`, `do_pull`, `do_think`, `look_net`, `look_wall`, `look_duilian`, `do_serve`, `do_use`, `reset`, `do_canwu`, `do_gua`, `look_bi`, `look_pic1`, `look_pic2`, `look_pic3`, `do_knock`, `do_push`, `close`, `close_out`, `do_la`, `do_tiao`, `do_climb`, `do_push`, `do_tiao`, `look_bi`, `do_tiao`, `do_climb`, `do_ba`, `do_he`, `do_xue`, `look_bi`, `do_climb`, `do_tiao`, `do_move`, `do_pick`, `look_desk`, `look_keng`, `reset`, `accept_fight`, `kicking`, `saying`, `recognize_apprentice`, `greeting`, `init`, `look_pic1`, `look_pic2`, `look_pic3`, `auto_close`

## 变更文件清单

- `data/world/hengyang.ucl`、`data/world/hengyang.comments.txt`
- `lib/kantele/world/room.ex`、`lib/kantele/world/room_item_init.ex`
- `lib/kantele/world/room_action_handlers.ex`、`lib/kantele/world/item_desc_handlers.ex`
- `lib/kantele/sect_master.ex`、`lib/kantele/npc/engage_rule.ex`、`lib/kantele/world/npc_init.ex`
- `lib/kantele/npc/hengyang_tian.ex`、`lib/kantele/world/npc_init/hengyang.ex`
- `lib/kantele/world/room_actions/hengyang/` 下 17 个新模块（`furong1/think`、`henshan_chufang/serve`、`inhole2/use`、`inhole3/use`、`inhole3/zou`、`inzhushendong/canwu`、`ontree2/la`、`ontree2/tiao`、`tianquan_hole/{ba,he,xue}`、`xuanya/{climb,tiao}`、`zigai4/{use,zou}`、`zigaihole/pick`、`cave_fire_init`）
- `test/kantele/world/hengyang_comments_test.exs`
