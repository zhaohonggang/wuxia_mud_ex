# LPC → EX 丹药天赋系统移植计划（`/clone/fam/gift/*` 天赋仙丹）

> 项目铁律：ex 内容 ≥ lpc，零信息丢失，严禁简化。
> 关联：`docs/剧情守护进程移植计划.zh-CN.md`（`bizhen`/`guigu`/`mengzi`/`guanzhang`/`laojun`/
> `liandan`/`nanji` 的赠礼物品已校正为 `clone_lib:*` / `tulong:xuantie_ling`，其中 4 颗
> 仙丹的正品定义在 `clone_lib.ucl`，但其 `do_effect` 尚未建模 → 本计划）。

## 1. 审计结论

| LPC 源 | 语义 | EX 现状 | 缺口 |
| --- | --- | --- | --- |
| `clone/fam/gift/gift.c`（基类） | `only_do_effect=1` + `do_effect(me)`：`env/no_gift` 限制、特技加成、`message_vision`、`gift/<type>/{all,fail,succeed}` 与 `gift/gift_all` 计数、`random(100)` 成败判定、`me->add(type, 1)` 永久 +1 天赋、`add_amount(-1)` 消耗 | **未建模**（全库无 `gift_type`/`gift_point`/`gift_msg`/`no_gift` 消费端） | **REAL_GAP** |
| `clone/fam/gift/{str,int,con,dex}{1,2,3}.c`（12 种） | 12 颗天赋仙丹（50/70/85 成功率） | `clone_lib.ucl` 有 12 个物品定义，但 meta 仅 name/desc/value/weight/unit；`verbs` 只有 `get`/`drop`（无 `eat`）；LPC 的 `only_do_effect`/`gift_*` 只以 `#` 注释保留 | **REAL_GAP**（物品在、效果不在） |
| `clone/fam/gift/perwan.c` | 萦香丸：`per>=40` 呕吐，否则 `per+1` | `clone_lib.ucl` **无定义**；仅 `liuxi:gift/perwan` 自建近似品（数值/文案不同） | **REAL_GAP** |
| `clone/fam/gift/kardan.c` | 福缘丹：`kar>=30` 呕吐，否则 `kar+1` | `clone_lib.ucl` **无定义**；仅 `liuxi:gift/kardan` 自建近似品 | **REAL_GAP** |
| `clone/fam/gift/youthdan.c` | 驻颜丹：已有 `special_skill/youth` 则呕吐，否则置 `special_skill/youth=1` | **全库无定义**（`liuxi` 也没有） | **REAL_GAP** |
| `cmds/std/eat.c` | `if (ob->query("only_do_effect")) return ob->do_effect(me);` —— 不看 verbs | `EatCommand.edible?/1` 要求 `verbs` 含 `:eat`；`only_do_effect` 分支在 `eat/4` 内部才走 | **行为差异**（`only_do_effect` 物品若 verbs 无 `eat` 会被「可不能这么往嘴里塞」挡掉） |

结论：12 颗天赋仙丹 + 萦香丸/福缘丹/驻颜丹的 `do_effect` 整体缺失；`eat` 命令对
`only_do_effect` 的入口门也偏严。这是 LPC→EX 的**真缺口**，不是有意差异。

> **状态（2026-12-21）**：G1–G5 已全部落地——`lib/kantele/item/effect/gift.ex`（新增）、
> `lib/kantele/character/commands/eat_command.ex`（`edible?/1` 放宽 + `eat_gift/5` 分派）、
> `data/world/clone_lib.ucl`（12 颗仙丹补 `eat` 动词 + `effect.kind = "gift"`；新增
> `perwan`/`kardan`/`youthdan`）、`test/kantele/item/effect/gift_test.exs`（22 tests）。
> 脚本：`scripts/tmp/gift_pills_apply.py`（幂等；备份 `c:/files/git/bak/gift_pills_1797881186_10141/`）。

## 2. 任务清单

| ID | 任务 | 优先级 | 验收标准 | 状态 |
|----|------|--------|----------|------|
| G1 | `data/world/clone_lib.ucl`：为 12 颗天赋仙丹补齐 `only_do_effect` + `effect = { kind = "gift", type = "...", point = N, name = "先天…", msg = "..." }`，并把 `eat` 加入 `verbs`（与 `naobaijin` 同写法） | P1 | 12 个物品 meta 含完整 gift 参数，逐项与 LPC `set(...)` 一致；`validate_ucl.py data/world/clone_lib.ucl` 通过 | ✅ 已完成（2026-12-21） |
| G2 | 新增 `lib/kantele/item/effect/gift.ex`：实现 `clone/fam/gift/gift.c::do_effect(me)` 全流程（`env/no_gift` 拒绝、特技加成、vision、计数、随机成败、属性 +1、消耗） | P1 | 逐行对齐 LPC 顺序与文案；纯函数返回 `{character, messages}`；随机源可注入以便测试 | ✅ 已完成（2026-12-21） |
| G3 | `data/world/clone_lib.ucl` 补 `perwan`/`kardan`/`youthdan` 三个物品（转换自 LPC 源），并实现各自 `do_effect`（萦香丸 per、福缘丹 kar、驻颜丹 `special_skill/youth`） | P1 | 三件物品 id `clone_lib:{perwan,kardan,youthdan}` 存在；效果与 LPC 逐行一致 | ✅ 已完成（2026-12-21） |
| G4 | `EatCommand`：`only_do_effect` 物品不受 `verbs` 含 `eat` 的限制（对齐 LPC `eat.c`）；接入 `effect.kind == "gift"` / `"perwan"` / `"kardan"` / `"youthdan"` 分派 | P1 | `eat <仙丹>` 对 verbs 无 `eat` 的 only_do_effect 物品可执行；非 only_do_effect 物品仍按 verbs 判定 | ✅ 已完成（2026-12-21） |
| G5 | 测试：`test/kantele/item/effect/gift_test.exs` + `test/kantele/character/eat_command_test.exs` 增补 | P1 | 覆盖：no_gift 拒绝、10 颗上限「好象没什么效果」、失败文案、成功文案+属性 +1、特技加成四档、per/kar/youth 呕吐分支、消耗与销毁 | ✅ 已完成（2026-12-21） |

## 3. 实现细节

### 3.1 `gift.c::do_effect(me)` 逐行映射（G2）

LPC 原文顺序：

```c
point = query("gift_point");
if (is_sub(query("gift_type"), me->query("env/no_gift")))
    return notify_fail("你设置了不服用" + query("gift_name") + "(" + query("gift_type") + ")类仙丹，如需服用请取消限制。\n");
if (me->query("special_skills/emperor")) point += 25;
if (me->query("special_skill/queen"))  point += 20;
if (me->query("special_skills/lonely")) point += 15;
if (me->query("special_skill/lucky"))  point += 10;
message_vision("$N一仰脖，吞下了一" + base_unit + name() + "。\n", me);
me->add("gift/" + gift_type + "/all", 1);
me->add("gift/gift_all", 1);
if (me->query("gift/" + gift_type + "/all") > 10)
    tell_object(me, "你觉得这药好象没什么效果。\n");
else if (random(100) >= point) {
    tell_object(me, HIR "不过你觉得这药好像没起到什么作用。\n");
    me->add("gift/" + gift_type + "/fail", 1);
} else {
    tell_object(me, query("gift_msg"));
    tell_object(me, HIC "你的" + gift_name + "永久增加一点。\n");
    me->add("gift/" + gift_type + "/succeed", 1);
    me->add(gift_type, 1);
}
add_amount(-1); if (query_amount() < 1) destruct(this_object());
```

- **计数存储**：`character.meta.marks`（落盘 `character_metadata.marks`，与 LPC dbase
  `query("gift/str/all")` 等价、跨登持久），键名 `gift/<type>/all|fail|succeed`、`gift/gift_all`。
- **属性 +1**：`character.meta.stats.<type>`（`str`/`int`/`con`/`dex`，见 `Stats` struct）。
- **特技判定**：`Kantele.Character.SpecialSkills.owned?/2`（`emperor`/`queen`/`lonely`/`lucky`）。
  注：EX 现有特技授予路径只授予 `lucky` 等（`BornPlayer` 池），`emperor` 在 `Room` 有读取点；
  `queen`/`lonely` 无授予路径（LPC 亦非 `/kungfu/special/` 下文件），判定照写不影响现状。
- **`env/no_gift`**：`character.meta.env["no_gift"]`（`setenv` 写入的是字符串键）；
  `is_sub(gift_type, env/no_gift)` = 子串包含判定。
- **`random(100)`**：`Kantele.Random` 或注入 `:rand` 以便测试固定结果。
- **消耗**：`COMBINED_ITEM` 的 `add_amount(-1)`；EX 物品实例按单件处理，直接移除实例。

### 3.2 12 颗天赋仙丹参数（G1，逐项自 LPC 源）

| item id | name | unit | type | point | gift_name | gift_msg |
| --- | --- | --- | --- | --- | --- | --- |
| `clone_lib:str1` | 神力丸 | 颗 | str | 50 | 先天膂力 | 突然间你只觉双臂几乎爆裂，充满了力量。 |
| `clone_lib:str2` | 白虎赐元丹 | 颗 | str | 70 | 先天膂力 | 同上 |
| `clone_lib:str3` | 蚩尤诛元仙丹 | 颗 | str | 85 | 先天膂力 | 同上 |
| `clone_lib:int1` | 增慧丹 | 颗 | int | 50 | 先天悟性 | 突然间你只觉灵台处一片空明，舒泰无比。 |
| `clone_lib:int2` | 青龙炼睿丹 | 颗 | int | 70 | 先天悟性 | 同上 |
| `clone_lib:int3` | 神恩通慧仙丹 | 颗 | int | 85 | 先天悟性 | 同上 |
| `clone_lib:con1` | 壮骨粉 | 包 | con | 50 | 先天根骨 | 突然你浑身骨骼响个不停，但随即又平和了下来。 |
| `clone_lib:con2` | 玄武铸骨丹 | 颗 | con | 70 | 先天根骨 | 同上 |
| `clone_lib:con3` | 洗髓再造仙丹 | 颗 | con | 85 | 先天根骨 | 同上 |
| `clone_lib:dex1` | 福寿膏 | 块 | dex | 50 | 先天身法 | 突然你只觉全身轻飘飘的，有股腾云驾雾的感觉。 |
| `clone_lib:dex2` | 朱雀玲珑丹 | 颗 | dex | 70 | 先天身法 | 同上 |
| `clone_lib:dex3` | 破阳无极仙丹 | 颗 | dex | 85 | 先天身法 | 同上 |

（LPC 源里名字带 ANSI 颜色码，UCL 已去色；`base_unit` 与 `unit` 同值。）

### 3.3 三件特殊仙丹（G3）

- `clone_lib:perwan` 萦香丸（unit 粒，value 10000，weight 200）：
  `message_vision("$N一仰脖，吞下了一粒" + name + "。\n")`；
  `per >= 40` → `message_vision("$N忽然“哇哇”，吐了一地。\n")` + `tell_object("你觉得嘴里非常的苦。\n")`；
  否则 `tell_object(HIG "你发觉你的容貌变得漂亮多了。\n")` + `me->add("per", 1)`；`destruct`。
- `clone_lib:kardan` 福缘丹（unit 粒，value 10000，weight 200）：
  同 vision；`kar >= 30` → 呕吐；否则 `tell_object(HIG "你觉得你的运气开始好起来了。\n")` + `kar + 1`；`destruct`。
- `clone_lib:youthdan` 驻颜丹（unit 粒，value 1000000，weight 200）：
  同 vision；`special_skill/youth` → 呕吐；否则 `tell_object(HIG "你感觉自己的身体有了莫名其妙的变化。\n")` +
  `me->set("special_skill/youth", 1)`；`destruct`。
  （EX 特技形状：`attributes["special_skills"]["youth"] = true` + `meta.env[:special_skills]` 镜像，
  见 `BornPlayer.grant/2`。）

## 4. 验收标准

1. `mix compile` 无新增错误/警告。
2. `python scripts/validate_ucl.py data/world/clone_lib.ucl` 通过。
3. `mix format --check-formatted`（改动文件）通过。
4. 定向测试：`gift_test.exs` + `eat_command_test.exs` 全绿（seed 0/1/2）。
5. 相邻测试：`story_*_test.exs`、`item_*_test.exs`、`milestone_gifts` 相关无新增失败。
6. 不自行跑全量回归（AGENTS.md §0.4），登记 `docs/待全量回归清单.zh-CN.md`。

## 5. 已决议差异（不做）

| 差异 | 说明 |
| --- | --- |
| `query_autoload()` 仙丹数量自动读档 | LPC `gift.c` 的 `query_autoload` 用于登录自动恢复叠放数量；EX 物品实例化按单件处理，不建模 `COMBINED_ITEM` 的 amount 叠放（与其它叠放物品同一口径），记为既有差异 |
| `log_file` 类日志 | LPC 该文件无 `log_file` 调用；无需对应 |
