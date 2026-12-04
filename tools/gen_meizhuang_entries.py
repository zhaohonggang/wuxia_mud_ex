#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1596: render 梅庄 4 undocumented F_MASTER NPCs into doc-ready markdown (### 2.127-2.130).

Tables for `set_skill` (自身武功) and `no_teach` are emitted directly from tools/master_skills_raw.json.
`teach_skills` for all 4 NPCs are sourced from `data/world/clone_lib.ucl` `teach` 块 (verified against UCL reads):
- meizhuang_ding (line 33536): 11 items, all gongxian=0
- meizhuang_heibai (line 33653): 16 items, all gongxian=0
- meizhuang_huang (line 33880): 20 items, all gongxian=0
- meizhuang_tubi (line 34133): 13 items, all gongxian=0
无 `attempt_apprentice`（全部 JSON null），招收由 UCL `apprentice` 块 + gate_order="lpc_meizhuang" 门控。
绝招：全部 4 位 JSON `teach_pfm` 为空；`inquiry_topics` 均为 sect_master_grant / give_item / meizhuang_riyue（绝招授予或物品/入门）。
"""
import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
meizhuang = {e["file"]: e for e in RAW if e["family"] == "梅庄" and e["file"].startswith("meizhuang/")}
assert len(meizhuang) == 4, len(meizhuang)

FILE_ORDER = [
    "meizhuang/ding.c",
    "meizhuang/heibai.c",
    "meizhuang/huang.c",
    "meizhuang/tubi.c",
]
for f in FILE_ORDER:
    assert f in meizhuang, f

OUT = Path("tools/meizhuang_entries_generated.md")

# ---------------------------------------------------------------------------
# UCL `teach.teach_skills` (verified against UCL reads). gongxian=0 for all.
# Keyed by UCL character ID. Each: (武功, 可教上限, 消费贡献度)
# ---------------------------------------------------------------------------
TEACH_SKILLS = {
    "meizhuang_ding": [
        ("force", 120, 0), ("wuzheng_xinfa", 120, 0), ("sword", 140, 0), ("jidian_jian", 140, 0),
        ("dodge", 140, 0), ("feiyan_zoubi", 140, 0), ("parry", 120, 0), ("strike", 120, 0),
        ("qingmang_zhang", 120, 0), ("literate", 100, 0), ("martial_cognize", 120, 0),
    ],
    "meizhuang_heibai": [
        ("force", 220, 0), ("wuzheng_xinfa", 200, 0), ("xuantian_wujigong", 220, 0), ("dodge", 220, 0),
        ("meihua_zhuang", 220, 0), ("parry", 220, 0), ("hammer", 240, 0), ("finger", 240, 0),
        ("xuantian_zhi", 240, 0), ("fenglei_panfa", 240, 0), ("strike", 200, 0), ("qingmang_zhang", 200, 0),
        ("literate", 200, 0), ("fenglei_zifa", 240, 0), ("throwing", 240, 0), ("chess", 280, 0),
        ("martial_cognize", 220, 0),
    ],
    "meizhuang_huang": [
        ("force", 260, 0), ("wuzheng_xinfa", 240, 0), ("xuantian_wujigong", 260, 0), ("dodge", 260, 0),
        ("meihua_zhuang", 260, 0), ("parry", 260, 0), ("sword", 260, 0), ("unarmed", 260, 0),
        ("qixian_wuxingjian", 260, 0), ("cuff", 240, 0), ("zuiquan_sanda", 240, 0), ("claw", 200, 0),
        ("strike", 240, 0), ("qingmang_zhang", 240, 0), ("literate", 240, 0), ("buddhism", 150, 0),
        ("tanqin_jifa", 400, 0), ("guangling_san", 400, 0), ("qingxin_pushan", 400, 0), ("martial_cognize", 240, 0),
    ],
    "meizhuang_tubi": [
        ("force", 220, 0), ("wuzheng_xinfa", 200, 0), ("xuantian_wujigong", 220, 0), ("dodge", 200, 0),
        ("meihua_zhuang", 200, 0), ("dagger", 220, 0), ("shigu_bifa", 220, 0), ("parry", 200, 0),
        ("strike", 200, 0), ("qingmang_zhang", 200, 0), ("calligraphy", 300, 0), ("literate", 300, 0),
        ("martial_cognize", 200, 0),
    ],
}

# ---------------------------------------------------------------------------
# UCL character IDs
# ---------------------------------------------------------------------------
UCL_ID = {
    "meizhuang/ding.c": "meizhuang_ding",
    "meizhuang/heibai.c": "meizhuang_heibai",
    "meizhuang/huang.c": "meizhuang_huang",
    "meizhuang/tubi.c": "meizhuang_tubi",
}

SECTION_TITLES = {
    "meizhuang/ding.c":   ("2.127", "丁坚 (Ding Jian)"),
    "meizhuang/heibai.c": ("2.128", "黑白子 (Hei Baizi)"),
    "meizhuang/huang.c":  ("2.129", "黄钟公 (Huang Zhonggong)"),
    "meizhuang/tubi.c":   ("2.130", "秃笔翁 (Tu Bi Weng)"),
}

# ---------------------------------------------------------------------------
# Hand-written recruitment narrative blocks (LPC authoritative)
# All 4: attempt_apprentice == null (no custom LPC attempt_apprentice).
# Recruitment driven by UCL `apprentice` block + gate_order="lpc_meizhuang".
# Each: (gate_text_lines, note_line)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    'meizhuang/ding.c': (
        [
            '- LPC `ding.c` 无自定义 `attempt_apprentice(object ob)`（JSON "attempt_apprentice": null），招收完全由 UCL `apprentice` 块 + `gate_order="lpc_meizhuang"` 门控：',
            '  UCL `apprentice` 块：`permit_recruit=true`，`gate_order="lpc_meizhuang"`，`min_shen=-1000`，`max_shen=1000`，`allow_families=["日月神教"]`，`defer_family="日月神教"`，`defer_master_name="东方不败"`。',
            '  门神：侠义值 shen 必须在 [-1000, 1000] 区间内（超出按 `min_shen_deny`/`max_shen_deny` 拒绝）；日月神教弟子（东方不败门下）先 defer，转由东方不败考察（`defer_continue`）。',
        ],
        '> 丁坚为梅庄仆从（一字电剑，梅庄四友排行第四）。**收徒**（`permit_recruit=true`，`shen∈[-1000,1000]`，日月神教徒弟 defer 东方不败）。UCL 有 `teach` 块（11 项武功，gongxian=0）；问询「电光四射」→ `sect_master_grant` 授予 `jidian-jian/dian`（疾电剑法绝招）。',
    ),
    'meizhuang/heibai.c': (
        [
            '- LPC `heibai.c` 无自定义 `attempt_apprentice(object ob)`（JSON "attempt_apprentice": null），招收完全由 UCL `apprentice` 块 + `gate_order="lpc_meizhuang"` 门控：',
            '  UCL `apprentice` 块：`permit_recruit=true`，`gate_order="lpc_meizhuang"`，`no_min_shen=true`，`min_exp=200000`，`min_skills={force:120}`。',
            '  门神：不限制 shen；需江湖经验 ≥ 200,000；内功 force ≥ 120（`min_skills` 为 AND 门，全部达标）。',
        ],
        '> 黑白子为梅庄二庄主（梅庄四友排行第二）。**收徒**（`permit_recruit=true`，`exp>=200000`，`force>=120`，不限 shen）。UCL 有 `teach` 块（16 项武功，gongxian=0）；问询「冰坚地狱」、「射日诀」、「风雷四击」→ `sect_master_grant` 授予绝招；「日月神教」→ `meizhuang_riyue` 授予风雷盘法入门；「玄铁棋盘」→ `give_item` 赠予玄铁棋盘。',
    ),
    'meizhuang/huang.c': (
        [
            '- LPC `huang.c` 无自定义 `attempt_apprentice(object ob)`（JSON "attempt_apprentice": null），招收完全由 UCL `apprentice` 块 + `gate_order="lpc_meizhuang"` 门控：',
            '  UCL `apprentice` 块：`permit_recruit=true`，`gate_order="lpc_meizhuang"`，`no_min_shen=true`，`min_exp=400000`，`min_skills={force:180,sword:100,unarmed:100}`，`allow_families=["日月神教"]`，`defer_family="日月神教"`，`defer_master_name="东方不败"`。',
            '  门神：不限制 shen；需江湖经验 ≥ 400,000；内功 force ≥ 180、剑法 sword ≥ 100、拳脚 unarmed ≥ 100（`min_skills` 为 AND 门，全部达标）；日月神教弟子（东方不败门下）先 defer，转由东方不败考察。',
        ],
        '> 黄钟公为梅庄大庄主（梅庄四友排行第一）。**收徒**（`permit_recruit=true`，`exp>=400000`，`force>=180`+`sword>=100`+`unarmed>=100`，不限 shen，日月神教徒弟 defer 东方不败）。UCL 有 `teach` 块（20 项武功，gongxian=0）+`no_teach`（longzhua-gong 龙爪功不授）；问询「七弦无形音/七弦黄龙闪/七弦连环诛」→ `sect_master_grant` 授予七弦无形剑绝招；「白玉瑶琴/绿玉洞箫」→ `give_item` 赠予宝物。',
    ),
    'meizhuang/tubi.c': (
        [
            '- LPC `tubi.c` 无自定义 `attempt_apprentice(object ob)`（JSON "attempt_apprentice": null），招收完全由 UCL `apprentice` 块 + `gate_order="lpc_meizhuang"` 门控：',
            '  UCL `apprentice` 块：`permit_recruit=true`，`gate_order="lpc_meizhuang"`，`no_min_shen=true`，`min_exp=50000`，`any_min_skills={wuzheng_xinfa:80,xuantian_wujigong:80}`，`allow_families=["日月神教"]`。',
            '  门神：不限制 shen；需江湖经验 ≥ 50,000；任一门内功达标即可（五正心法 wuzheng_xinfa ≥ 80 或 玄天无极功 xuantian_wujigong ≥ 80；`any_min_skills` 为 OR 门）。',
        ],
        '> 秃笔翁为梅庄三庄主（梅庄四友排行第三）。**收徒**（`permit_recruit=true`，`exp>=50000`，任一门内功>=80，不限 shen）。UCL 有 `teach` 块（13 项武功，gongxian=0）；问询「神笔封穴」、「诗意纵横」→ `sect_master_grant` 授予石鼓打穴笔法绝招。',
    ),
}

# ---------------------------------------------------------------------------
# Per-NPC inquiry topic descriptions (from UCL `inquiries` + JSON inquiry_topics).
# ---------------------------------------------------------------------------
INQUIRY_DESC = {
    "meizhuang/ding.c": {
        "电光四射": "→ `sect_master_grant` 授予 `jidian-jian/dian`（疾电剑法绝招「电光四射」），gate_order `lpc_meizhuang`，min_gongxian=50，需 jidian-jian≥100，force≥150",
    },
    "meizhuang/heibai.c": {
        "日月神教": "→ `meizhuang_riyue`，授予风雷盘法入门（granted_level=10，unlock `fenglei-panfa/fenglei`），min_gongxian=10000，min_bank_coins=10000000000",
        "射日诀": "→ `sect_master_grant` 授予 `fenglei-zifa/she`（风雷子法绝招「射日诀」），min_gongxian=300，需 fenglei-zifa≥100",
        "风雷四击": "→ `sect_master_grant` 授予 `fenglei-panfa/fenglei`（风雷盘法绝招「风雷四击」），min_gongxian=1000，需 force≥200，fenglei-panfa≥150",
        "冰坚地狱": "→ `sect_master_grant` 授予 `xuantian-zhi/bing`（玄天指绝招「冰坚地狱」），min_gongxian=1500，需 xuantian-wujigong≥180，xuantian-zhi≥180",
        "玄铁棋盘": "→ `give_item` 赠予玄铁棋盘（unique，master_id），需 fenglei-panfa≥150，chess≥100，replenish_item=meizhuang:qipan",
    },
    "meizhuang/huang.c": {
        "日月神教": "→ `meizhuang_riyue`，授予七弦无形剑入门（granted_level=10，unlock `qixian-wuxingjian/yin/shan/zhu`），min_gongxian=10000，min_bank_coins=10000000000",
        "七弦无形音": "→ `sect_master_grant` 授予 `qixian-wuxingjian/yin`（七弦无形剑绝招「七弦无形音」），min_gongxian=500，需 force≥250，qixian-wuxingjian≥160，tanqin-jifa≥120",
        "七弦黄龙闪": "→ `sect_master_grant` 授予 `qixian-wuxingjian/shan`（七弦无形剑绝招「七弦黄龙闪」），min_gongxian=500，需 force≥250，qixian-wuxingjian≥160，tanqin-jifa≥120",
        "七弦连环诛": "→ `sect_master_grant` 授予 `qixian-wuxingjian/zhu`（七弦无形剑绝招「七弦连环诛」），min_gongxian=2000，需 force≥300，qixian-wuxingjian≥180，tanqin-jifa≥150",
        "绿玉洞箫": "→ `give_item` 赠予绿玉洞箫（unique，master_id），需 qixian_wuxingjian≥150，tanqin_jifa≥150",
        "白玉瑶琴": "→ `give_item` 赠予白玉瑶琴（unique，master_id），需 qixian_wuxingjian≥150，tanqin_jifa≥150",
    },
    "meizhuang/tubi.c": {
        "日月神教": "→ `meizhuang_riyue`，授予石鼓打穴笔法入门（granted_level=10，unlock `shigu-bifa/feng/shiyi`），min_gongxian=10000，min_bank_coins=10000000000",
        "神笔封穴": "→ `sect_master_grant` 授予 `shigu-bifa/feng`（石鼓打穴笔法绝招「神笔封穴」），min_gongxian=300，需 calligraphy≥100，shigu-bifa≥100，force≥150",
        "诗意纵横": "→ `sect_master_grant` 授予 `shigu-bifa/shiyi`（石鼓打穴笔法绝招「诗意纵横」），min_gongxian=300，需 calligraphy≥100，shigu-bifa≥100，force≥150",
    },
}


def skill_table(e, label):
    rows = [f"| {label} |", "|------|------|"]
    for s in e["set_skill"]:
        rows.append(f"| {s['skill']} | {s['level']} |")
    return "\n".join(rows)


def no_teach_lines(e):
    skills = e["no_teach"]
    if not skills:
        return ["- 无 `no_teach`。", ""]
    out = []
    for sk in skills:
        out.append(f"- `{sk}` — LPC `set(\"no_teach/{sk}\")` 确认。")
    return out + [""]


def teach_table(ucl_id):
    skills = TEACH_SKILLS.get(ucl_id)
    if not skills:
        return ["- 无 `teach` 块，不授武功。", ""]
    rows = ["| 武功 | 可教上限 | 消费贡献度 |", "|------|----------|----------|"]
    for sk, mx, gx in skills:
        rows.append(f"| {sk} | {mx} | {gx} |")
    return rows + [""]


def inquiry_lines(e):
    fname = e["file"]
    topics = e["inquiry_topics"] or []
    if not topics:
        return ["- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。", ""]
    out = []
    n = 0
    desc_map = INQUIRY_DESC.get(fname, {})
    for topic_name, fn in topics:
        n += 1
        desc = desc_map.get(topic_name, f"→ 普通问询（`ask_{fn}()`，非武功绝招）")
        out.append(f"  {n}. `{topic_name}` {desc}")
    return out + [""]


lines = []

for fname in FILE_ORDER:
    e = meizhuang[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]

    lines.append(f"### {sec_num} 梅庄 (Meizhuang) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{display_name.split(' (')[0]}")
    lines.append("**位置**：梅庄（room ID 待 clone_lib.ucl 与 room 文件核对）")
    lines.append(ucl_line)
    lines.append(f'**LPC 源码**：`/c/files/git/mud/kungfu/class/{fname}`')
    lines.append("")
    lines.append("#### 加入条件 (`apprentice` 块)")
    lines.append("")
    lines.extend(gate_lines)
    lines.append("")
    lines.append(note_line)
    lines.append("")
    lines.append("#### 可学习武功 (`teach_skills`)")
    lines.append("")
    lines.extend(teach_table(ucl_id))
    lines.append(f"#### {display_name.split(' (')[0]} ({ucl_id}) 自身武功 (LPC `{fname}`)")
    lines.append("")
    lines.append(skill_table(e, "武功 | 等级"))
    lines.append("")
    lines.append("#### 不可学习 (no_teach)")
    lines.append("")
    for line in no_teach_lines(e):
        lines.append(line)
    lines.append("")
    lines.append("#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`")
    lines.append("")
    for line in inquiry_lines(e):
        lines.append(line)
    lines.append("---")
    lines.append("")

OUT.write_text(annotate_markdown("\n".join(lines)), encoding="utf-8")
print(f"Wrote {OUT} ({len(lines)} lines)")
