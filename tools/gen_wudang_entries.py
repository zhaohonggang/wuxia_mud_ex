#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1623: render 武当派 8 undocumented F_MASTER NPCs into doc-ready markdown (### 2.178-2.185).

源数据：
- tools/master_skills_raw.json —— `set_skill`（自身武功）表格零手抄。
- data/world/clone_lib.ucl —— `teach.teach_skills` / `no_teach` 由脚本自动解析，避免手抄误差。
- LPC `C:/files/git/mud/kungfu/class/wudang/*.c` —— `attempt_apprentice` 门序与逐字文案（手写叙述）。

重要保真发现（不自动修正，仅如实记录）：
1. `honghua/lu.c` 陆菲青：LPC `create_family("武当派", 17, "掌门")`，但 UCL `teach.family = "红花会"`、
   `apprentice { family = "红花会" deny_all = true }`；LPC `attempt_apprentice` 亦为无条件拒收
   （「我不收徒，若要拜师你直接去武当山好了。」）。源数据门派归属不一致，本条按 JSON family=武当派 归入本批，
   但正文标注 UCL/红花会 归属。
2. `wudang/guxu.c`、`wudang/shan.c`、`wudang/xi.c`、`wudang/yin.c` 四位的 LPC 均有自定义
   `attempt_apprentice`，但 UCL `characters` 块**缺 `apprentice` 块** → ex 端拜师行为与 LPC 不一致，
   已登记缺口 Task（见正文标注）。
3. `wudang/yan.c` 的 `attempt_apprentice(object me)` 形参名为 `me`（非 `ob`），
   导致 tools/master_skills_raw.json 误判 `attempt_apprentice: null`；LPC 与 UCL 实际都有完整门控。
"""

import json
import re
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
wudang = {e["file"]: e for e in RAW if e["family"] == "武当派"}
assert len(wudang) == 8, len(wudang)

UCL = Path("data/world/clone_lib.ucl").read_text(encoding="utf-8")
OUT = Path("tools/wudang_entries_generated.md")


# ---------------------------------------------------------------------------
# UCL helpers: balanced-brace block extraction + teach/no_teach parsing
# ---------------------------------------------------------------------------
def block_of(cid):
    m = re.search(r'characters\s+"' + re.escape(cid) + r'"\s*\{', UCL)
    if not m:
        return None
    start = m.end() - 1
    depth = 0
    for i in range(start, len(UCL)):
        c = UCL[i]
        if c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                return UCL[start:i + 1]
    return None


def sub_block(text, key):
    """Return inner content of `key = { ... }` inside text (brace-balanced)."""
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


def parse_teach_skills(cid):
    blk = block_of(cid)
    if blk is None:
        return None
    tb = sub_block(blk, "teach")
    if tb is None:
        return None
    ts = sub_block(tb, "teach_skills")
    if ts is None:
        return None
    out = []
    for m in re.finditer(
        r"([A-Za-z0-9_\-]+)\s*=\s*\{\s*max\s*=\s*(\d+)\s+gongxian\s*=\s*(\d+)\s*\}", ts
    ):
        out.append((m.group(1), int(m.group(2)), int(m.group(3))))
    return out


def parse_teach_family(cid):
    blk = block_of(cid)
    if blk is None:
        return None
    tb = sub_block(blk, "teach")
    if tb is None:
        return None
    m = re.search(r'family\s*=\s*"([^"]+)"', tb)
    return m.group(1) if m else None


def parse_no_teach(cid):
    blk = block_of(cid)
    if blk is None:
        return []
    tb = sub_block(blk, "teach")
    if tb is None:
        return []
    nt = sub_block(tb, "no_teach")
    if nt is None:
        return []
    return re.findall(r'([A-Za-z0-9_\-]+)\s*=\s*"([^"]*)"', nt)


# LPC set("no_teach", ...) for NPCs whose UCL block has no `teach` (shan/xi/yin).
LPC_NO_TEACH_TAIJI = [
    ("taiji-shengong", "要想学习太极神功请向张真人请教。"),
    ("taiji-jian", "太极剑必须张真人亲传。"),
    ("taiji-quan", "太极拳必须张真人亲传。"),
]


# ---------------------------------------------------------------------------
# Per-NPC metadata + hand-written narrative (LPC authoritative)
# ---------------------------------------------------------------------------
# ---------------------------------------------------------------------------
# 每个 NPC 的实际数据文件（同一角色可能同时存在于 clone_lib 模板库与 zone 文件）
# ---------------------------------------------------------------------------
DATA_FILES = {
    "honghua/lu.c": '`data/world/clone_lib.ucl` (characters "honghua_lu")；落位 `data/world/kaifeng.ucl` room `road4`（州桥）',
    "wudang/guxu.c": '`data/world/wudang.ucl` (characters "wudang_guxu"，room `sanqingdian`)、`data/world/clone_lib.ucl` (模板库同 id)',
    "wudang/mo.c": '`data/world/wudang.ucl` (characters "wudang_mo"，room `nanyanfeng`)、`data/world/clone_lib.ucl` (模板库同 id)',
    "wudang/shan.c": '`data/world/wudang.ucl` (characters "wudang_shan"，room `jiejianyan`)、`data/world/clone_lib.ucl` (模板库同 id)、`data/world/tulong.ucl` (characters "zhang"，少年张翠山，无 `apprentice`)',
    "wudang/song.c": '`data/world/wudang.ucl` (characters "wudang_song"，room `sanqingdian`)、`data/world/clone_lib.ucl` (模板库同 id)',
    "wudang/xi.c": '`data/world/wudang.ucl` (characters "wudang_xi"，room `donglang1`)、`data/world/clone_lib.ucl` (模板库同 id)',
    "wudang/yan.c": '`data/world/wudang.ucl` (characters "wudang_yan"，room `gaotai`)、`data/world/clone_lib.ucl` (模板库同 id)',
    "wudang/yin.c": '`data/world/wudang.ucl` (characters "wudang_yin"，room `caolianfang`)、`data/world/clone_lib.ucl` (模板库同 id)',
}

NPCS = [
    dict(
        file="honghua/lu.c",
        ucl="honghua_lu",
        sec="2.178",
        title="陆菲青 (Lu Feiqing)",
        short="陆菲青",
        pos="开封州桥（`kaifeng.ucl` room `road4`）；LPC 位于 `kungfu/class/honghua/lu.c`",
        gate=[
            '- LPC `honghua/lu.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit`**，直接无条件拒收：`command("sigh")` + `command("say 我不收徒，若要拜师你直接去武当山好了。")`。',
            '  UCL `characters "honghua_lu"` 的 `apprentice` 块与之一致：`family = "红花会"`、`deny_all = true`、`deny_msg = "我不收徒，若要拜师你直接去武当山好了。"`。',
            '  **数据归属异常**：LPC `create_family("武当派", 17, "掌门")` 把陆菲青记作武当派掌门，但 UCL `teach.family = "红花会"`、`apprentice.family = "红花会"`，LPC 台词亦称「若要拜师你直接去武当山好了」。本条按 JSON `family = 武当派` 归入本批，实际门派归属以红花会为准（源数据误植，不自动修正）。',
        ],
        note='> 陆菲青（绵里藏针，`shen_type=1`，`combat_exp=4000000`，age 62，class=scholar，gen 17）。**不收徒**（LPC 无条件拒收 + UCL `deny_all=true`），但对红花会弟子开放 `recognize_apprentice` 教学：`require_family="红花会"`、`require_master_ids=["chen jialuo","wuchen daozhang","zhao banshan"]`、`min_shen=50000`，仅开放 `sword`/`rouyun-jian`/`unarmed`/`xuangong-quan`/`throwing`/`furong-jinzhen` 六门，`max_skill_levels` 三项均 179。',
        teach_note='- UCL `teach.family = "红花会"`（**非武当派**），`teach_skills` 共 14 门（`gongxian` 均为 5）：',
        extra_after_teach=[
            '  `recognize` 块：`require_family = "红花会"`、`require_master_ids = ["chen jialuo", "wuchen daozhang", "zhao banshan"]`、`min_shen = 50000`、`allowed_skills = ["sword", "rouyun-jian", "unarmed", "xuangong-quan", "throwing", "furong-jinzhen"]`、`max_skill_levels = { sword = 179, unarmed = 179, throwing = 179 }`、`first_meet_mark = "can_learn/lufeiqing"`。',
        ],
    ),
    dict(
        file="wudang/guxu.c",
        ucl="wudang_guxu",
        sec="2.179",
        title="谷虚道长 (Guxu Daozhang)",
        short="谷虚道长",
        pos="武当山三清殿（`wudang.ucl` room `sanqingdian`）",
        gate=[
            '- LPC `wudang/guxu.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；',
            '  随后仅一道门槛：`shen >= 0`（负侠义拒收）；',
            '  满足后 `command("say 好吧，贫道就收下你了。即入武当门来，勿忘行善！")` + `command("recruit ...")` 收徒，**不改 class**。',
            '  **UCL 位置说明**：`apprentice` 块位于 zone 文件 `data/world/wudang.ucl`（`room_characters` 实际加载源），字段为 `gate_order = "lpc_wudang"`、`recruit_profile = "guxu"`、`permit_recruit = true`、`min_shen = 0`；`clone_lib.ucl` 的角色模板不含该块（模板非加载源，不构成缺口）。',
        ],
        note='> 谷虚道长（`shen_type=1`，`combat_exp=500000`，age 40，class=taoist，gen 3，俞莲舟弟子，主管武当俗事）。`permit_recruit` + `shen>=0` 即可拜师，是武当七侠之外门槛最低的一位。UCL 无 `teach` 块，不开放 `teach_skills`。',
        teach_note=None,
        extra_after_teach=[],
    ),
    dict(
        file="wudang/mo.c",
        ucl="wudang_mo",
        sec="2.180",
        title="莫声谷 (Mo Shenggu)",
        short="莫声谷",
        pos="武当山南岩峰（`wudang.ucl` room `nanyanfeng`）",
        gate=[
            '- LPC `wudang/mo.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；',
            '  门序：`shen >= 5000` → `wudang-xinfa >= 50` → `taoism >= 50`；',
            '  满足后 `command("say 好吧，我就收下你了。")` + `command("say 希望你能好好用功，发扬我武当精神！")` + `command("recruit ...")`，并 `set("class", "taoist")`。',
            '  UCL `apprentice` 块对齐：`gate_order = "lpc_wudang"`、`recruit_profile = "standard"`、`permit_recruit = true`、`min_shen = 5000`、`min_skills = { wudang_xinfa = 50, taoism = 50 }`、`class = "taoist"`。',
            '  逐字文案保留源数据笔误：`taoism_deny` 作「一味的练武是不可取的**做**！」（较其它武当 NPC 多一「做」字）。',
            '  **落位与门禁**：LPC `d/wudang/nanyanfeng.c`（南岩峰）`set("objects", ([ CLASS_D("wudang")+"/mo": 1 ]))`；ex `data/world/wudang.ucl` 的 `room_characters "nanyanfeng"` 已含 `{ id = characters.wudang_mo.id }`，同房间 `valid_leave` 已承载逐字门禁「莫声谷拦住你说：此处乃本派禁地，请止步。」（条件：非武当派 + 方向 `southdown` + 莫声谷在场）。',
        ],
        note='> 莫声谷（武当七侠之七，`shen_type=1`，`combat_exp=850000`，age 40，class=taoist，gen 2）。收徒门槛 shen>=5000、武当心法>=50、道学>=50，收徒后职业转 `taoist`。',
        teach_note='- UCL `teach_skills` 共 19 门（`gongxian` 多为 8，`literate` 为 5）：',
        extra_after_teach=[],
    ),
    dict(
        file="wudang/shan.c",
        ucl="wudang_shan",
        sec="2.181",
        title="张翠山 (Zhang Cuishan)",
        short="张翠山",
        pos="武当山解剑岩（`wudang.ucl` room `jiejianyan`）",
        gate=[
            '- LPC `wudang/shan.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；',
            '  门序：`int >= 30`（「你的资质还没到铁划银钩的境界，收你也是白搭。」）→ `shen >= 8000` → `wudang-xinfa >= 70` → `taoism >= 70`；',
            '  满足后 `command("say 好吧，我就收下你了。")` + `command("recruit ...")` 收徒（**不改 class**）。',
            '  **UCL 位置说明**：`apprentice` 块位于 zone 文件 `data/world/wudang.ucl`，字段为 `gate_order = "lpc_wudang"`、`recruit_profile = "shan"`、`hard_min_int = 30`、`min_shen = 8000`、`min_skills = { wudang_xinfa = 70, taoism = 70 }`。**数据差异**：`wudang.ucl` 另写了 `class = "taoist"`，而 LPC `shan.c` 收徒后不 `set("class")` —— 属既有数据多余应用，已记录未擅改（避免影响既有存档职业）。',
        ],
        note='> 张翠山（武当五侠，`shen_type=1`，`combat_exp=1400000`，age 31，class 未设，gen 2）。收徒门槛 int>=30、shen>=8000、武当心法>=70、道学>=70，是武当七侠中**唯一带悟性（int）门槛**的一位。UCL 无 `teach` 块。',
        teach_note=None,
        extra_after_teach=[],
    ),
    dict(
        file="wudang/song.c",
        ucl="wudang_song",
        sec="2.182",
        title="宋远桥 (Song Yuanqiao)",
        short="宋远桥",
        pos="武当山三清殿（`wudang.ucl` room `sanqingdian`）",
        gate=[
            '- LPC `wudang/song.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；',
            '  门序：`shen >= 25000` → `combat_exp >= 300000` → `wudang-xinfa >= 100` → `taoism >= 100`；',
            '  满足后 `command("say 好吧，我就收下你了。希望你能全心修炼道家心法，领悟道家真髓！")` + `command("recruit ...")`，并 `set("class", "taoist")`。',
            '  UCL `apprentice` 块对齐：`gate_order = "lpc_wudang"`、`permit_recruit = true`、`min_shen = 25000`、`min_exp = 300000`、`min_skills = { wudang_xinfa = 100, taoism = 100 }`、`class = "taoist"`。',
        ],
        note='> 宋远桥（武当首侠，`shen_type=1`，`combat_exp=2000000`，age 61，class=taoist，gen 2）。武当七侠中收徒门槛最高（shen>=25000、exp>=300000、武当心法>=100、道学>=100），收徒后职业转 `taoist`。',
        teach_note='- UCL `teach_skills` 共 19 门（`gongxian` 多为 4–5）：',
        extra_after_teach=[],
    ),
    dict(
        file="wudang/xi.c",
        ucl="wudang_xi",
        sec="2.183",
        title="张松溪 (Zhang Songxi)",
        short="张松溪",
        pos="武当山东厢走廊（`wudang.ucl` room `donglang1`）",
        gate=[
            '- LPC `wudang/xi.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；',
            '  门序：`shen >= 8000` → `wudang-xinfa >= 60` → `taoism >= 60`；',
            '  满足后 `command("say 好吧，我就收下你了。")` + `command("say 希望你能好好用功，消灭邪魔外道！")` + `command("recruit ...")`，并 `set("class", "taoist")`。',
            '  **UCL 位置说明**：`apprentice` 块位于 zone 文件 `data/world/wudang.ucl`，字段为 `gate_order = "lpc_wudang"`、`recruit_profile = "standard"`、`min_shen = 8000`、`min_skills = { wudang_xinfa = 60, taoism = 60 }`、`class = "taoist"`。',
        ],
        note='> 张松溪（武当四侠，`shen_type=1`，`combat_exp=1400000`，age 40，class=taoist，gen 2）。收徒门槛 shen>=8000、武当心法>=60、道学>=60，收徒后职业转 `taoist`。UCL 无 `teach` 块。',
        teach_note=None,
        extra_after_teach=[],
    ),
    dict(
        file="wudang/yan.c",
        ucl="wudang_yan",
        sec="2.184",
        title="俞岱岩 (Yu Daiyan)",
        short="俞岱岩",
        pos="武当山南岩宫高台（`wudang.ucl` room `gaotai`）",
        gate=[
            '- LPC `wudang/yan.c` 自定义 `attempt_apprentice(object me)`（**形参名为 `me`，非 `ob`**，故 `tools/master_skills_raw.json` 误记为 `attempt_apprentice: null`；LPC 与 UCL 实际均有完整门控）；',
            '  **先调用 `permit_recruit(me)`**，失败即返回；',
            '  门序：`wudang-xinfa >= 30`（此段文案用「太极神功」而非「武当心法」）→ `shen >= 10000` → `wudang-xinfa >= 70` → `taoism >= 70`；',
            '  满足后 `command("say 好吧，我就收下你了。")` + `command("recruit ...")` 收徒（**不改 class**）。',
            '  UCL `apprentice` 块对齐：`gate_order = "lpc_wudang"`、`recruit_profile = "yan"`、`permit_recruit = true`、`min_shen = 10000`、`pre_min_skills = { wudang_xinfa = 30 }`、`min_skills = { wudang_xinfa = 70, taoism = 70 }`、`class = "taoist"`、`pre_xinfa_deny` 单独保留「太极神功」文案。',
        ],
        note='> 俞岱岩（武当三侠，`shen_type=1`，`combat_exp=1500000`，age 43，class 未设，gen 2）。门控为**两段式武当心法**：先 `>=30`（太极神功文案），再 `>=70`；另有 shen>=10000、道学>=70。UCL `recruit_profile = "yan"` 专为此两段式门序而设。',
        teach_note='- UCL `teach_skills` 共 18 门（`gongxian` 多为 8，`literate` 为 5）：',
        extra_after_teach=[],
    ),
    dict(
        file="wudang/yin.c",
        ucl="wudang_yin",
        sec="2.185",
        title="殷梨亭 (Yin Liting)",
        short="殷梨亭",
        pos="武当山操练房（`wudang.ucl` room `caolianfang`）",
        gate=[
            '- LPC `wudang/yin.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；',
            '  门序：`shen >= 8000` → `wudang-xinfa >= 70` → `taoism >= 70`；',
            '  满足后 `command("say 好吧，我就收下你了。")` + `command("say 希望你能好好用功，消灭邪魔外道！")` + `command("recruit ...")`，并 `set("class", "taoist")`。',
            '  **UCL 位置说明**：`apprentice` 块位于 zone 文件 `data/world/wudang.ucl`，字段为 `gate_order = "lpc_wudang"`、`recruit_profile = "standard"`、`min_shen = 8000`、`min_skills = { wudang_xinfa = 70, taoism = 70 }`、`class = "taoist"`。',
        ],
        note='> 殷梨亭（武当六侠，`shen_type=1`，`combat_exp=1000000`，age 30，class=taoist，gen 2）。收徒门槛 shen>=8000、武当心法>=70、道学>=70，收徒后职业转 `taoist`。UCL 无 `teach` 块。',
        teach_note=None,
        extra_after_teach=[],
    ),
]

# ---------------------------------------------------------------------------
# Per-NPC inquiry descriptions (UCL `inquiries` + JSON `inquiry_topics`)
# ---------------------------------------------------------------------------
INQ = {
    "honghua/lu.c": [
        ('芙蓉金针', '`give_item`（`kaifeng:jinzhen`，`count=zhen_count`（3 支）、`unique=false`、`allowed_families=["红花会","武当派"]`、`furong_jinzhen>=80`）'),
        ('白龙剑', '`give_item`（`clone_lib:bailongjian`，`unique=true`、`allowed_families=["红花会","武当派"]`、`allowed_master_ids=["chen jialuo","wuchen daozhang","zhao banshan"]`、`min_shen=30000`、`rouyun_jian>=150`、`owner_check`）'),
        ('金针现影', '`sect_master_grant`（`furong-jinzhen/xian`，`gate_order="lpc_honghua"`、`force>=120`、`furong_jinzhen>=80`、`min_gongxian=300`、`min_shen=30000`）'),
        ('三环套月', '`sect_master_grant`（`rouyun-jian/tao`，`gate_order="lpc_honghua"`、`force>=180`、`dodge>=180` 等）'),
        ('玄功无极劲', '`sect_master_grant`（`xuangong-quan/...`，`gate_order="lpc_honghua"`、`min_shen=50000`、`cost_gongxian=400`）'),
    ],
    "wudang/guxu.c": [
        ('道德经', '纯文本回答（UCL `inquiries` 为 `" inquire about me (unimplemented)"`，**未实现**）'),
    ],
    "wudang/mo.c": [
        ('太极初升', '`sect_master_grant`（`wudang-jian/sheng`、`force>=80`、`wudang_jian>=60`、`min_gongxian=80`、`min_shen=2000`、`min_max_neili=300`、`family="武当派"`）'),
        ('隔山打牛', '`sect_master_grant`（`zhenshan-zhang/da`、`zhenshan_zhang>=40`、`min_gongxian=50`、`min_shen=6000`、`min_max_neili=200`、`family="武当派"`）'),
    ],
    "wudang/shan.c": [
        ('谁与争锋', '`sect_master_grant`（`yitian-zhang/zheng`、`yitian_zhang>=120`、`min_gongxian=200`、`min_shen=12000`、`min_max_neili=800`、`family="武当派"`）'),
    ],
    "wudang/song.c": [
        ('武当药理', '`give_item`（`clone_lib:wudang`，`unique=true`、`singleton=true`、`owner_check`、`family="武当派"`、`min_shen=10000`、`wudang_yaoli>=50`）'),
        ('太极十三式', '`give_item`（`clone_lib:force_book`，`count=book_count`（仅 1 部）、`family="武当派"`）'),
        ('神门刺', '`sect_master_grant`（`shenmen-jian/ci`、`force>=160`、`shenmen_jian>=120`、`min_gongxian=200`、`min_shen=30000`、`family="武当派"`）'),
    ],
    "wudang/xi.c": [
        ('乱环诀', '`sect_master_grant`（`xuanxu-dao/huan`、`xuanxu_dao>=100`、`min_gongxian=150`、`min_shen=10000`、`family="武当派"`）'),
    ],
    "wudang/yan.c": [],
    "wudang/yin.c": [
        ('柔月穿空', '`sect_master_grant`（`raozhi-roujian/chuankong`、`force>=150`、`raozhi_roujian>=100`、`min_gongxian=250`、`min_shen=15000`、`family="武当派"`）'),
    ],
}


def skill_table(e, label):
    rows = [f"| {label} |", "|------|------|"]
    for s in e["set_skill"]:
        rows.append(f"| {s['skill']} | {s['level']} |")
    return "\n".join(rows)


def teach_lines(meta, e):
    cid = meta["ucl"]
    ts = parse_teach_skills(cid)
    if ts is None:
        return ["- 无 `teach` 块，不开放 `teach_skills`。", ""]
    out = [meta["teach_note"], ""]
    out.append("| 武功 | 上限 (max) | 贡献 (gongxian) |")
    out.append("|------|-----------|-----------------|")
    for name, mx, gx in ts:
        out.append(f"| {name} | {mx} | {gx} |")
    out.append("")
    for line in meta["extra_after_teach"]:
        out.append(line)
        out.append("")
    return out


def no_teach_lines(meta, e):
    nt = parse_no_teach(meta["ucl"])
    if not nt:
        nt = LPC_NO_TEACH_TAIJI if e["no_teach"] else []
    if not nt:
        return ["- 无 `no_teach`。", ""]
    out = []
    for sk, msg in nt:
        out.append(f"- `{sk.replace('_', '-')}` — {msg}")
    return out + [""]


def inquiry_lines(fname):
    entries = INQ.get(fname, [])
    if not entries:
        return ["- 无 `inquiry` 绝招授予，无特殊问询。", ""]
    out = []
    n = 0
    for topic, desc in entries:
        n += 1
        out.append(f"  {n}. `{topic}` → {desc}")
    return out + [""]


lines = []
for meta in NPCS:
    fname = meta["file"]
    e = wudang[fname]
    cid = meta["ucl"]

    lines.append(f"### {meta['sec']} 武当派 (Wudang Sect) — {meta['title']}")
    lines.append("")
    lines.append(f"**师父**：{meta['short']}")
    lines.append(f"**位置**：{meta['pos']}")
    lines.append(f"**数据文件**：{DATA_FILES.get(fname, f'`data/world/clone_lib.ucl` (characters \"{cid}\")')}")
    lines.append(f"**LPC 源码**：`/c/files/git/mud/kungfu/class/{fname}`")
    lines.append("")
    lines.append("#### 加入条件 (`apprentice` 块)")
    lines.append("")
    lines.extend(meta["gate"])
    lines.append("")
    lines.append(meta["note"])
    lines.append("")
    lines.append("#### 可学习武功 (`teach_skills`)")
    lines.append("")
    for line in teach_lines(meta, e):
        lines.append(line)
    lines.append(f"#### {meta['short']} ({cid}) 自身武功 (LPC `{fname}`)")
    lines.append("")
    lines.append(skill_table(e, "武功 | 等级"))
    lines.append("")
    lines.append("#### 不可学习 (no_teach)")
    lines.append("")
    for line in no_teach_lines(meta, e):
        lines.append(line)
    lines.append("#### 绝招授予 / `inquiry`")
    lines.append("")
    lines.append("- `teach_pfm` 为 []，绝招均走 UCL `inquiries`（`sect_master_grant`）或 LPC `ask_*`。")
    lines.append("")
    for line in inquiry_lines(fname):
        lines.append(line)
    lines.append("---")
    lines.append("")

OUT.write_text(annotate_markdown("\n".join(lines)), encoding="utf-8")
print(f"Wrote {OUT} ({len(lines)} lines)")
