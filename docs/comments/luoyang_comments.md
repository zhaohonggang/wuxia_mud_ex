# luoyang.comments.txt 迁移记录（#55，947 行 / 46 块）

`data/world/luoyang.comments.txt` 共 947 行，46 个 LPC 源文件块（房间 3、NPC 17、NPC 携带物品 26），已逐块对照 LPC 源码、UCL 数据与 Elixir 引擎核对。

## 一、房间（3 块）

1. **`bingyindamen.c` `valid_leave`**：UCL `rooms.bingyindamen.valid_leave` 已有 `direction = "north"` 的 `! wizardp(me) && objectp(present('guan bing',environment(me))) && dir == 'north'` 条件与「官兵拦住了你的去路。」文案；实测 `LpcCondition.enforceable?/1` 为 `true`，无需新增引擎代码。
2. **`yuchi.c` `valid_leave`**：UCL `rooms.yuchi.valid_leave` 已有两条性别/方向门禁（`east` 限女性、`up` 限非女性），两条条件 `enforceable?/1` 均为 `true`，无需新增引擎代码。
3. **`miaoyuan.c` `do_peiyu` / `do_jiaoshui`**：新增 `Kantele.World.RoomActions.Luoyang.Miaoyuan`，注册 `"luoyang:miaoyuan"` 的 `do_peiyu` / `do_jiaoshui`（UCL `rooms.miaoyuan.actions` 已有两动词）：
   - **`peiyu`**：`!temp/zhonghua` → 「你种子都没有，还想种花？」；`temp/jiaoshui == 1` → 「你已经完成了培育这道程序，现在可以浇水(jiaoshui)。」；`combat_exp < 5000` → 「你的经验尚浅，还是先到处多走动走动吧。」；`combat_exp > 30000 && mark/job_zhonghua > 1000` → 「以你的身份大概不适合种花了吧。」；`jing < 50` → 「你已经很疲惫了，休息一下再接着种吧。」；通过则广播「$N把土坑周围好好地修整了一下，使土壤更加适合花的生长。」、置 `temp/peiyu = 1`、`temp/jiaoshui = 1`、`start_busy(1 + random(3))`。
   - **`jiaoshui`**：按 LPC 顺序依次判 `jing < 50`、`is_busy()`、`!temp/peiyu == 1`（按运算符优先级即 `peiyu` 为假）、`peiyu == 2`、`jiaoshui == 1`。
     - `peiyu == 1`：广播「$N拿起水壶给小坑浇了一些水。」、`jing - 30`、`peiyu = 2`、`start_busy(1 + random(2))`。
     - `peiyu == 2`：`random(10) < highest(random(mark/job_zhonghua), 5)` 成功时 `mark/job_zhonghua + 1`，`switch(random(5))` 抽花池（`0` 蓝天鹅 `changan:lan_tiane`、`1` 玫瑰 `changan:hmeigui`、`2` 紫罗兰 `changan:zi_luolan`、`3` 白茶花 `changan:bai_chahua`、`4` 黄玫瑰 `changan:huang_meigui`）；`random(15) == 1` 时按 2015-04-01 调整后的 `random(100) < 5` 给翡翠兰（`shenlong:hua4`，exp +500、potential +`100+random(100)`、清三 temp），否则无名花（`shenlong:hua2`，exp +`90+random(10)`、potential +`90+random(10)`）；其余正常摘花：两句广播 + `give_item` + 清三 temp + exp +`50+random(10)`、potential +`20+random(10)`（累计潜能超过上限时改为 1）+ `tell_object` 中文数字奖励文案。失败时广播「$N笨手笨脚的拿起水壶给小坑里浇水，结果水洒的太多把花给毁了。」、清三 temp、`jing - 20`、exp +7、potential +3。
   - **忠实原版细节**：LPC 无名花分支未 `ob->move(me)` 也未 `delete_temp`，本轮按原版保留（不发放物品、不清 temp）；`!me->query_temp("peiyu") == 1` 按 LPC 优先级实现；`query("potential") > query_potential_limit()` 读累计总潜能 `stats.potential`；中文数字沿用 `chinesed.c chinese_number` 逐条移植。

## 二、NPC（17 块）

4. **`npc/han.c` / `npc/hu.c` / `npc/huanong.c` / `npc/libai.c` / `npc/lu.c` / `npc/qin.c` / `npc/shudianboss.c` / `npc/smith.c` / `npc/xiao.c` / `npc/xiaofan.c` / `npc/zhou.c` / `npc/zhu.c` / `npc/zhu2.c`**（13 块）：仅 `# inherit F_VENDOR` / `F_BANKER` / `F_DEALER` / `/inherit/char/smith.c` 声明，交易、银行、铁匠铺能力均由 UCL `goods` / `accept` / `inquiries` 与既有 `Dealer`/`Banker` 引擎覆盖，无行为缺口。
5. **`npc/lang.c` `create` 随机 `jinzhong`**：`random(4) == 1` 时 `carry_object("/clone/lonely/book/zhaobook")` 并 `set_temp("jinzhong", ob)`。UCL `characters.lang.carry` 已配置 `{ id = clone_lib.items.zhaobook.id singleton = true chance = 4 }`，对应 1/4 概率与单件语义；`temp("jinzhong")` 经全 LPC 树检索仅在本文件写入、无任何读取方（实际护体增益用的是 `jinzhongzhao`），属死副作用，不新增引擎字段。
6. **`npc/laobao.c` `greeting`**：`NpcGreeting.Brothel` 已有 `"luoyang:laobao"` 专用配置（春月楼、`luoyang:sroad5`、太监辱骂踢出门、和尚/女性分台词、收尾「楼上楼下的姑娘们，客人来了！」），完整覆盖；`command("look <id>")` 按项目 emote 惯例省略。
7. **`npc/qi.c` `die` / `unconcious` / `redeem`**：UCL `characters.qi` 新增 `unconcious = "die"` 与 `death_msg = "\n{npc}死了。\n"`；`Kantele.Feature.Damage.unconcious/1` 遇 `unconcious = "die"` 直接转 `die`（不进昏迷/复活），`Kantele.Character.CombatEvent.death_broadcast/1` 还原换行并替换 `{npc}` 为角色名。`int redeem(string arg);` 为无实现的 C 前向声明，无行为。
8. **`npc/tianlong.c` `create` 单件 `tianlongzhi`**：UCL `characters.tianlong.carry` 已有 `{ id = clone_lib.items.tianlongzhi.id singleton = true chance = 10 }`，与 LPC `find_object(MIJI)` + `random(10) == 1` 等价，无缺口。

## 三、NPC 携带物品（26 块）

9. **`npc/obj/huazhong.c` `do_zhonghua`**：UCL `items.huazhong` 新增 `actions = [{ verb = "zhonghua" handler = "do_zhonghua" }]`；`ItemActionHandlers` 注册 `"do_zhonghua"` → 新增 `Kantele.World.ItemActions.LuoyangHuazhong`。`where->query("short") != "苗园"` → `Room.snapshot/1` 的 `attrs["short"]`（房间未注册时按 `room_id == "luoyang:miaoyuan"` 兜底）判「这里似乎不适合种花吧？」；`combat_exp < 5000` → 经验尚浅；`combat_exp > 30000 && mark/job_zhonghua > 1000` → 身份不合；`temp/zhonghua == 1` → 提示培育；否则广播「$N用手在地上挖了一个小坑，把花种放了进去。」、私发培育提示、`add_temp("zhonghua", 1)`、`destruct(ob)`（从背包移除该实例）、`jing - 50`。
10. **`owner_is_killed()` 27 件物品（跨 4 区）**：LPC `adm/daemons/chard.c::make_corpse` 与 `clone/misc/corpse.c::make_corpse` 在转移死者背包前调用 `inv->owner_is_killed(killer)`；27 件 NPC 装备/丹药实现 `void owner_is_killed() { destruct(this_object()); }`。**类别覆盖：`npc/obj/*.c`**（luoyang 12 件：`armor1`、`blade1`、`club1`、`dagger1`、`finger`、`hammer1`、`hand`、`head1`、`staff1`、`sword1`、`wanlun1`、`whip1`；其余跨 beijing/city/death）。**回调函数：`owner_is_killed`。**本轮在 `Kantele.World.Item.Meta` 新增 `destruct_on_owner_death`、`Loader.parse_item_meta/2` 解析该字段、`Kantele.World.Corpse.inventory_of/1` 过滤标记物品（同时作用于尸体容器与幽灵态散落背包）。UCL 标记清单：
    - `luoyang.ucl`（12）：`armor1`、`blade1`、`club1`、`dagger1`、`finger`、`hammer1`、`hand`、`head1`、`staff1`、`sword1`、`wanlun1`、`whip1`。
    - `beijing.ucl`（11）：`danA_5`、`danB_6`、`danC_5`、`danD_6`、`danM_5`、`danM_9`、`danS_1`、`danS_2`、`danS_3`、`danS_4`、`danS_5`。
    - `city.ucl`（1）：`jinsijia`。
    - `death.ucl`（3）：`armor1`、`armor2`、`blade1`。
11. **其余 15 件 `obj/*` 块**（`guo1`–`guo5`、`taoci`–`taoci8`、`taoci2` 等）：
    - `guo1`–`guo5` 的 `# if (clonep()) → else` 为 `F_FOOD` 蓝图/副本属性模板，静态食物属性已由 UCL `items` 覆盖。
    - `taoci`–`taoci8` 的 `# else → if (clonep())` 为 `inherit ITEM` 的蓝图/副本属性模板，静态属性已由 UCL 覆盖。

## 已知差异（非缺口）

- `npc/lang.c` 的 `set_temp("jinzhong", ob)` 是死写入（全 LPC 树无读取方），未引入新 temp 字段。
- `npc/laobao.c::greeting` 的 `command("look <id>")` 按本项目 emote 惯例省略，其余台词、踢人位移与视讯文案完整保留。
- `miaoyuan.c::do_jiaoshui` 无名花分支的 LPC 原始缺陷（未 `ob->move(me)`、未清 temp）按「忠实原版、零信息丢失」原则保留，并在测试中断言。
- `do_peiyu` 的 `start_busy` 与 `Combat.busy?/1` 因此会在培育后立即阻塞一次 `jiaoshui`（与 LPC 一致，须等待忙乱轮数归零）。

## 变更文件清单

| 类型 | 文件 | 内容 |
|---|---|---|
| UCL | `data/world/luoyang.ucl` | `qi` 的 `unconcious` / `death_msg`；`huazhong.actions`；12 件装备 `destruct_on_owner_death = 1` |
| UCL | `data/world/beijing.ucl` | 11 件丹药 `destruct_on_owner_death = 1` |
| UCL | `data/world/city.ucl` | `jinsijia` `destruct_on_owner_death = 1` |
| UCL | `data/world/death.ucl` | 3 件装备 `destruct_on_owner_death = 1` |
| 引擎 | `lib/kantele/world/item.ex` | `Item.Meta` 新增 `destruct_on_owner_death` |
| 引擎 | `lib/kantele/world/loader.ex` | `parse_item_meta/2` 解析 `destruct_on_owner_death` |
| 引擎 | `lib/kantele/world/corpse.ex` | `inventory_of/1` / `destroyed_on_owner_death?/1` 过滤 |
| 引擎 | `lib/kantele/world/item_actions/luoyang_huazhong.ex`（新增） | `do_zhonghua` |
| 引擎 | `lib/kantele/world/item_action_handlers.ex` | 注册 `"do_zhonghua"` |
| 引擎 | `lib/kantele/world/room_actions/luoyang/miaoyuan.ex`（新增） | `do_peiyu` / `do_jiaoshui` |
| 引擎 | `lib/kantele/world/room_action_handlers.ex` | 注册 `"luoyang:miaoyuan"` |
| 测试 | `test/kantele/world/luoyang_comments_test.exs`（新增） | #55 定向回归 |
| 测试 | `test/kantele/world/room_action_handlers_test.exs` | 精确列表补 `"luoyang:miaoyuan"` |
| 文档 | `docs/comments/luoyang_comments.md`（新增） | 本记录 |

## 验证结果

- `python scripts/validate_ucl.py` 四个 UCL（`luoyang` / `beijing` / `city` / `death`）全部 `✅ All checks passed`。
- `mix compile` EXIT 0；`mix format --check-formatted` 本批新增/修改的 8 个 `.ex`/`.exs` 全过。
- 定向 4 文件（`luoyang_comments_test.exs`、`room_action_handlers_test.exs`、
  `item_action_dispatcher_test.exs`、`room_action_dispatcher_test.exs`）→ **70 tests, 0 failures**。
- `data/world/luoyang.comments.txt` 已清空（0 字节）。
