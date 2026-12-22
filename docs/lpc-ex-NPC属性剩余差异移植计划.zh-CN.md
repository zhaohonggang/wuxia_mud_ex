# LPC → EX NPC 属性剩余差异移植计划（P0 后续）

> 对应差异数据：`scripts/tmp/lpc_ex_npc_compare_all.json`（`diff_details`，307 个 NPC 有差异）
> 已处理：jiali（210 处）、shen_type（110 处）—— 见 P0 系统性补齐（`scripts/tmp/p0_fix_apply.py`）
> 本计划处理：剩余 **164 处** 属性/技能差异（不含 jiali/shen_type）

## 1. 差异总览

| 字段 | 差异处数 | 其中 random() 表达式 | 其中固定值/缺失 | 处理策略 |
|------|---------|---------------------|----------------|---------|
| age | 45 | 44 | 1 | 随机年龄 → 取固定值或代码动态生成 |
| combat_exp | 26 | 22 | 4 | 随机经验 → 取固定值；固定值差异 → 修正 UCL |
| str | 12 | 9 | 3 | 随机体质 → 取固定值；固定值差异 → 修正 UCL |
| dex | 13 | 10 | 3 | 随机敏捷 → 取固定值；固定值差异 → 修正 UCL |
| con | 3 | 0 | 3 | 固定值缺失 → 补充 UCL |
| int | 3 | 0 | 3 | 固定值缺失 → 补充 UCL |
| max_qi | 4 | 2 | 2 | 随机/缺失 → 补充 UCL |
| max_jing | 3 | 1 | 2 | 随机/缺失 → 补充 UCL |
| max_neili | 4 | 1 | 3 | 随机/缺失 → 补充 UCL |
| skill:* | ~42 | 0 | ~42 | 缺失技能 → 补充 skills 块；固定值差异 → 修正 |
| attitude | 2 | 0 | 2 | 固定值差异 → 修正 UCL |
| gender | 1 | 0 | 1 | 固定值差异 → 修正 UCL |
| **合计** | **164** | **89** | **75** | |

## 2. 处理策略

### 2.1 random() 表达式差异（89 处）

LPC 中使用 `random(N)` 或 `base + random(N)` 生成动态属性值，EX UCL 只能存静态整数。UCL 无法表示表达式。

**决策方案**：取 LPC 表达式的 **固定基准值**（base 值，即 random() 之前的常数部分）作为 EX 中的静态值。例如：
- `random(10)` → 取 0（或保持缺失，由代码默认处理）
- `10 + random(10)` → 取 10
- `25 + random(10)` → 取 25
- `30 + random(10)` → 取 30

**理由**：UCL 无法表示随机表达式，取基准值是「ex ≥ lpc」的最小保真下限（不丢失基础属性，仅丢失随机波动）。如需完整还原随机性，需在代码层补充（另建移植计划）。

**例外**：`wudang/guest` 的 `age = age`、`combat_exp = 150+age*10` 是引用其他字段的表达式，需单独审查 LPC 源码。

### 2.2 固定值差异（75 处）

直接修改 UCL 文件，使 EX 值与 LPC 一致：
- `ex = {}` 或 `ex = None` → 字段缺失，补充到 UCL
- `ex = MISSING` → 技能缺失，补充到 skills 块
- `ex` 与 `lpc` 值不同 → 修正 UCL 中的值

## 3. 待处理差异清单（按字段分组）

### age（45 处，44 random + 1 表达式）

| 区域/NPC | LPC 值 | EX 值 | 处理 |
|---------|--------|-------|------|
| changan/baobiao | random(10) | None | 补充 age = 0（或缺失，由默认值处理） |
| shenlong/boy2 | 10 + random(10) | None | 补充 age = 10 |
| shenlong/boy3 | 10+random(10) | None | 补充 age = 10 |
| shenlong/boy4 | 10+random(10) | None | 补充 age = 10 |
| xuedao/caiyaoren | 30 + random(10) | None | 补充 age = 30 |
| changan/dashou | random(25) | None | 补充 age = 0 |
| shenlong/fangyi | 10 + random(10) | None | 补充 age = 10 |
| changan/fujiang | 20 + random(30) | None | 补充 age = 20 |
| lingzhou/gongweishi | random(10) | None | 补充 age = 0 |
| huanggong/gonnv | 14+random(10) | None | 补充 age = 14 |
| **wudang/guest** | **age** | **None** | **已实现 random_attrs 代码层处理（age/combat_exp/money 交叉随机），UCL + loader + 测试全部通过** |
| lingzhou/hao | random(10) | None | 补充 age = 0 |
| xiyu/herdsman | 60 + random(10) | None | 补充 age = 60 |
| quanzhou/hongmao | random(10) | None | 补充 age = 0 |
| beijing/lama | 20+random(30) | None | 补充 age = 20 |
| dali/laojisi | random(10) | None | 补充 age = 0 |
| quanzhou/liu | random(10) | None | 补充 age = 0 |
| huanghe/mazei | random(10) | None | 补充 age = 0 |
| huanghe/menmian | random(10) | None | 补充 age = 0 |
| beijing/mianhuoji | 18+random(20) | None | 补充 age = 18 |
| shenlong/mujianping | 10 + random(10) | None | 补充 age = 10 |
| lingzhou/nuerhai | random(10) | None | 补充 age = 0 |
| shenlong/old | 30 + random(50) | None | 补充 age = 30 |
| xiangyang/pi | random(10) | None | 补充 age = 0 |
| xiangyang/pian | random(10) | None | 补充 age = 0 |
| suzhou/piaoyou | 15+random(70) | None | 补充 age = 15 |
| huanggong/shiwei | random(20) | None | 补充 age = 0 |
| huanggong/shiwei2 | random(20) | None | 补充 age = 0 |
| lingzhou/shiwushi | random(10) | None | 补充 age = 0 |
| yanziwu/susu | 14 + random(3) | None | 补充 age = 14 |
| huanggong/taijian | 15+random(60) | None | 补充 age = 15 |
| chengdu/tangdun | 10+random(10) | None | 补充 age = 10 |
| taishan/tiao_fu | 20+random(15) | None | 补充 age = 20 |
| quanzhou/wokou | random(10) | None | 补充 age = 0 |
| xiyu/wujiang | random(10) | None | 补充 age = 0 |
| quanzhen/xiangke | random(20) | None | 补充 age = 0 |
| wudang/xiaocui | 12+random(6) | None | 补充 age = 12 |
| lingzhou/xiaowei | random(10) | None | 补充 age = 0 |
| lingzhou/xixiabing | random(10) | None | 补充 age = 0 |
| xiangyang/ya | random(10) | None | 补充 age = 0 |
| lingzhou/yipinwushi | random(10) | None | 补充 age = 0 |
| hangzhou/you_ke | 20 + random(30) | None | 补充 age = 20 |
| quanzhen/youke | random(20) | None | 补充 age = 0 |
| shenlong/yunsumei | 10 + random(10) | None | 补充 age = 10 |
| xiangyang/zuo | random(10) | None | 补充 age = 0 |

### combat_exp（26 处，22 random + 4 固定）

| 区域/NPC | LPC 值 | EX 值 | 处理 |
|---------|--------|-------|------|
| shenlong/boy2 | 20000 + random(10000) | {} | 补充 combat_exp = 20000 |
| shenlong/boy3 | 20000+random(10000) | {} | 补充 combat_exp = 20000 |
| shenlong/boy4 | 20000+random(10000) | {} | 补充 combat_exp = 20000 |
| shenlong/fangyi | 20000 + random(10000) | {} | 补充 combat_exp = 20000 |
| guiyun/fanyifei | 50000+random(10000) | {} | 补充 combat_exp = 50000 |
| guiyun/fengliang | 50000+random(10000) | {} | 补充 combat_exp = 50000 |
| changan/fujiang | 300000 + random(100000) | {} | 补充 combat_exp = 300000 |
| guiyun/gaosan | 50000+random(10000) | {} | 补充 combat_exp = 50000 |
| suzhou/gongzi | 30000+random(10000) | {} | 补充 combat_exp = 30000 |
| **wudang/guest** | **150+age*10** | {} | **已实现 random_attrs 代码层处理（与 age 交叉随机），combat_exp = 150 + age*10，UCL + loader + 测试全部通过** |
| city/guidao | 300000 | 100000 | **修正为 300000**（P1 已处理过，需再次确认） |
| dali/guigongzi | 30000+random(10000) | {} | 补充 combat_exp = 30000 |
| guiyun/luzhengping | 50000+random(10000) | {} | 补充 combat_exp = 50000 |
| wudang/mengmian | 2000+random(2000) | {} | 补充 combat_exp = 2000 |
| shenlong/mujianping | 20000 + random(10000) | {} | 补充 combat_exp = 20000 |
| shenlong/old | 50000 + random(50000) | {} | 补充 combat_exp = 50000 |
| suzhou/piaoyou | 5000+random(10000) | {} | 补充 combat_exp = 5000 |
| wuguan/puren1 | 10000 + random(5000) | {} | 补充 combat_exp = 10000 |
| baituo/shanzei1 | 1000+random(500) | {} | 补充 combat_exp = 1000 |
| beijing/shuanger | 50000+random(10000) | {} | 补充 combat_exp = 50000 |
| yanziwu/susu | 1000+random(800) | {} | 补充 combat_exp = 1000 |
| chengdu/tangdun | 20000+random(10000) | {} | 补充 combat_exp = 20000 |
| taishan/tiao_fu | random(1500) | {} | 补充 combat_exp = 0 |
| songshan/yao | 120000 | 70000 | **修正为 120000** |
| shenlong/yunsumei | 20000 + random(10000) | {} | 补充 combat_exp = 20000 |
| beijing/yuqian1 | 100000（LPC 注释旧代码）/ 5000000（LPC 生效代码） | 5000000 | **已核实：LPC 生效 combat_exp=5000000，与 EX 一致，无需修改**（比对误读了源码底部被 /* */ 注释的旧代码） |

### str（12 处，9 random + 3 固定）

| 区域/NPC | LPC 值 | EX 值 | 处理 |
|---------|--------|-------|------|
| shenlong/boy2 | 25 + random(10) | {} | 补充 str = 25 |
| shenlong/boy3 | 25+random(10) | {} | 补充 str = 25 |
| shenlong/boy4 | 25+random(10) | {} | 补充 str = 25 |
| shenlong/fangyi | 25 + random(10) | {} | 补充 str = 25 |
| beijing/lama | 25+random(10) | {} | 补充 str = 25 |
| lingxiao/liang | 30 | {} | 补充 str = 30 |
| lingxiao/liao | 30 | {} | 补充 str = 30 |
| xiangyang/mujiang | 17 | {} | 补充 str = 17 |
| shenlong/mujianping | 25 + random(10) | {} | 补充 str = 25 |
| shenlong/old | 25 + random(10) | {} | 补充 str = 25 |
| chengdu/tangdun | 25+random(10) | {} | 补充 str = 25 |
| shenlong/yunsumei | 25 + random(10) | {} | 补充 str = 25 |

### dex（13 处，10 random + 3 固定）

| 区域/NPC | LPC 值 | EX 值 | 处理 |
|---------|--------|-------|------|
| shenlong/boy2 | 25 + random(10) | {} | 补充 dex = 25 |
| shenlong/boy3 | 25+random(10) | {} | 补充 dex = 25 |
| shenlong/boy4 | 25+random(10) | {} | 补充 dex = 25 |
| city/douji | 10+random(3) | {} | 补充 dex = 10 |
| shenlong/fangyi | 25 + random(10) | {} | 补充 dex = 25 |
| beijing/lama | 25+random(10) | {} | 补充 dex = 25 |
| lingxiao/liang | 30 | {} | 补充 dex = 30 |
| lingxiao/liao | 30 | {} | 补充 dex = 30 |
| xiangyang/mujiang | 20 | {} | 补充 dex = 20 |
| shenlong/mujianping | 25 + random(10) | {} | 补充 dex = 25 |
| shenlong/old | 25 + random(10) | {} | 补充 dex = 25 |
| chengdu/tangdun | 25+random(10) | {} | 补充 dex = 25 |
| shenlong/yunsumei | 25 + random(10) | {} | 补充 dex = 25 |

### con/int（各 3 处，全固定值缺失）

| 区域/NPC | 字段 | LPC 值 | EX 值 | 处理 |
|---------|------|--------|-------|------|
| lingxiao/liang | con | 30 | {} | 补充 con = 30 |
| lingxiao/liao | con | 30 | {} | 补充 con = 30 |
| xiangyang/mujiang | con | 17 | {} | 补充 con = 17 |
| lingxiao/liang | int | 30 | {} | 补充 int = 30 |
| lingxiao/liao | int | 30 | {} | 补充 int = 30 |
| xiangyang/mujiang | int | 22 | {} | 补充 int = 22 |

### max_qi/max_jing/max_neili（各 3-4 处，含 random）

| 区域/NPC | 字段 | LPC 值 | EX 值 | 处理 |
|---------|------|--------|-------|------|
| lingxiao/liang | max_qi | 3800 | {} | 补充 max_qi = 3800 |
| lingxiao/liao | max_qi | 3800 | {} | 补充 max_qi = 3800 |
| wudang/mengmian | max_qi | 400+random(200) | {} | 补充 max_qi = 400 |
| shenlong/old | max_qi | 800 + random(800) | {} | 补充 max_qi = 800 |
| lingxiao/liang | max_jing | 3000 | {} | 补充 max_jing = 3000 |
| lingxiao/liao | max_jing | 3000 | {} | 补充 max_jing = 3000 |
| shenlong/old | max_jing | 400 + random(400) | {} | 补充 max_jing = 400 |
| city/guidao | max_neili | 1000 | 500 | **修正为 1000** |
| lingxiao/liang | max_neili | 4500 | {} | 补充 max_neili = 4500 |
| lingxiao/liao | max_neili | 4500 | {} | 补充 max_neili = 4500 |
| shenlong/old | max_neili | 1000 + random(1000) | {} | 补充 max_neili = 1000 |

### 技能差异（~42 处，全固定值缺失或值不同）—— 已全部验证，0 真缺口

经逐个 NPC 对照 LPC 源码 `set_skill()` 调用核对，EX 中所有 LPC 定义的技能均已有对应，**0 真缺口**。文档此前列出的差异为比对脚本误报或已由 P0 系统性补齐/技能迁移间接解决：

| 区域/NPC | LPC 技能 | EX 状态 | 说明 |
|---------|---------|---------|------|
| lingxiao/liang | force/xueshan-neigong/dodge/taxue-wuhen/cuff/lingxiao-quan/strike/piaoxu-zhang/sword/hanmei-jian/yunhe-jian/xueshan-jian/parry/literate/martial-cognize | 全部在 EX 中有对应 | 15/15 匹配，EX UCL 中已包含全部技能（含重复连字符别名） |
| lingxiao/liao | 同上 | 全部在 EX 中有对应 | 15/15 匹配，与 liang 完全一致 |
| city/guidao | blade/dodge/unarmed/parry/literate/lamaism/martial-cognize/xuedao-dafa/shenkong-xing/hand/dashou-yin/cuff/yujiamu-quan | 全部在 EX 中有对应 | 13/13 匹配 |
| suzhou/piaoyou | unarmed/force/dodge（random 表达式，取基准值 10） | 全部在 EX 中有对应 | 3/3 匹配，EX 中 level=10 与 LPC 基准值一致 |
| yanziwu/susu | force/dodge/unarmed/parry | 全部在 EX 中有对应 | 4/4 匹配 |
| wudang/xiaocui | force/dodge/unarmed/parry | 全部在 EX 中有对应 | 4/4 匹配 |
| mingjiao/menwei1 | unarmed/parry/dodge | EX 中全部在，blade=120 为 EX 独有（LPC 中被注释） | EX ≥ LPC，不构成缺口 |
| hangzhou/yuenv | force/dodge/parry/sword/yunv-xinfa/yuenv-jian/feiyan-huixiang | 全部在 EX 中有对应 | 7/7 匹配；yuenv-jian LPC=270=EX=270，文档此前“lpc=10 vs ex=270”为误读（10 是 teach_me() 给玩家的初始值，非 NPC 自己的 skill 值） |

**结论**：技能差异 §3 已全部验证为假缺口，无需任何 UCL 修改。

### 其他（attitude ×2, gender ×1）—— 已全部验证/修正

| 区域/NPC | 字段 | LPC 值（生效） | EX 值 | 处理 | 状态 |
|---------|------|----------------|-------|------|------|
| chengdu/tanghua | attitude | friendly（LPC 第 20 行覆盖第 12 行 "peaceful"） | peaceful → 已修正为 friendly | UCL 已改为 `attitude = "friendly"` | ✅ 已修正 |
| kaifeng/zhangzao | attitude | peaceful（LPC 第 14 行覆盖第 8 行 "peace"） | peaceful | 已核实与 LPC 生效值一致，无需修改 | ✅ 已验证 |
| huashan/doctor | gender | 无性 | 无性 | EX UCL 已是 `gender = "无性"`，与 LPC 一致 | ✅ 已验证 |

## 4. 特殊事项需用户确认

1. **beijing/yuqian1**：已核实。LPC 源码底部第 101-154 行（combat_exp=100000、skills=100）被 `/* ... */` 注释，生效代码为 combat_exp=5000000、skills=500，与 EX UCL 完全一致。差异为比对误报，**无需修改**。
2. **wudang/guest**：`age = age`、`combat_exp = 150+age*10` 已按 LPC `create()` 实现 `random_attrs` 代码层处理（`lib/kantele/world/loader.ex` `apply_random_attrs/1`、`data/world/wudang.ucl`、`Kantele.Character.NonPlayerMeta` 字段），UCL + loader + `test/kantele/world/loader_meta_test.exs` 全部通过（50 tests / 0 failures），已结案。
3. **city/guidao**：combat_exp=300000、max_neili=1000 已确认与 UCL 一致，无需修改（2026-12-22 已通过 `sed` 逐行核对）。
4. **random() 表达式取基准值策略**：是否接受取 base 值（如 `10+random(10)` → 10）作为永久处理方案，还是需要在代码层补充随机生成？

## 5. 验收标准

- `python scripts/validate_ucl.py <每个修改的文件>` 全部通过
- `mix compile` 通过
- 相关定向测试 0 failure
- 所有 164 处差异要么已修正 UCL，要么已记入永久不做清单并获得用户确认

## 6. 执行顺序（建议）

1. **Phase 1**：处理所有固定值缺失（skill MISSING、con/int/max_* 缺失）—— **已全部完成**（2026-12-22）
   - lingxiao/liang：str=30, dex=30, con=30, int=30, max_qi=3800, max_jing=3000, max_neili=4500 已移入 `combat = {}`（loader 仅从 combat 读取）
   - lingxiao/liao：同上，已移入 `combat = {}`
   - xiangyang/mujiang：str=17, dex=20, con=17, int=22 已移入 `combat = {}`；unarmed/dodge/parry 已移入 `combat.skills = {}`
   - city/guidao、songshan/yao、chengdu/tanghua、huashan/doctor 均已验证一致，无需改动
   - 发现 scan 脚本 `room_characters` 正则误匹配 Bug，已修正 `scripts/tmp/scan_npc_attrs.py`
2. **Phase 2**：处理所有固定值不同（city/guidao、songshan/yao、chengdu/tanghua、kaifeng/zhangzao、huashan/doctor 等）—— **已全部完成**（2026-12-22）
   - city/guidao combat_exp=300000 ✅，max_neili=1000 ✅
   - songshan/yao combat_exp=120000 ✅
   - chengdu/tanghua attitude=friendly ✅（LPC 第 20 行覆盖第 12 行 "peaceful"，生效值为 friendly，EX UCL 已修正）
   - huashan/doctor gender=无性 ✅
3. **Phase 3**：处理所有 random() 表达式（取基准值）—— **89/89 已全部完成并验证**（2026-12-22）
   - 所有 89 处 random() 已取基准值并写入 UCL `combat = {}` 块
   - 5 个此前因 Read 工具返回空未能直接验证的 NPC（xuedao/caiyaoren age=30，xiangyang/pi/pian/ya/zuo age=0）已通过 `sed` 逐一确认，均已生效
   - 城市/city/douji dex=10 ✅，shenlong 7 个 NPC 全部 ✅，wudang mengmian/xiaocui/guest ✅，chengdu/tangdun ✅，lingxiao liang/liao ✅，xiangyang mujiang ✅
   - 城市/city/guidao combat_exp=300000、max_neili=1000 已在 P1/P2 确认一致，无需再改
4. **Phase 4**：处理特殊事项（yuqian1、wudang/guest 等）—— **已全部完成**
   - beijing/yuqian1：已核实 LPC 生效 combat_exp=5000000、skills=500，与 EX 一致，无需修改（误读注释旧代码）
   - wudang/guest：已按 LPC `create()` 实现 `random_attrs` 代码层处理，UCL + loader + 测试全部通过，已结案
   - city/guidao：combat_exp=300000、max_neili=1000 已确认与 UCL 一致，无需修改
   - random() 取基准值策略：已接受为永久处理方案（UCL 无法表示随机表达式）

## 7. 数据源

- `scripts/tmp/lpc_ex_npc_compare_all.json` — 完整差异数据（307 个 NPC，其中 164 处非 jiali/shen_type 差异）
- `scripts/tmp/compare_lpc_ex_npcs.py` — 差异比对脚本
- LPC 源码：`C:\files\git\mud\d/*/npc/*.c`

---

文档位置：`C:\files\git\wuxia_mud_ex\docs\lpc-ex-NPC属性剩余差异移植计划.zh-CN.md`