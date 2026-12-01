# Workspace Memory — wuxia_mud_ex

## 宪章/铁律
- LPC `C:\files\git\mud` → Kantele 完整移植，零信息丢失；缺项→报告+Task+`docs/*移植计划*.md`，严禁简化。
- 禁自行全量回归；未提交批次登记 `docs/待全量回归清单.zh-CN.md`；定向测试必跑。commit/push 必须明确授权，且带 `character_metadata_backup.sql`。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过。UTF-8。

## 环境
`PATH=/c/Users/honggang/tools/erl-25.3.2.6/bin:/c/Users/honggang/tools/elixir-1.13.4-otp25/bin:$PATH`；`MIX_HOME=/c/Users/honggang/tools/mix-1.13`；`MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13`；`ERL_LIBS=$MIX_BUILD_PATH/lib`；`MIX_ENV=test`；`ERL_CRASH_DUMP_BYTES=0`。

## 剧情守护进程（S-01~S-05，Task #1360~#1364）

### 已落地
- **S-01（#147）**：`Gift.pick_drop_target/1`（四类排除 + `attributes["ip"]` 分组）+ `drop_to_target/3`（落物品+sys 播报）+`drop_to_random_room/3` 改走该路径；`Room.snapshot/1` attrs 补 `"chat_room"`。
- **S-02（#145）**：复用 `character/effects` 通道（EffectEvent→TrapEvent）。TrapEvent 新增 `{:set_mark}`、`{:set_vitals}`、`{:add,:str|:dex|:con|:int}`。新增 `Story.PlayerEffect.dispatch/3`。
- **S-03 前置（#146）**：`:marks` 加入 `Meta.trim` 保留清单。trim 返回 `Kalevala.Meta.Trimmed`，读 marks 用 `Map.get(trimmed.marks, key)`。
- **S-04 sanfenjian（#146）**：逐字移植，5 门选人 + set_skill/mark/私发/rumor，删误加 gift/str2。**#1017 可达**。
- **S-03/S-04 8 模块（bizhen/guigu/huanyin/mengzi/feng/water/sun/lighting）**：选人过滤 + 效果落位全部完成，删 5 处误加赠礼（huanyin book/guigu、feng gift/dex2、water gift/int2、sun gift/str2、lighting gift/con2）。8 个测试文件 65 用例全过，`mix compile` 无新警告。

### S-03 选人条件（LPC select_character）
- bizhen：`combat_exp>=400000` ∧ `!story/bizhen`
- guigu：`literate>50` ∧ `!story/guigu`
- huanyin：`huanyin-zhi<1` ∧ 有门派 ∧ `!=明教` ∧ `combat_exp>=400000` ∧ `!story/huanyin`
- mengzi：`literate<1` ∧ `!story/mengzi`
- feng/water/sun/lighting：`room_id` 存在 ∧ `outdoors` ∧ `!story/<x>`（ex 无 outdoors/doing，近似为有房间+未持标记）

### S-04 效果（LPC give_gift/random_gift）
- bizhen：drop misc/xuantie-ling（已有）+ set_mark story/bizhen + 私发「你得到了玄铁令。」+ rumor「听说玄铁令落在了X的手里。」
- guigu：drop book/guigu（已有）+ rumor「听说X捡到了奇书《鬼谷神算》。」
- huanyin：删 book/guigu → set_skill huanyin-zhi 10（若<10）+ set_mark story/huanyin + 私发「你从成昆那里学习到了幻阴指法。」+ rumor
- mengzi：drop book/mengzi（已有，仅选人筛选属 S-03）
- feng/sun/lighting：三分支 `gift/x 已持 或 !random(kar)`→内层 `qi<1000 或 !random(kar)`→昏倒(set_vitals qi=10/max_qi=10/jing=1/max_jing=1+{:faint})，否则「有惊无险」；外层 else→属性+1（dex/str/con）+ gift/x+1
- water：`gift/water 或 random(5)`→满血满精（6 项：jing/max_jing、jingli/max_jingli、qi/max_qi、neili/max_neili、food=str*10+100、water=str*10+100）；else→int+1+gift/water+1
- kar 默认 0 → `!random(0)` 需按 true 处理（random 来源可注入以利测试）

### 测试债
- `inquiry_sect_masters_test.exs`、`honghua_teaching_test.exs`：32 位 BEAM eheap_alloc 中止（全部用例打印后收尾崩）。单跑必过。环境债，非逻辑缺陷。回归时按文件拆分执行。
- 未格式化基线文件只做增量插入，不整文件 format。

## 非活体角色搬运链路（Task #945 / GAP #962，2026-12-01）

### 架构事实（必须记住）
- **`#1297` ≠ `#945` 的前置**：`#1297` 只做「跟随者/随从转让」
  （`meta.followers` → `room/give_character`）。LPC 的「昏迷者进背包 → 当物件交给
  NPC」是另一条链路，本批才补齐。
- **`PlayerMeta.carrying`** 是携带者侧唯一事实来源（运行态、不落盘），
  **已加入 `Meta.trim` 保留清单** —— 这顺带激活了 `room.ex:1108` 守卫的
  `deep_inventory` 门派检查（此前该字段只读不写，恒为空）。
- **ETS `:kantele_carried`** 是反查表（对应 LPC `environment(ob)`），
  供 `look`/`hints` 过滤被背走的人。房间 `private.characters` **不回写**，
  故不能靠改 context 移除角色。
- **`Carry.living?/1`** = LPC `living(ob)`，五种非活体来源：`combat.dead` /
  `damage.ghost` / `env["ghost"]` / `temp["block_msg/all"]` / `StatusTracker.dead?`。
  只读谓词，不碰红区（`Feature.Damage` / `Vitals` / 昏迷内核）。
- **活体角色恒重**：`inherit/char/fighter.c:11 set_weight(1000000)` ⇒
  `query_weight() > 20000` 恒真 ⇒ 角色永远走「背在背上 / 从背上放了下来」文案。

### 已落地
- 新增 `lib/kantele/character/carry.ex`、`lib/kantele/character/events/carry_event.ex`、
  `lib/kantele/world/ouyangke_accept.ex`。
- 新增 `room/give_carried_character` 房间事件；`LookEvent`/`HintsEvent` 过滤被背走者。
- `item_command.ex` 的 `get`/`drop` 角色分支（`get all` 仍只捡物品）；
  `give_command.ex` 先查 `meta.carrying`；`give_event.ex` 的
  `accept_character/2` + `result_character_object/2`。
- loader `accept.kind` +`ouyangke_woman`；`clone_lib.ucl` 欧阳克 accept 改写为
  `ouyangke_woman` + `any accept=false fail_msg=["我欧阳克不需要这件东西。"]`。
- 欧阳克 `accept_object` 八道门 + 结算（银两 `20+addition`→`meta.coins`、
  `shen-addition`、`can_learn/lingshe-quan/count`、`>10` 解锁 `ke`）+
  丽春院传送 + `do_back`（10~19s，`startroom = combat_config.spawn_room_id`）。
- 计划/偏差文档：`docs/非活体角色搬运链路移植计划.zh-CN.md`；回归清单第 155 批。

### 易错项（勿"修正"）
- **LPC `random(n)` = 0..n-1，`:rand.uniform(n)` = 1..n**。
  `1 + random(5)` → 写 `:rand.uniform(5)`；`10 + random(10)` → 写
  `9 + :rand.uniform(10)`。只有 `random(n) == 1` 概率判定才等价。
- `Enum.each` 里调 `broadcast_vision` **会丢 conn**（channel_changes 是返回值累加），
  必须 `Enum.reduce`。
- `put_character` 之后 `conn.character` 是旧快照，读 `meta.carrying` 用
  `conn.private.update_character || conn.character`。
- 测试假房间进程须实现 `{:system, {from, ref}, :get_state}` → `send(from, {ref, state})`。
- `Room.characters_for_conn/1` 读 `conn.private.room.characters`（顶层）；
  `GiveCommand.get_room/1`+`find_character_in_room/2` 读 `room.private.characters`（嵌套）。
- UCL 数组多成员必须逗号分隔。

### 已知偏差
被携带者仍可输入命令（ex 无命令总闸）；银两以 `meta.coins` 结算；
胞妹分支（LPC `return 1` → `obj->move(who)`）改为「落回地面」；
抽泣 `chat_msg` 改由 `CarryEvent` 13s 定时投递（ex 闲聊节点装载期编入行为树）。

## 状态/下一指针
- **Task #945（GAP #962 欧阳克 accept_object 送女人）已完成**（2026-12-01），
  同时补齐其真正前置「非活体角色搬运链路」，见上一节。定向 10 文件 159 例 0 失败。
  **未 commit、未全量回归**（等授权），登记在 `docs/待全量回归清单.zh-CN.md` 第 155 批。
- UG-05 真缺口 36（含 #144 #1017）。#145~#150 已登记回归清单，等待全量回归授权。
- **Task #1398（填充已完成宗派至门派指南）已完成**：Section 1 表格 rows 16–33 全部 18 宗派；Section 2 条目 2.15–2.32 全部 18 宗派（玄冥谷、天地会、镇远镖局、大理段氏、恒山派、梅庄、嵩山派、唐门、桃花岛、天龙寺、铁掌帮、神龙教、明教、慕容世家、欧阳世家、丐帮、古墓派、凌霄城），共 22 师父 NPC，数据均源自 `data/world/clone_lib.ucl` teach/apprentice/inquiries 块，逐字对齐。
- Section 8 覆盖率统计已更新：第 2 节已覆盖门派 36 个（42 个师父条目）；sects.ex 有但第 2 节未覆盖的主门派 3 个（yaowang、pixie、song，LPC 均无师父/收徒机制，ex 无需实现；yaowang/pixie/song 三书 UCL `skill` 字段已补全，pixie_book 已分配给 lin_pingzhi 林平之（击杀掉落，匹配 LPC die()），药王神篇两书在 LPC 中**未放置任何房间、无 NPC 掉落**，ex 中玩家暂无法获得，保持与 LPC 一致；song 完全无对应实现）。
- **S-05 `challenge.c` 跨核对已完成（Task #1364）** → 8 缺口 G-1~G-8，见 `docs/S-05_challenge_cross_check_report.zh-CN.md`；**Task #1371（挑战缺口移植）已完成**：G-2/G-3（Challenger.accept/2 find_respond+cannot_accept），G-1（master_opinion 4 步骤），G-4（continue_story 等效），G-6（rumor 频道），G-5（fighting taunt），G-7（固定房 liuxi:guangchang），G-8（nation 字段）。12 测试用例全过。
- **Task #1297（字符作为可转让实体，give pipeline 扩展）已完成**：`give_command.ex`（`find_follower/2` + `do_give_character/3`，发 `room/give_character`）、`room.ex`（`GiveCharacterRequestEvent` 模块、`event("room/give_character", :call)`）、`give_event.ex`（`receive_character/2`：`follow/set-leader`+`follow/register`+`give_character/result`；`result_character/2`：从 giver `meta.followers` 移除）、`events.ex`（`scope(Kantele.Character)` GiveEvent + `NonPlayerEvents` GiveEvent 注册 `characters/give_character`/`give_character/result`）。`mix compile` 通过；`give_command_test`+`follow_command_test` 22/0；`room_test` 4/0。等待用户授权全量回归与 commit（需 `character_metadata_backup.sql`）。
- **代码已 commit 9e8cbd79 并推送至 kalevala 分支**（含 Task #1297 及 S-03/S-04 预留未提交改动）。全量回归仍需用户明确授权。
- **Task #1405（Section 2 条目 2.33–2.38）已完成**：新增少林派（玄慈/玄悲/渡厄，3 师父）、华山派（岳不群，1 师父）、昆仑派（何太冲，1 师父）、灵鹫宫（虚竹子/余婆婆，2 师父）、逍遥派（无崖子/苏星河，2 师父）、星宿派（丁春秋，1 师父），共 6 宗派 10 师父 NPC，数据均源自 `data/world/clone_lib.ucl` teach/apprentice/inquiries 块，插入位置在 2.32 凌霄城之后、`## 3. 门派原型列表` 之前。
- **Task #1406（Section 8 覆盖率统计）已完成**：8.1 表格精简为 3 个未覆盖主门派（yaowang、pixie、song）；经 LPC 源码核查，三者均**无师父 NPC、无收徒机制**（yaowang 无 `kungfu/class/yaowang/` 目录，pixie 无 `kungfu/class/pixie/` 目录，song 完全不存在），ex 无需实现 UCL 师父块，无需在 Section 2 补入；其中 yaowang 有书籍 `clone/book/yaowang.c`（药王神篇，学 yaowang-miaoshu）和 `clone/lonely/book/yaowang_book.c`（药王神篇，学 yaowang-shenxin），pixie 有书籍 `clone/book/pixie_book.c`（辟邪剑谱，学 pixie-sword），LPC 原版均有 `skill` 字段可通过看书学习；ex 中三书 UCL `skill` 字段已补全，书籍已分配给 NPC（yaowang/yaowang_book→hu_cheng 程灵素，pixie_book→lin_pingzhi 林平之），玩家可击杀 NPC 获得书籍后通过 `study` 命令学习；song 完全无对应实现；8.4 统计更新为第 2 节已覆盖门派 36 个（42 个师父条目）、sects.ex 有但第 2 节未覆盖的主门派 3 个（LPC 均无机制，ex 无需实现）；8 章引言及结语已同步调整。
- **Task #1407（memory 文件同步）**：本条。
- **书籍学习机制补全（yaowang/pixie/song）**：已完成核查并部分实现。`data/world/clone_lib.ucl` 中 `items "yaowang"`、`items "yaowang_book"`、`items "pixie_book"` 已补全 `skill` 及相关字段（与 LPC 原版对齐）；`data/world/huashan.ucl` 中 `characters "lin_pingzhi"` 新增 `loot = [{ id = clone_lib.items.pixie_book.id }]`，匹配 LPC `d/huashan/npc/lin-pingzhi.c` `die()` 行为。经核查，LPC 中 `characters "hu_cheng"`（程灵素）**不携带任何书籍**（只穿布衣）、**无 `die()` 函数**，击杀不掉落药王神篇；药王神篇两书（`clone/book/yaowang.c`、`clone/lonely/book/yaowang_book.c`）在 LPC 中**未放置任何房间、无 NPC 掉落**，玩家在 LPC 中也无法获得，ex 中保持一致，暂不添加 loot。`python scripts/validate_ucl.py` 对两文件均通过。玩家可击杀林平之获得辟邪剑谱、`study` 学习 pixie-sword；药王神篇两书在 ex 中与 LPC 一致暂无获得途径。

## 掉落/书籍通道（2026-12-01 审计，Task #1411~#1413）

### 架构事实（必须记住）
- **`book` 必须写在 `meta = { book = { ... } }` 内**。loader 只读 `meta.book`
  （`loader.ex: parse_item_meta → parse_book(Map.get(meta, :book))`），顶层 `book` 被静默忽略。
  UCL 字段名是 `skill`，LPC 原字段名是 `name`。
- `loot = [...]` → 直接进**杀手背包**，无门控、无单件登记（适合普通怪掉落）。
- `death = { item, chance, rumor, chat, open_exit }` → `Gift.drop_to_room` + `SingletonItems.register`，
  **全服单件只发一次**（只适合 `/clone/lonely/*` 秘籍，如 kurong 的 liumai_shenjian）。
- `Book` 结构字段：`skill/min_skill/max_skill/exp_required/jing_cost/difficulty/skills`；
  `skills` 是候选列表（`[{name, skill}]`，实例化掷骰），用于 book_stone / wuji1-4 类随机书。

### 已落地
- `clone_lib.ucl`：**113 本书补 `meta.book`**；3 本顶层 book 迁入 meta；`book_stone` 改 `book.skills` 五选一。
- `huashan.ucl`：`lin_pingzhi` loot pixie_book。`baituo.ucl`：`lingshe`/`snake` loot shedan。
  `xiyu.ucl`：`shachong` loot shachongke。
- 脚本 `scripts/fix_book_skills.py`（幂等，`--apply` / `--only <file>`）。
- 报告 `docs/掉落与书籍缺口审计.zh-CN.md`；回归清单第 151 批。

### 遗留 Task
- **#1415 已完成（2026-12-01）**：14 本有 LPC 放置路径的秘籍全部移植（#1423 carry-chance、
  #1424 singleton inquiry、#1425 lonely-book 物品动作、#1426 lonely-book 房间动作 +
  `gaochang:mishi2` lbook5 room_items 落位）。`Item.Meta.can_draw` 新增；
  `shenfeng:yongdao3` / `xuedao:sroad8` 增补 `room_temp_tiers` 动态 look。
  语义要点：`find_object+environment` 型单件走 `SingletonItems.claim/2`；
  `zhenjing3` 是 `new()` 克隆（不继承 F_UNIQUE），不做单件登记；房间 state 惰性播种
  `book_id/can_create/getbook` 对应 LPC `create()` 掷骰；ETS 重启清空 = LPC 重启回池。
  回归清单第 154 批。

### 已完成（Task #1411/#1412/#1413）
- **#1411 四神兽条件掉落**：`loader.ex::parse_death/1` 新增 `items/quest/once`；
  `combat_event.ex` 新增 `death_items_cfg/1` + `apply_death_items/2`（仅 `%PlayerMeta{}`、
  `Quest.get_todo` 判在办、`temp[:death_item_marks]` 实现 once）。`death.ucl` 四神兽已配
  `quest = "hell_quest/锁阳丹"` → **锁阳丹任务链解锁**。
- **#1412** 20 本 LPC 秘籍补入 `clone_lib.ucl`（`scripts/add_missing_books.py`，含 lbook5 的
  `book.skills` 四选一）。
- **#1413** 复核更正：`kungfu/class/misc/{beihai,donghai,nanhai,niutou}.c` 在 LPC **无任何引用**，
  death 区真牛头 `d/death/npc/niutou.c` 无 `die()` → ex 不需要补 NPC/loot；四颗宝石实为
  questd `ob3_list` 奖励，已在 clone_lib 补 4 个 gift 物品（head 护具 per=3）。

### 已完成（Task #1414，2026-12-01）
- LPC `special_bonus/3` 物品池**不止 ob1~ob5，实际 ob1~ob17**（高池累积）。`clone_lib.ucl` +43 物品定义；
  `scripts/add_milestone_gift_items.py` 幂等生成（技能残页用 `skpaper_*`，LPC 技能字段保留注释）。
- `lib/kantele/quest/milestone_gifts.ex`：`offer/3` 复刻 30/50/100/…/1000 档位、500–900 exp 回退、
  1000 档 exp 累积池、≥100 次 `random(200)==1`；重复条目权重保留；测试可注入 `roll_200`/`picker`。
- `quest_event.ex::complete/6`：奖励入账**前**快照 exp/gongxian，生成 `temp[:quest_gift]` offer；
  领取复用 `answer Y|N`，门贡不足按 LPC 文案拒绝且不生成 offer。`quest.ex::bump_quest_count/2`
  补 `>1000 → 0` 回卷（LPC 同款）。
- 新增测试 8+3 例 + quest_test 回卷例；定向 66 例 0 失败；回归清单第 153 批。

### 易错项（勿“修正”）
`miaojia1→suqin-beijian`、`miaojia2→sword`、`qunxing_tu→array`、`zhanyi→finger` 均为 LPC 原意。
zone 副本同名误匹配：`tieshou`（护具）、`ling1`（tulong 武器，自带 do_du+梵文门槛）。
