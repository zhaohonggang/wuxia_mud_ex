# gaibang 区 .comments.txt 迁移记录

来源文件：`data/world/gaibang.comments.txt`
Zone：`gaibang`

迁移说明：该文件共 10 个 LPC 源文件块（inhole.c、midao.c、mishi.c、undertre.c、npc/1dai.c 及 5 个 npc/obj 文件）。其中 `inhole valid_leave()` 黎生守卫、`1dai.c` 1/3 携带竹棒、`mishi do_think()` 参悟杖法、`undertre do_goto()`/`arrival()`/`look_map()` 15 城密道、`po-bu.c long()` 动态破布描述为本次补齐或确认的缺口；`midao.c` 临时密道副本与 5 个 obj 的 `create()/clonep()` 分支由 ex 原型实例化机制等价覆盖。注释已从 `.comments.txt` 移除并迁移至此。

---

## 块 1：d/gaibang/inhole.c（valid_leave() — 黎生守卫下出口）

- **LPC 源文件**：`C:/files/git/mud/d/gaibang/inhole.c`
- **原注释内容**：`valid_leave(me, dir)`：`if (dir != "down" || ! objectp(guard = present("li sheng", this_object()))) return ::valid_leave(me, dir); return guard->permit_pass(me, dir);`
- **ex 实现位置**（本次新补齐）：
  - `data/world/gaibang.ucl:46-52`：`rooms "inhole"` 增 `behavior = "guarded_exit"`、`behavior_config = { guard_npc = "li sheng", guard_directions = ["down"], permit_module = "Kantele.Npc.Guarder", permit_function = "permit_pass" }` ✅
  - `data/world/clone_lib.ucl:20201-20208`：`characters "gaibang_li"`（黎生，别名 `li sheng`）增 `meta.guarder = { family = "丐帮", msgs = {} }` ✅
  - `data/world/gaibang.ucl:62-68`：`room_characters "inhole"` 已包含 `{ id = characters.gaibang_li.id }` ✅
  - `lib/kantele/world/room.ex:1189-1280`：`check_guarders_by_direction/4` + `check_guarders_for_dir/4` 按方向盘查并调用 `Kantele.Npc.Guarder.permit_pass/1` ✅
- **判定**：与 LPC 逐条对齐（仅 `down` 方向、黎生不在放行、否则走 `permit_pass`）✅

---

## 块 2：d/gaibang/midao.c（create() 原型/副本分支 + `destruct_me` — 临时密道容器）

- **LPC 源文件**：`C:/files/git/mud/d/gaibang/midao.c`
- **原注释内容**：
  - `create()`：`set_name("丐帮密道", ({"midao"}))`、`set_weight(200000)`、`set_max_encumbrance(1000000)`；`if (clonep()) { set_default_object(__FILE__); call_out("destruct_me", 10); } else { set("value", 1); set("long", "这是丐帮极其秘密的地下通道，乃用丐帮几辈人心血掘成。\n"); set("unit", "个"); set("no_get", "你知道这是啥么？这你也想抗起来？\n"); }`
  - `destruct_me()`：`destruct(this_object());`
- **ex 实现位置**：
  - `data/world/gaibang.ucl:76-91`：`items "midao"` 定义 `name = "丐帮密道"`、`aliases = ["midao"]`、`description = "这是丐帮极其秘密的地下通道，乃用丐帮几辈人心血掘成。"`、`meta.value = 1`、`weight = 200000`、`unit = "个"`、`no_get` 原句 ✅
  - `lib/kantele/world/room_actions/gaibang/undertre/goto.ex:114-128`：`undertre.c` 的 `me->move(midao)` + `call_out("arrival", 3)` 改由 `:timer.apply_after(3000, ...)` + `trap/effect` 延时 `:text`/`:force_move` 落到目标房间 ✅
- **判定**：原型静态数据与 `no_get` 文案完整覆盖；`clonep()` 复制默认对象与 `destruct_me()` 10 秒自毁属于 LPC「临时密道容器对象」的生命周期管理，ex 无临时容器对象，故无对应实体需要销毁，3 秒穿行效果由 `goto.ex` 的延时到达等价实现 ✅（呈现层差异：玩家在密道 3 秒内不处于独立 `midao` 对象内，无 `look` 该容器的独立场景）

---

## 块 3：d/gaibang/mishi.c（do_think() — 密室参悟墙上杖法）

- **LPC 源文件**：`C:/files/git/mud/d/gaibang/mishi.c`
- **原注释内容**（9 条条件分支 + `do_think`）：
  - `! living(me)` → `return 0`
  - `! living(this_player()) || arg != "wall"` → 「你要参悟什么？\n」
  - `me->is_busy()` → 「你现在正忙着呢。\n」
  - `query_skill("staff", 1) < 80` → 「你发现墙上所记载的杖法过于高深，自己无法领会到任何东西。\n」
  - `query_skill("staff", 1) > 180` → 「你发现墙上所记载的杖法过于肤浅，自己无法领会到任何东西。\n」
  - `query("jing") < 120` → 「你现在精神不济，过于疲倦，还是先休息一会吧。\n」
  - `receive_damage("jing", 50 + random(60))`
  - `if (query("special_skill/clever")) add = query("int") + 10; else add = query("int");`
  - `if (can_improve_skill("staff")) improve_skill("staff", add);`
  - `start_busy(random(2))` + 广播 `$N聚精会神的参详墙上所记载的杖法，似有所悟。` + 私有「你对「基本杖法」有了新的领悟。」
- **ex 实现位置**（本次新补齐）：
  - `lib/kantele/world/room_actions/gaibang/mishi/think.ex:64-121`：`Kantele.World.RoomActions.Gaibang.Mishi.Think.do_think/4` 按原门序逐条实现：`Stats.skill(stats, "staff")` 80/180 双界、`Vitals.damage(vitals, :jing, 50 + :rand.uniform(60) - 1)`、`LearnGate.can_improve_skill?/2` + 循环 `SkillUpgrade.improve/2` 共 `add` 次、`Combat.start_busy(combat, :rand.uniform(2) - 1)`、`Helpers.broadcast_vision/3` + `Helpers.render_to_player/2` ✅
  - 同文件 `clever?/1`（L123-135）：读 `attributes["special_skills"]["clever"]` / 旧旗标 `attributes["special_skill/clever"]` / `meta.env[:special_skills]` 镜像，与 `special_command.ex` 同形状 ✅
  - `lib/kantele/world/room_action_handlers.ex:703-705`：`"gaibang:mishi"` → `"do_think"` → `{Think, :run}` 注册 ✅
  - `data/world/gaibang.ucl:96-108`：`mishi.actions = { think = "do_think" }`、`item_desc.wall` 原句 ✅
- **判定**：全部条件分支与成长/耗精/busy/文案逐条对齐 ✅（ANSI 色码 `HIY`/`HIC` 按项目惯例剥离；`living(me)` 在房间动作中恒真）

---

## 块 4：d/gaibang/undertre.c（`do_goto` / `arrival` / `look_map` — 15 城密道）

- **LPC 源文件**：`C:/files/git/mud/d/gaibang/undertre.c`
- **原注释内容**：
  - `do_goto(arg)` 三分支：`family/family_name != "丐帮"` → 「\n你朝密道走去，突闻一股恶臭从洞内传出，使你连忙止步。\n」；`! arg || arg == ""` → 「你要去哪里？\n」；`find_object(room) || load_object(room)`；`message_vision("$N耸了耸肩，朝" + name + "密道内走去。\n", me)`；`midao = new(__DIR__"midao"); me->move(midao); start_call_out(arrival, 3)`。
  - `SWITCH TABLE (expr: arg)`：15 个目的地，中文名与拼音名并列——洛阳 `luoyang/nantou`、中州 `zhongzhou/inpomiao`、开封 `kaifeng/jiaomen`、北京 `beijing/minju_y`、长安 `changan/minju3`、衡阳 `hengyang/hengyang1`、大理 `dali/dahejieeast`、佛山 `foshan/youtiaopu`、南阳 `shaolin/ruzhou`、荆州 `jingzhou/xxend`、成都 `chengdu/wuhouci`、杭州 `hangzhou/yuhuangshan`、苏州 `suzhou/chitang`、襄阳 `xiangyang/xiaorong1`、福州 `fuzhou/yushan`；default → 「没有通向那个方向的密道。\n」。
  - `arrival()`：`tell_object(me, "\n你在漆黑的密道中穿梭着，突然眼前一亮。\n\n"); me->move(arrive);`
  - `look_map()`：路线图（`look map` 动态 `item_desc`）。
- **ex 实现位置**（本次新补齐）：
  - `lib/kantele/world/room_actions/gaibang/undertre/goto.ex:49-87`：`@destinations` 全 15 城 × 中英双键共 30 条映射，15 个目标房间均在对应 zone UCL 中确认存在 ✅
  - 同文件 `do_goto/3`（L89-112）：`MoveStone.family_name/1 != "丐帮"` 门控、空参门控、默认拒收、`Helpers.broadcast_vision/3`  departure 文案 ✅
  - 同文件 `schedule_arrival/3` + `fire_arrival/2`（L114-128）：`:timer.apply_after(3000, ...)` + `trap/effect` 按玩家 pid 下发 `{:text, "\n你在漆黑的密道中穿梭着，突然眼前一亮。\n\n"}` 与 `{:force_move, target_room_id}`，等价 `call_out("arrival", 3)` ✅
  - `lib/kantele/world/room_action_handlers.ex:706-708`：`"gaibang:undertre"` → `"do_goto"` → `{Goto, :run}` 注册 ✅
  - `data/world/gaibang.ucl:118-130`：`undertre.actions = { goto = "do_goto" }`、`item_desc.map` 静态路线图（逐行对照 `look_map()`，去 ANSI 色码）✅；`look map` / `l map` 经 `look2_command.ex:1159` 的 `Room.item_desc_entry/2` 输出 ✅
- **判定**：门序、15 城双名映射、广播、3 秒延时到达与路线图全部实现 ✅（`find_object`/`load_object` 在 ex 中由 UCL 房间 id 直接定位，目标房间已全部存在）

---

## 块 5：d/gaibang/npc/1dai.c（create() — 一袋弟子 1/3 携带竹棒）

- **LPC 源文件**：`C:/files/git/mud/d/gaibang/npc/1dai.c`
- **原注释内容**：`if (random(3) > 1) carry_object(__DIR__"obj/staff")->wield();`（`random(3)` 取 0/1/2，>1 仅 2，即 1/3 概率携带并装备竹棒）；另 `carry_object(__DIR__"obj/cloth")->wear();` 必带破布衣。
- **ex 实现位置**（本次新补齐）：
  - `data/world/gaibang.ucl:198-203`：`characters "1dai".carry = [ { id = gaibang.items.staff.id chance = 3 }, { id = gaibang.items.cloth.id } ]` ✅
  - `lib/kantele/character/controllers/spawn_controller.ex`：`carry_chance_pass?/2` 实现 `roll.(chance) == 1`，对应 LPC `random(N) == 1`（`chance = 3` 即 1/3）✅
- **判定**：与 LPC 概率等价，竹棒经 `items.staff.verbs` 含 `wield` 装备 ✅

---

## 块 6：d/gaibang/npc/obj/cloth.c（create() — 破布衣）

- **LPC 源文件**：`C:/files/git/mud/d/gaibang/npc/obj/cloth.c`
- **原注释内容**：`if (clonep()) set_default_object(__FILE__); else { set("long", WHT "这是一件满是油腻的破布衣。\n" NOR); set("unit", "件"); set("material", "cloth"); set("armor_prop/armor", 1); }`，`inherit CLOTH`。
- **ex 实现位置**：`data/world/gaibang.ucl` `items "cloth"`：`description`/`unit = "件"`/`material = "cloth"`/`armor_prop/armor` / 防具 verbs 完整 ✅；`clonep` 分支由 UCL 原型实例化统一承担 ✅
- **判定**：UCL 定义完整覆盖，无信息丢失 ✅

---

## 块 7：d/gaibang/npc/obj/jiaohuaji.c（create() — 叫化鸡）

- **LPC 源文件**：`C:/files/git/mud/d/gaibang/npc/obj/jiaohuaji.c`
- **原注释内容**：`if (clonep()) set_default_object(__FILE__); else { set("long", "这是一只被烤得流油，香味扑鼻的叫化鸡。\n"); set("unit", "只"); set("value", 200); set("food_remaining", 50); set("food_supply", 100); }`，`inherit ITEM; inherit F_FOOD;`。
- **ex 实现位置**：`data/world/gaibang.ucl:570-582` `items "jiaohuaji"`：`description`、`meta.value = 200`、`weight = 200`、`unit = "只"`、`food = 100`、`verbs` 含 `eat` ✅；`clonep` 分支由 UCL 原型实例化承担 ✅
- **判定**：食物供给与道具属性已覆盖 ✅（差异：`food_remaining = 50` 的 LPC 分次食用计数未作为独立字段建模，吃一次按 `food = 100` 结算，属饮食子系统通用口径）

---

## 块 8：d/gaibang/npc/obj/po-bu.c（`long` 动态破布 / create() — 升袋凭证）

- **LPC 源文件**：`C:/files/git/mud/d/gaibang/npc/obj/po-bu.c`
- **原注释内容**：
  - `long()`：`if (query("owner") && query("from"))` → 「这是一块从<from>处得来的破布，散发着一阵油臭。凭此可直接向简长老要求升袋。只见破布上写着「今日接受<owner>挑战技胜一筹，同意升袋」几个歪歪斜斜的字。」；否则 `query("long")`；返回 `sort_string(msg, 54)`。
  - `create()`：`if (clonep()) set_default_object(__FILE__); else { set("unit", "块"); set("long", WHT "这是一块破布，不知道有什么用。\n" NOR); set("material", "cloth"); set("no_sell", "什么东西？快拿走。"); }`。
- **ex 实现位置**（`long()` 本次新补齐）：
  - `lib/kantele/character/commands/look2_command.ex:1312-1354`：`item_view/1` 的 `description: dynamic_item_description(item, instance_meta, item_id)`；`dynamic_item_description/3` 在 `po_bu` 实例 meta 同时具备 `owner` 与 `from` 时按 LPC 逐字拼文案并过 `sort_string(msg, 54)`（中文 2 列、尾随标点不折行）✅；`empty_item_view/1` 兼容兜底 ✅
  - `data/world/gaibang.ucl:587-602`：`items "po_bu"` 静态 `description` / `aliases` / `meta.no_sell` / `material = "cloth"` / `unit = "块"` 完整覆盖 `else` 分支 ✅
  - `lib/kantele/world/gaibang_jian_accept.ex:151`：简长老 12 门 accept 已从 `item_instance.meta.owner` 读取 owner，与本次 `long()` 读取同一实例 meta ✅
- **判定**：`long()` 双分支与折行已实现 ✅，**但发现上游新缺口**：ex 全库目前没有代码按 LPC `kungfu/class/gaibang/fight.h:127-140` / `d/gaibang/npc/fight.h:150-163` 的 `lost()` 创建 `po_bu` 并写入 `owner`/`from` 与 `have_cloth`/`newtitle`，导致该动态文案与简长老 Gate 3 在实机无法被触发。已建立任务 #285 并登记到 `docs/丐帮教学门控移植计划.zh-CN.md` §8，待专批补齐。

---

## 块 9：d/gaibang/npc/obj/qingzhu-ling.c（create() — 青竹令）

- **LPC 源文件**：`C:/files/git/mud/d/gaibang/npc/obj/qingzhu-ling.c`
- **原注释内容**：`if (clonep()) set_default_object(__FILE__); else { set("long", GRN "这是一面用青竹做成的令牌，凭此可向帮内师兄挑战。\n" NOR); set("unit", "面"); set("material", "steel"); set("no_sell", "这是啥？也能卖钱？"); }`。
- **ex 实现位置**：`data/world/gaibang.ucl:607-622` `items "qingzhu_ling"`：`description`、`unit = "面"`、`material = "steel"`、`no_sell` 原句 ✅；`clonep` 由原型实例化承担 ✅
- **判定**：UCL 定义已完整覆盖 ✅

---

## 块 10：d/gaibang/npc/obj/staff.c（create() — 竹棒）

- **LPC 源文件**：`C:/files/git/mud/d/gaibang/npc/obj/staff.c`
- **原注释内容**：`if (clonep()) set_default_object(__FILE__); else { set("long", GRN "这是一根颇为破旧的竹棒，可以作为手杖使用。\n" NOR); set("unit", "根"); set("material", "wood"); set("wield_msg", "$N抽出一根$n握在手中。\n"); set("unwield_msg", "$N将手中的$n插回腰间。\n"); }`，`init_staff(5); setup();`。
- **ex 实现位置**：`data/world/gaibang.ucl:627-650` `items "staff"`：`description`、`aliases`、`verbs` 含 `wield`/`unwield`、`messages.wield/unwield` 原文、`meta.damage = 5`、`skill_type = "staff"`、`weight = 1500`、`unit = "根"`、`material = "wood"` ✅；`clonep` 由原型实例化承担 ✅
- **判定**：UCL 定义已完整覆盖 ✅
