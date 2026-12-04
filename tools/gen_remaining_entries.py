#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1625: 收尾批次 —— 补写最后 10 位未收录 F_MASTER 师父（### 2.186-2.195）。

覆盖门派：
- 嵩山派 3：左冷禅、狄修、费彬（data/world/songshan.ucl）
- 古墓派 2：林朝英、杨过（data/world/clone_lib.ucl）
- 星宿派 1：摘星子（data/world/clone_lib.ucl）
- 无门派 ultra 4：独孤求败、葵花太监、霍山、黄裳（beijing/mingjiao/dali.ucl，独孤求败无 UCL 实体）

`set_skill` 表格来自 tools/master_skills_raw.json；`teach_skills`/`no_teach` 由脚本自动解析 UCL。

保真发现：
- 4 位 ultra 大宗师 LPC `recognize_apprentice` 全部被 `/* ... */` 注释禁用 → 不收徒、不授艺，仅 `ultra` 评价系统。
- 独孤求败（ultra/dugu.c）**在 UCL 中没有任何 characters 实体**（仅作为木剑 owner 出现）→ ex 端无该 NPC，已登记缺口 Task。
"""

import json
import re
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
BY = {e["file"]: e for e in RAW}

UCL_CACHE = {}


def ucl_text(path):
    if path not in UCL_CACHE:
        UCL_CACHE[path] = Path(path).read_text(encoding="utf-8")
    return UCL_CACHE[path]


def block_of(path, cid):
    text = ucl_text(path)
    m = re.search(r'characters\s+"' + re.escape(cid) + r'"\s*\{', text)
    if not m:
        return None
    start = m.end() - 1
    depth = 0
    for i in range(start, len(text)):
        c = text[i]
        if c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                return text[start:i + 1]
    return None


def sub_block(text, key):
    m = re.search(r"(?<![A-Za-z0-9_])" + re.escape(key) + r"\s*=\s*\{", text)
    if not m:
        return None
    start = m.end() - 1
    depth = 0
    for i in range(start, len(text)):
        c = text[i]
        if c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                return text[start + 1:i]
    return None


def parse_teach_skills(path, cid):
    blk = block_of(path, cid)
    if blk is None:
        return None
    tb = sub_block(blk, "teach")
    if tb is None:
        return None
    ts = sub_block(tb, "teach_skills")
    if ts is None:
        return None
    return [
        (m.group(1), int(m.group(2)), int(m.group(3)))
        for m in re.finditer(
            r"([A-Za-z0-9_\-]+)\s*=\s*\{\s*max\s*=\s*(\d+)\s+gongxian\s*=\s*(\d+)\s*\}", ts
        )
    ]


def parse_no_teach(path, cid):
    blk = block_of(path, cid)
    if blk is None:
        return []
    tb = sub_block(blk, "teach")
    if tb is None:
        return []
    nt = sub_block(tb, "no_teach")
    if nt is None:
        return []
    return re.findall(r'([A-Za-z0-9_\-]+)\s*=\s*"([^"]*)"', nt)


OUT = Path("tools/remaining_entries_generated.md")

# 每个 NPC 的完整数据文件（clone_lib 定义 + zone 文件 room_characters 落位）
DATA_FILES = {
    "songshan/zuo.c": '`data/world/songshan.ucl` (characters "zuo"，room `tieliang`)',
    "songshan/di.c": '`data/world/songshan.ucl` (characters "di"，room `tieliang`)',
    "songshan/fei.c": '`data/world/songshan.ucl` (characters "fei"，room `tieliang`)',
    "gumu/lin.c": '`data/world/clone_lib.ucl` (characters "gumu_lin")；落位 `data/world/gumu.ucl` room `mishi8`',
    "gumu/yang.c": '`data/world/clone_lib.ucl` (characters "gumu_yang")；落位 `data/world/gumu.ucl` room `houting`',
    "xingxiu/zhaixing.c": '`data/world/clone_lib.ucl` (characters "xingxiu_zhaixing")；落位 `data/world/xiyu.ucl` room `xxh1`',
    "ultra/dugu.c": '`data/world/huashan.ucl` (characters "ultra_dugu"，room `shandong`)',
    "ultra/kuihua.c": '`data/world/beijing.ucl` (characters "ultra_kuihua"，room `shanlu3`)',
    "ultra/huoshan.c": '`data/world/mingjiao.ucl` (characters "ultra_huoshan"，room `xuantianshi`)',
    "ultra/huang.c": '`data/world/dali.ucl` (characters "ultra_huang"，room `lushui`)',
}

NPCS = [
    dict(
        file="songshan/zuo.c", ucl_file="data/world/songshan.ucl", ucl="zuo",
        sec="2.186", sect="嵩山派 (Songshan Sect)", title="左冷禅 (Zuo Lengchan)", short="左冷禅",
        pos="嵩山铁梁（`songshan.ucl` room `tieliang`）",
        gate=[
            '- LPC `songshan/zuo.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；',
            '  门序：`shen <= -30000`（侠义高于 -30000 直接拒收：「我最看不惯你们这些侠义之士」）→ `combat_exp >= 360000` → `songshan-jian >= 160` → `songshan-xinfa >= 160`；',
            '  满足后 `command("haha")` + `command("say 孺子可教，孺子可教。今日我就收下你吧。")` + `command("recruit ...")`。',
            '  UCL `apprentice` 块对齐：`permit_recruit = true`、`no_min_shen = true`、`max_shen = -30000`、`min_exp = 360000`、`recruit_skill_order = ["songshan-jian","songshan-xinfa"]`、`min_skills = { songshan_jian = 160, songshan_xinfa = 160 }`。',
        ],
        note='> 左冷禅（嵩山派掌门，`shen_type=-1`，gen 13，class=swordsman）。**只收阴面玩家**（`max_shen = -30000`，`no_min_shen = true` 以免缺省 `min_shen=0` 把负侠义玩家全拒），另有 exp>=360000、嵩山剑法>=160、嵩山心法>=160。',
        teach_note='- UCL `teach_skills` 共 19 门：',
        inq=[],
    ),
    dict(
        file="songshan/di.c", ucl_file="data/world/songshan.ucl", ucl="di",
        sec="2.187", sect="嵩山派 (Songshan Sect)", title="狄修 (Di Xiu)", short="狄修",
        pos="嵩山铁梁（`songshan.ucl` room `tieliang`）",
        gate=[
            '- LPC `songshan/di.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；',
            '  唯一门槛：`shen >= 0`（负侠义拒收：「你这人不做好事，我嵩山派可容你不得。」）；',
            '  满足后 `command("say 既然如此，那你以后就跟着我吧。")` + `command("recruit ...")`。',
            '  UCL `apprentice` 块对齐：`permit_recruit = true`、`min_shen_deny = "你这人不做好事，我嵩山派可容你不得。"`、`accept_msg = "既然如此，那你以后就跟着我吧。"`。',
        ],
        note='> 狄修（嵩山派弟子，`shen_type=1`，gen 14，class=swordsman）。门槛仅 `shen >= 0`，是嵩山派三位中最低的一位。',
        teach_note='- UCL `teach_skills` 共 13 门：',
        inq=[],
    ),
    dict(
        file="songshan/fei.c", ucl_file="data/world/songshan.ucl", ucl="fei",
        sec="2.188", sect="嵩山派 (Songshan Sect)", title="费彬 (Fei Bin)", short="费彬",
        pos="嵩山铁梁（`songshan.ucl` room `tieliang`）",
        gate=[
            '- LPC `songshan/fei.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；',
            '  门序：`shen >= 30000` → `combat_exp >= 200000` → `songshan-jian >= 120` → `songshan-xinfa >= 100`；',
            '  满足后 `command("haha")` + `command("recruit ...")`。',
            '  UCL `apprentice` 块对齐：`permit_recruit = true`、`min_shen = 30000`、`min_exp = 200000`、`recruit_skill_order = ["songshan-jian","songshan-xinfa"]`、`min_skills = { songshan_jian = 120, songshan_xinfa = 100 }`。',
        ],
        note='> 费彬（嵩山派护法，`shen_type=1`，gen 13，class=swordsman）。嵩山三师中唯一要求**正侠义**（shen>=30000）的一位，另需 exp>=200000、嵩山剑法>=120、嵩山心法>=100。',
        teach_note='- UCL `teach_skills` 共 16 门：',
        inq=[],
    ),
    dict(
        file="gumu/lin.c", ucl_file="data/world/clone_lib.ucl", ucl="gumu_lin",
        sec="2.189", sect="古墓派 (Gumu Sect)", title="林朝英 (Lin Chaoying)", short="林朝英",
        pos="古墓密室（`gumu.ucl` room `mishi8`）",
        gate=[
            '- LPC `gumu/lin.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；',
            '  门序：师父名不得为「李莫愁」（`reject_master_name`：「我林朝英可不收那叛徒的徒弟。」）→ `int >= 35`（「我古墓派的功夫最讲一个悟字」）→ `yunv-xinjing >= 120`；',
            '  满足后 `command("say 好吧，看你也是性情中人，我就收下你这个徒弟了。")` + `command("recruit ...")`。',
            '  UCL `apprentice` 块对齐：`permit_recruit = true`、`reject_master_name = "李莫愁"`、`hard_min_int = 35`、`no_min_shen = true`、`min_skills = { yunv_xinjing = 120 }`。',
        ],
        note='> 林朝英（古墓派开山祖师，`shen_type=1`，gen 1，女性）。**不收李莫愁的徒弟**，另需 int>=35、玉女心经>=120；无侠义门槛（`no_min_shen = true`）。',
        teach_note='- UCL `teach_skills` 共 11 门（全部 `max = 320`、`gongxian = 0`）：',
        inq=[],
    ),
    dict(
        file="gumu/yang.c", ucl_file="data/world/clone_lib.ucl", ucl="gumu_yang",
        sec="2.190", sect="古墓派 (Gumu Sect)", title="杨过 (Yang Guo)", short="杨过",
        pos="古墓后厅（`gumu.ucl` room `houting`）",
        gate=[
            '- LPC `gumu/yang.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；',
            '  门序：`str >= 45`（「连玄铁剑都拿不动，怎么做我徒弟。」）→ `yunv-xinjing >= 120` → `max_neili >= 2000`；',
            '  满足后 `command("say 好吧，看你资质尚可，我就收下你这个徒弟了。")` + `command("recruit ...")`。',
            '  UCL `apprentice` 块对齐：`gate_order = "lpc_gumu_yang"`、`permit_recruit = true`、`min_str = 45`、`no_min_shen = true`、`min_skills = { yunv_xinjing = 120 }`、`min_max_neili = 2000`。',
        ],
        note='> 杨过（古墓派传人，`shen_type=1`，gen 3）。门槛为 **str>=45**（玄铁剑）、玉女心经>=120、内力上限>=2000；无侠义门槛。',
        teach_note='- UCL `teach_skills` 共 18 门（`max` 340–390、`gongxian = 0`）：',
        inq=[],
    ),
    dict(
        file="xingxiu/zhaixing.c", ucl_file="data/world/clone_lib.ucl", ucl="xingxiu_zhaixing",
        sec="2.191", sect="星宿派 (Xingxiu Sect)", title="摘星子 (Zhai Xingzi)", short="摘星子",
        pos="星宿海（`xiyu.ucl` room `xxh1`）",
        gate=[
            '- LPC `xingxiu/zhaixing.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit`**；',
            '  唯一门槛：`shen <= 0`（正侠义拒收：「老仙最讨厌你们这些正道中人，你还是回去吧！」）；',
            '  满足后 `command("say 好吧，我就收下你了。")` + `welcome(ob)` + `command("recruit ...")`。',
            '  UCL `apprentice` 块对齐：`permit_recruit = true`、`no_min_shen = true`、`max_shen = 0`、`accept_msg = "好吧，我就收下你了。"`。',
        ],
        note='> 摘星子（星宿派弟子，`shen_type=-1`，gen 2，class=fighter）。**只收非正侠义玩家**（`max_shen = 0`），无经验/技能门槛，是星宿派最易拜的师父。',
        teach_note='- UCL `teach_skills` 共 18 门（`max` 120–140、`gongxian = 0`）：',
        inq=[
            ('炼心弹', '`give_item`（`xiyu:lianxindan`，`count = dan_count`、`family="星宿派"`）'),
            ('秘籍', '`give_item`（`clone_lib:throw_book`，`count = book_count`、`family="星宿派"`）'),
            ('天山器法', '`give_item`（`clone_lib:throw_book`，`count = book_count`、`family="星宿派"`）'),
            ('如蛆附骨', '`sect_master_grant`（`tianshan-zhang/fugu`、`max_shen=-2200`、`min_gongxian=80`）'),
            ('冰雪纷飞', '`sect_master_grant`（`tianshan-zhang/xue`、`max_shen=-22000`、`min_gongxian=80`）'),
            ('满天花雨', '`sect_master_grant`（`feixing-shu/hua`、`max_shen=-5500`、`min_gongxian=400`）'),
            ('锁魂势', '`sect_master_grant`（`chanhun-suo/suo`、`max_shen=-6500`、`min_gongxian=400`）'),
            ('三阴毒爪', '`sect_master_grant`（`sanyin-wugongzhao/zhua`、`max_shen=-7000`、`min_gongxian=500`）'),
            ('腐尸毒', '`sect_master_grant`（`chousui-zhang/shi`、`max_shen=-10000`、`min_gongxian=500`）'),
        ],
    ),
    dict(
        file="ultra/dugu.c", ucl_file="data/world/huashan.ucl", ucl="ultra_dugu",
        sec="2.192", sect="无门派 (Ultra · 剑法大宗师)", title="独孤求败 (Dugu Qiubai)", short="独孤求败",
        pos="华山山洞（`huashan.ucl` room `shandong`；LPC startroom `/d/huashan/shandong`）",
        gate=[
            '- LPC `ultra/dugu.c` **无 `attempt_apprentice`**（`attempt_apprentice: null`），不参与常规拜师流程。',
            '  LPC `recognize_apprentice(object me, string skill)` **整段被 `/* ... */` 注释禁用**：原逻辑要求 `character == "狡黠多变"`、`ultrap(me)`（大宗师）、技能 < 180、`never-defeated` 需先置 `can_learn/dugu/never-defeated` —— 已全部失效。',
            '  **UCL 实现**：`characters "ultra_dugu"` 位于 zone 文件 `data/world/huashan.ucl`（startroom `/d/huashan/shandong`），与 LPC 一致**不放 `apprentice` / `teach` 块**；`ask_handler = "Kantele.NPC.Ultra"`、`ultra { category = "weapon", opinion_type = "兵器功夫", opinions = ["sword","blade","staff","hammer","club","whip","dagger"] }`。`clone_lib.ucl` / `liuxi.ucl` 仅以木剑 `owner = "独孤求败"` 引用，属物品归属、非角色实体。',
        ],
        note='> 独孤求败（剑魔，无 `create_family`，`shen_type=1`）。**不收徒、不授艺**（`recognize_apprentice` 已注释禁用）。LPC 独有：`accept_kill` 要求 `combat_exp >= 500000`，否则一掌打昏；`ask_opinion` 走「大宗师评价」系统。',
        teach_note=None,
        inq_intro='- `teach_pfm` 为 []；`inquiry` 为 7 条纯文本（UCL `inquiries`，均无门槛），另有大宗师评价系统：',
        inq=[
            ('独孤九剑', '纯文本（剑意非剑招）'),
            ('剑意', '纯文本（剑招为形、剑意为神，笔录于「独孤九剑残本」）'),
            ('空室', '纯文本（华山山洞峭壁、六锁机关）'),
            ('锁', '纯文本（六把火炬点燃即开锁）'),
            ('无招胜有招', '纯文本（「那就是独孤九剑的最高境界！」）'),
            ('独孤九剑残本', '纯文本（拿来残本可传其精妙）'),
            ('武学修养', '纯文本（martial-cognize 乃武术大义）'),
            ('评价', '`ultra` 评价系统（`ask_handler = "Kantele.NPC.Ultra"`，`calc_mode = "action"`，需持兵器）'),
        ],
    ),
    dict(
        file="ultra/kuihua.c", ucl_file="data/world/beijing.ucl", ucl="ultra_kuihua",
        sec="2.193", sect="无门派 (Ultra · 轻功大宗师)", title="葵花太监 (Kuihua Taijian)", short="葵花太监",
        pos="北京山路（`beijing.ucl` room `shanlu3`；LPC startroom `/d/beijing/shanlu3`）",
        gate=[
            '- LPC `ultra/kuihua.c` **无 `attempt_apprentice`**；`recognize_apprentice` **整段注释禁用**。',
            '  UCL `characters "ultra_kuihua"`（`data/world/beijing.ucl`）**无 `apprentice` / `teach` 块**，与 LPC 一致：不收徒、不授艺。',
        ],
        note='> 葵花太监（大宗师·轻功，`shen_type=1`，title「大宗师」）。**不收徒、不授艺**；UCL 用 `ultra` 块 + `ask_handler = "Kantele.NPC.Ultra"` 提供「大宗师评价」系统。',
        teach_note=None,
        inq=[
            ('葵花宝典', '纯文本（「那是我写的一本关于轻功方面的心得，怎么，你有兴趣？」）'),
            ('武学修养', '纯文本（「学习深奥武功，没有深厚的武学修养(martial-cognize)，提也休提！」）'),
            ('评价', '`ultra` 评价系统（`ask_handler = "Kantele.NPC.Ultra"`）'),
        ],
    ),
    dict(
        file="ultra/huoshan.c", ucl_file="data/world/mingjiao.ucl", ucl="ultra_huoshan",
        sec="2.194", sect="无门派 (Ultra · 内家大宗师)", title="霍山 (Huo Shan)", short="霍山",
        pos="明教悬天石（`mingjiao.ucl` room `xuantianshi`；LPC startroom `/d/mingjiao/xuantianshi`）",
        gate=[
            '- LPC `ultra/huoshan.c` **无 `attempt_apprentice`**；`recognize_apprentice` **整段注释禁用**。',
            '  UCL `characters "ultra_huoshan"`（`data/world/mingjiao.ucl`）**无 `apprentice` / `teach` 块**，与 LPC 一致：不收徒、不授艺。',
        ],
        note='> 霍山（大宗师·内家，`shen_type=1`，title「大宗师」，class=fighter）。**不收徒、不授艺**；UCL 用 `ultra` 块 + `Kantele.NPC.Ultra` 提供评价系统。',
        teach_note=None,
        inq=[
            ('乾坤大挪移', '纯文本（「嘿，这东西乃是我中年时所创，算不得什么。」）'),
            ('武学修养', '纯文本（「好好提高自己的武学修养(martial-cognize)，到时候什么武功都如小儿科！」）'),
            ('评价', '`ultra` 评价系统（`ask_handler = "Kantele.NPC.Ultra"`）'),
        ],
    ),
    dict(
        file="ultra/huang.c", ucl_file="data/world/dali.ucl", ucl="ultra_huang",
        sec="2.195", sect="无门派 (Ultra · 拳脚大宗师)", title="黄裳 (Huang Shang)", short="黄裳",
        pos="大理泸水沿岸（`dali.ucl` room `lushui`；LPC startroom `/d/dali/lushui`）",
        gate=[
            '- LPC `ultra/huang.c` **无 `attempt_apprentice`**；`recognize_apprentice` **整段注释禁用**。',
            '  UCL `characters "ultra_huang"`（`data/world/dali.ucl`）**无 `apprentice` / `teach` 块**，与 LPC 一致：不收徒、不授艺。',
        ],
        note='> 黄裳（大宗师·拳脚，`shen_type=1`，title「大宗师」）。**不收徒、不授艺**。UCL `inquiries` 两条纯文本（九阴真经 / 武学修养），另有 `ultra` 块：`category = "unarmed"`、`opinions = ["unarmed","finger","strike","cuff","hand","claw"]`、`accept` 收集 `clone_lib:zhenjing1` / `zhenjing2`（九阴真经上下册）。',
        teach_note=None,
        inq=[
            ('九阴真经', '纯文本回答（「想不到当年我随手写的一本武学心得竟成为危害江湖的不祥之物。」）'),
            ('武学修养', '纯文本回答（「武学修养(martial-cognize)不到家，还谈什么武功呢？」）'),
            ('摄心大法', 'LPC `accept_ask` 路径：需集齐九阴真经上、下册交还 → 授 `can_perform/jiuyin-shengong/xin`；UCL 以 `ultra.msgs.skill_need_books` 呈现，ex 由 `Kantele.NPC.Ultra` 在献书达标时落地该绝招标记。'),
        ],
    ),
]


def skill_table(e, label):
    rows = [f"| {label} |", "|------|------|"]
    for s in e["set_skill"]:
        rows.append(f"| {s['skill']} | {s['level']} |")
    return "\n".join(rows)


lines = []
for meta in NPCS:
    e = BY[meta["file"]]
    lines.append(f"### {meta['sec']} {meta['sect']} — {meta['title']}")
    lines.append("")
    lines.append(f"**师父**：{meta['short']}")
    lines.append(f"**位置**：{meta['pos']}")
    if meta["file"] in DATA_FILES:
        lines.append(f'**数据文件**：{DATA_FILES[meta["file"]]}')
    elif meta["ucl"]:
        lines.append(f'**数据文件**：`{meta["ucl_file"]}` (characters "{meta["ucl"]}")')
    else:
        lines.append("**数据文件**：**UCL 无对应 `characters` 实体**（LPC 独有）")
    lines.append(f"**LPC 源码**：`/c/files/git/mud/kungfu/class/{meta['file']}`")
    lines.append("")
    lines.append("#### 加入条件 (`apprentice` 块)")
    lines.append("")
    lines.extend(meta["gate"])
    lines.append("")
    lines.append(meta["note"])
    lines.append("")
    lines.append("#### 可学习武功 (`teach_skills`)")
    lines.append("")
    if meta["teach_note"] is None:
        lines.append("- 无 `teach` 块，不开放 `teach_skills`。")
        lines.append("")
    else:
        ts = parse_teach_skills(meta["ucl_file"], meta["ucl"])
        lines.append(meta["teach_note"])
        lines.append("")
        lines.append("| 武功 | 上限 (max) | 贡献 (gongxian) |")
        lines.append("|------|-----------|-----------------|")
        for name, mx, gx in (ts or []):
            lines.append(f"| {name} | {mx} | {gx} |")
        lines.append("")
    lines.append(f"#### {meta['short']} 自身武功 (LPC `{meta['file']}`)")
    lines.append("")
    lines.append(skill_table(e, "武功 | 等级"))
    lines.append("")
    lines.append("#### 不可学习 (no_teach)")
    lines.append("")
    nt = parse_no_teach(meta["ucl_file"], meta["ucl"]) if meta["ucl"] else []
    if not nt and e["no_teach"]:
        nt = [(s, "LPC `set(\"no_teach/...\")` 确认。") for s in e["no_teach"]]
    if not nt:
        lines.append("- 无 `no_teach`。")
    else:
        for sk, msg in nt:
            lines.append(f"- `{sk.replace('_', '-')}` — {msg}")
    lines.append("")
    lines.append("#### 绝招授予 / `inquiry`")
    lines.append("")
    if not meta["inq"]:
        lines.append("- 无 `inquiry` 绝招授予，无特殊问询。")
        lines.append("")
    else:
        if meta.get("inq_intro"):
            lines.append(meta["inq_intro"])
            lines.append("")
        n = 0
        for topic, desc in meta["inq"]:
            n += 1
            lines.append(f"  {n}. `{topic}` → {desc}")
        lines.append("")
    lines.append("---")
    lines.append("")

OUT.write_text(annotate_markdown("\n".join(lines)), encoding="utf-8")
print(f"Wrote {OUT} ({len(lines)} lines)")
