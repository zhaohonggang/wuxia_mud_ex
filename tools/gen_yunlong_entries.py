#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1600: render 云龙门 2 undocumented F_MASTER NPCs into doc-ready markdown (### 2.139-2.140).

Both 马超兴 (ma.c) and 玄贞道长 (xuanzhen.c) have UCL `apprentice { deny_all = true; deny_msg = "对不起，我云龙门不对外收徒。" }`
and LPC `attempt_apprentice` == None (LPC `permit_recruit` directly return 0「不对外收徒」). They are documented as
non-accepting masters: recruitment gates are `deny_all` (unconditional refusal) with deny_msg; teach_skills and
inquiry topics are documented for reference but no recruit door exists.

Tables for `set_skill` (自身武功) are emitted directly from tools/master_skills_raw.json.
`teach_skills` for both NPCs are sourced from `data/world/clone_lib.ucl` `teach` 块 (verified against UCL reads):
- yunlong_ma   (line 61941): 12 items, family="云龙门", all gongxian=0; no no_teach block
- yunlong_xuanzhen (line 62033): 14 items, family="云龙门", all gongxian=0; no no_teach block
全部 2 位 LPC `attempt_apprentice` 为 None（LPC `permit_recruit` 直接 return 0「不对外收徒」）。
UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我云龙门不对外收徒。"`。
绝招：JSON `teach_pfm` 为 []；`inquiry_topics` 均为 []（无 ask_skill1-4 函数），问询为 UCL `inquiries` 块中的纯文本问答（非绝招授予）。
"""
import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
yunlong = {e["file"]: e for e in RAW if e["family"] == "云龙门" and e["file"].startswith("yunlong/")}
assert len(yunlong) == 2, len(yunlong)

FILE_ORDER = [
    "yunlong/ma.c",
    "yunlong/xuanzhen.c",
]
for f in FILE_ORDER:
    assert f in yunlong, f

OUT = Path("tools/yunlong_entries_generated.md")

# ---------------------------------------------------------------------------
# UCL `teach.teach_skills` (verified against UCL reads). gongxian=0 for all.
# Keyed by UCL character ID. Each: (武功, 可教上限, 消费贡献度)
# ---------------------------------------------------------------------------
TEACH_SKILLS = {
    "yunlong_ma": [
        ("force", 80, 0), ("unarmed", 80, 0), ("parry", 80, 0), ("dodge", 80, 0),
        ("sword", 70, 0), ("blade", 100, 0), ("whip", 70, 0),
        ("yunlong_shengong", 70, 0), ("yunlong_shenfa", 70, 0),
        ("wuhu_duanmendao", 80, 0), ("houquan", 50, 0),
        ("yunlong_jian", 50, 0), ("yunlong_bian", 50, 0),
    ],
    "yunlong_xuanzhen": [
        ("force", 80, 0), ("unarmed", 80, 0), ("parry", 80, 0), ("dodge", 80, 0),
        ("sword", 100, 0), ("whip", 80, 0), ("hand", 70, 0), ("claw", 70, 0),
        ("yunlong_shengong", 70, 0), ("yunlong_shenfa", 70, 0),
        ("yunlong_xinfa", 70, 0), ("yunlong_bian", 70, 0),
        ("yunlong_jian", 80, 0), ("yunlong_shou", 50, 0),
    ],
}

# UCL character IDs
UCL_ID = {
    "yunlong/ma.c": "yunlong_ma",
    "yunlong/xuanzhen.c": "yunlong_xuanzhen",
}

SECTION_TITLES = {
    "yunlong/ma.c":   ("2.139", "马超兴 (Ma Chaoxing)"),
    "yunlong/xuanzhen.c": ("2.140", "玄贞道长 (Xuanzhen Daochang)"),
}

# ---------------------------------------------------------------------------
# Hand-written recruitment narrative blocks (LPC + UCL authoritative)
# Both: LPC `attempt_apprentice` == None（LPC `permit_recruit` 直接 return 0「不对外收徒」）。
# UCL `apprentice` 块：`deny_all = true`，无条件拒绝所有收徒，deny_msg 固定。
# 各为 gen 2、shen_type=1（正派），cloud dragon 门。
# Each: (gate_text_lines, note_line)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    'yunlong/ma.c': (
        [
            '- LPC `ma.c` `attempt_apprentice` 为 None（LPC `permit_recruit` 直接 return 0「不对外收徒」，无自定义收徒逻辑）。',
            '  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我云龙门不对外收徒。"` —— 无条件回绝所有玩家拜师，无 min_exp/min_skills/shen 门控。',
            '  门神：`deny_all` 无条件拒绝，马超兴不收任何徒弟。',
        ],
        '> 马超兴为天地会家后堂香主（gen 2，shen_type=1 正派，cloud dragon 2 代）。**不收徒**（`deny_all=true`，`deny_msg="对不起，我云龙门不对外收徒。"`）。UCL 有 `teach` 块（12 项武功，gongxian=0，family="云龙门"）；问询「入会/反清复明/天地会/陈近南」→ 纯文本回答（无 `sect_master_grant`，无绝招授予）。',
    ),
    'yunlong/xuanzhen.c': (
        [
            '- LPC `xuanzhen.c` `attempt_apprentice` 为 None（LPC `permit_recruit` 直接 return 0「不对外收徒」，无自定义收徒逻辑）。',
            '  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我云龙门不对外收徒。"` —— 无条件拒绝所有玩家拜师，无 min_exp/min_skills/shen 门控。',
            '  门神：`deny_all` 无条件拒绝，玄贞道长不收任何徒弟。',
        ],
        '> 玄贞道长为天地会青木堂会众（gen 2，shen_type=1 正派，cloud dragon 2 代）。**不收徒**（`deny_all=true`，`deny_msg="对不起，我云龙门不对外收徒。"`）。UCL 有 `teach` 块（14 项武功，gongxian=0，family="云龙门"）；问询「切口/反清复明/天地会/暗号/陈近南」→ 纯文本回答（无 `sect_master_grant`，无绝招授予）。',
    ),
}

# ---------------------------------------------------------------------------
# Per-NPC inquiry topic descriptions (from UCL `inquiries` + JSON `teach_pfm`).
# Keyed by LPC file. Each value: list of (topic_name, description).
# teach_pfm 为 []，inquiry_topics 为 []，问询为 UCL inquiries 块中的纯文本问答。
# ---------------------------------------------------------------------------
INQUIRY_ENTRIES = {
    "yunlong/ma.c": [
        ("入会", '→ 纯文本回答："加入天地会，一同反清复明！"'),
        ("反清复明", '→ 纯文本回答："去药铺和棺材店仔细瞧瞧吧！"'),
        ("天地会", '→ 纯文本回答："只要是英雄好汉，都可以入我天地会(join tiandihui)。"'),
        ("陈近南", '→ 纯文本回答："这是我们的总舵主！"'),
    ],
    "yunlong/xuanzhen.c": [
        ("切口", '→ 纯文本回答："敲三下！"'),
        ("反清复明", '→ 纯文本回答："去棺材店和回春堂仔细瞧瞧吧！"'),
        ("天地会", '→ 纯文本回答："只要是英雄好汉，都可以入我天地会。"'),
        ("暗号", '→ 纯文本回答："敲三下！"'),
        ("陈近南", '→ 纯文本回答："想见总舵主可不容易啊。"'),
    ],
}


def skill_table(e, label):
    rows = [f"| {label} |", "|------|------|"]
    for s in e["set_skill"]:
        rows.append(f"| {s['skill']} | {s['level']} |")
    return "\n".join(rows)


def no_teach_lines(ucl_id, e):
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
    e = yunlong[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]
    short_name = display_name.split(' (')[0]

    lines.append(f"### {sec_num} 云龙门 (Yunlong) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{short_name}")
    lines.append("**位置**：云龙门（room ID 待 clone_lib.ucl 与 room 文件核对）")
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
