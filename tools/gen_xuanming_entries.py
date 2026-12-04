#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1599: render 玄冥谷 2 undocumented F_MASTER NPCs into doc-ready markdown (### 2.137-2.138).

Tables for `set_skill` (自身武功) and `no_teach` are emitted directly from tools/master_skills_raw.json.
`teach_skills` for both NPCs are sourced from `data/world/clone_lib.ucl` `teach` 块 (verified against UCL reads):
- xuanming_he   (line 59710): 14 items, all gongxian=0; no_teach: xuanming_shengong/xuanming_zhang/dulong_shenzhua (3 项)
- xuanming_lu   (line 59965): 16 items, all gongxian=0; no_teach: xuanming_shengong/xuanming_zhang (2 项)
全部 2 位 LPC `attempt_apprentice(object ob)` 非空（自定义 LPC 收徒逻辑）：先 `permit_recruit(ob)`，再按 shen 上限/evil 门派 + 数字门（minggu-xinfa/strike），达标后 `recruit`。
UCL `apprentice` 块：`permit_recruit=true`，`no_min_shen=true`，`max_shen` 为上限（玄冥谷为邪派，shen 越低越好），`min_skills` 仅 xuanming_lu 有（AND 门），xuanming_he 无 min_skills/min_exp。
xuanming_lu UCL 有 `gate_order="lpc_xuanming"`（需确认已加入 Loader 白名单，否则回落 permit_first）。
绝招：JSON `teach_pfm` 非空；`inquiry_topics` 均为 []（无 ask_skill1-4 函数），绝招授予走 UCL `inquiries` 块（sect_master_grant / give_item），gate_order="lpc_masterd"。
"""
import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
xuanming = {e["file"]: e for e in RAW if e["family"] == "玄冥谷" and e["file"].startswith("xuanming/")}
assert len(xuanming) == 2, len(xuanming)

FILE_ORDER = [
    "xuanming/he.c",
    "xuanming/lu.c",
]
for f in FILE_ORDER:
    assert f in xuanming, f

OUT = Path("tools/xuanming_entries_generated.md")

# ---------------------------------------------------------------------------
# UCL `teach.teach_skills` (verified against UCL reads). gongxian=0 for all.
# Keyed by UCL character ID. Each: (武功, 可教上限, 消费贡献度)
# ---------------------------------------------------------------------------
TEACH_SKILLS = {
    "xuanming_he": [
        ("force", 260, 0), ("minggu_xinfa", 260, 0), ("dodge", 240, 0), ("liuying_bu", 240, 0),
        ("dagger", 240, 0), ("jingyue_bifa", 260, 0), ("strike", 260, 0), ("feihua_zhang", 260, 0),
        ("cuff", 260, 0), ("piaofeng_quan", 260, 0), ("parry", 240, 0), ("claw", 240, 0),
        ("literate", 220, 0), ("martial_cognize", 200, 0),
    ],
    "xuanming_lu": [
        ("force", 280, 0), ("minggu_xinfa", 280, 0), ("dodge", 260, 0), ("liuying_bu", 260, 0),
        ("staff", 280, 0), ("ningxue_zhang", 280, 0), ("lutou_zhang", 280, 0), ("strike", 280, 0),
        ("feihua_zhang", 280, 0), ("cuff", 260, 0), ("piaofeng_quan", 260, 0), ("parry", 260, 0),
        ("claw", 260, 0), ("literate", 240, 0), ("martial_cognize", 220, 0),
    ],
}

# ---------------------------------------------------------------------------
# UCL `teach.no_teach` (verified against UCL reads + LPC `set("no_teach/...")`).
# Keyed by UCL character ID.
# ---------------------------------------------------------------------------
NO_TEACH_UCL = {
    "xuanming_he": [
        ("xuanming_shengong", "玄冥神功要我师父百损道人亲自传授。"),
        ("xuanming_zhang", "玄冥神掌要我师父亲自传授，你还是去找他老人家吧！"),
        ("dulong_shenzhua", "这个你还是找我师兄鹿杖客吧，他比我厉害多了！"),
    ],
    "xuanming_lu": [
        ("xuanming_shengong", "玄冥神功要我师父百损道人亲自传授。"),
        ("xuanming_zhang", "玄冥神掌要我师父亲自传授，你还是去找他老人家吧！"),
    ],
}

# UCL character IDs
UCL_ID = {
    "xuanming/he.c": "xuanming_he",
    "xuanming/lu.c": "xuanming_lu",
}

SECTION_TITLES = {
    "xuanming/he.c":   ("2.137", "鹤笔翁 (He Biweng)"),
    "xuanming/lu.c":   ("2.138", "鹿杖客 (Luzhang Ke)"),
}

# ---------------------------------------------------------------------------
# Hand-written recruitment narrative blocks (LPC authoritative)
# Both: custom LPC `attempt_apprentice(object ob)` (non-null). Recruitment =
# `permit_recruit(ob)` first, then shen 上限（邪派，越低越好），再按数字门（xuanming_lu 还有 minggu-xinfa/strike），
# 达标后 `recruit`。UCL `apprentice` 块镜像这些门控；`min_skills` 仅 xuanming_lu 有（AND 门）。
# Both: shen_type=-1 邪派，门控用 max_shen 上限，而非 min_shen 下限。
# Each: (gate_text_lines, note_line)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    'xuanming/he.c': (
        [
            '- LPC `he.c` 自定义 `attempt_apprentice(object ob)`（非 null）：先 `permit_recruit(ob)`，失败直接 return；（LPC 中对「师兄鹿杖客」的检查已被注释掉，不生效）；依次检查 shen > 0（拒，需足够邪恶），达标后 `nod`、`say` 同意并 `recruit`。',
            '  UCL `apprentice` 块：`permit_recruit=true`，`no_min_shen=true`，`max_shen=0`（shen 必须 ≤ 0，中立或邪恶），无 min_exp、无 min_skills。',
            '  门神：侠义值 shen ≤ 0。',
        ],
        '> 鹤笔翁为玄冥谷二代弟子（gen 2，shen_type=-1 邪派，师弟）。**收徒**（`permit_recruit=true`，`shen<=0`，无经验/技能门槛）。UCL 有 `teach` 块（14 项武功，gongxian=0）+`no_teach`（xuanming_shengong/xuanming_zhang/dulong_shenzhua 均不授，需找百损道人或鹿杖客）；问询「掌打飞花/卷字决/残月刺/内点乾坤/如影相随」→ `sect_master_grant` 授予绝招，「鹤形笔」→ `give_item` 赠予鹤形笔，gate_order `lpc_masterd`。',
    ),
    'xuanming/lu.c': (
        [
            '- LPC `lu.c` 自定义 `attempt_apprentice(object ob)`（非 null）：先 `permit_recruit(ob)`，失败直接 return；依次检查 shen > -20000（拒，需足够邪恶）、minggu-xinfa < 120（拒）、strike < 120（拒），全部达标后 `nod`、`say` 同意并 `recruit`。',
            '  UCL `apprentice` 块：`permit_recruit=true`，`gate_order="lpc_xuanming"`，`no_min_shen=true`，`max_shen=-20000`（shen 必须 ≤ -20000），`min_skills={minggu_xinfa:120, strike:120}`（AND 门，全部达标），无 min_exp。',
            '  门神：侠义值 shen ≤ -20000（邪派，越低越好）；冥谷心法 minggu-xinfa ≥ 120；基本掌法 strike ≥ 120。',
        ],
        '> 鹿杖客为玄冥谷二代弟子（gen 2，shen_type=-1 邪派，鹤笔翁师兄）。**收徒**（`permit_recruit=true`，`shen<=-20000`，`minggu-xinfa>=120`，`strike>=120`，AND 门）。UCL 有 `teach` 块（16 项武功，gongxian=0）+`no_teach`（xuanming_shengong/xuanming_zhang 均不授，需找百损道人或鹤笔翁）；问询「缤纷雪舞/通天彻地/只手遮天」→ `sect_master_grant` 授予绝招，「鹿头杖」→ `give_item` 赠予鹿头杖（unique，master_id），gate_order `lpc_masterd`。',
    ),
}

# ---------------------------------------------------------------------------
# Per-NPC inquiry topic descriptions (from UCL `inquiries` + JSON `teach_pfm`).
# Keyed by LPC file. Each value: list of (topic_name, description).
# inquiry_topics 均为 []（无 ask_skill1-4），绝招授予走 UCL inquiries 块。
# ---------------------------------------------------------------------------
INQUIRY_ENTRIES = {
    "xuanming/he.c": [
        ("掌打飞花", '→ `sect_master_grant` 授予 `feihua-zhang/fei`（飞花掌绝招「掌打飞花」），gate_order `lpc_masterd`，min_gongxian=100，需 feihua_zhang≥40，max_shen≤-2000'),
        ("卷字决", '→ `sect_master_grant` 授予 `piaofeng-quan/juan`（飘风拳绝招「卷字决」），gate_order `lpc_masterd`，min_gongxian=80，需 piaofeng_quan≥30，max_shen≤-500'),
        ("残月刺", '→ `sect_master_grant` 授予 `jingyue-bifa/ci`（惊月笔绝招「残月刺」），gate_order `lpc_masterd`，min_gongxian=200，需 jingyue_bifa≥30，max_shen≤-2400'),
        ("内点乾坤", '→ `sect_master_grant` 授予 `hexing-bifa/dian`（鹤形笔绝招「内点乾坤」），gate_order `lpc_masterd`，min_gongxian=320，需 hexing_bifa≥100，max_shen≤-8000'),
        ("如影相随", '→ `sect_master_grant` 授予 `xuanming-zhang/ying`（玄冥神掌绝招「如影相随」），gate_order `lpc_masterd`，min_gongxian=380，需 xuanming_zhang≥100，dodge≥180，max_shen≤-32000'),
        ("鹤形笔", '→ `give_item` 赠予鹤形笔（unique），min_skill_levels={hexing_bifa:100}，max_shen≤-10000，owner_check=true'),
    ],
    "xuanming/lu.c": [
        ("缤纷雪舞", '→ `sect_master_grant` 授予 `ningxue-zhang/xue`（凝雪杖绝招「缤纷雪舞」），gate_order `lpc_masterd`，min_gongxian=220，需 ningxue_zhang≥50，max_shen≤-20000'),
        ("通天彻地", '→ `sect_master_grant` 授予 `lutou-zhang/tong`（鹿头杖绝招「通天彻地」），gate_order `lpc_masterd`，min_gongxian=380，需 lutou_zhang≥100，force≥140，max_shen≤-23000'),
        ("只手遮天", '→ `sect_master_grant` 授予 `xuanming-zhang/zhe`（玄冥神掌绝招「只手遮天」），gate_order `lpc_masterd`，min_gongxian=880，需 xuanming_zhang≥150，xuanming_shengong≥150，min_max_neili=2000，max_shen≤-50000'),
        ("鹿头杖", '→ `give_item` 赠予鹿头杖（unique，master_id），min_skill_levels={lutou_zhang:100}，max_shen≤-20000，master_deny: "只有我的弟子才配使用，你还是走吧。"'),
    ],
}


def skill_table(e, label):
    rows = [f"| {label} |", "|------|------|"]
    for s in e["set_skill"]:
        rows.append(f"| {s['skill']} | {s['level']} |")
    return "\n".join(rows)


def no_teach_lines(ucl_id, e):
    skills = NO_TEACH_UCL.get(ucl_id) or e["no_teach"]
    if not skills:
        return ["- 无 `no_teach`。", ""]
    out = []
    if isinstance(skills[0], tuple):
        for sk, raw in skills:
            out.append(f"- `{sk}` — LPC `set(\"no_teach/{sk}\", \"{raw}\")` 确认。")
    else:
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


def inquiry_lines(fname):
    entries = INQUIRY_ENTRIES.get(fname, [])
    if not entries:
        return ["- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。", ""]
    out = []
    n = 0
    for topic_name, desc in entries:
        n += 1
        out.append(f"  {n}. `{topic_name}` {desc}")
    return out + [""]


lines = []

for fname in FILE_ORDER:
    e = xuanming[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]
    short_name = display_name.split(' (')[0]

    lines.append(f"### {sec_num} 玄冥谷 (Xuanming) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{short_name}")
    lines.append("**位置**：玄冥谷（room ID 待 clone_lib.ucl 与 room 文件核对）")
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
    lines.append(f"#### {short_name} ({ucl_id}) 自身武功 (LPC `{fname}`)")
    lines.append("")
    lines.append(skill_table(e, "武功 | 等级"))
    lines.append("")
    lines.append("#### 不可学习 (no_teach)")
    lines.append("")
    for line in no_teach_lines(ucl_id, e):
        lines.append(line)
    lines.append("")
    lines.append("#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`")
    lines.append("")
    for line in inquiry_lines(fname):
        lines.append(line)
    lines.append("---")
    lines.append("")

OUT.write_text(annotate_markdown("\n".join(lines)), encoding="utf-8")
print(f"Wrote {OUT} ({len(lines)} lines)")
