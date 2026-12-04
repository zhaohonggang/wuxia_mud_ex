#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1614: render 大理段家 1 undocumented F_MASTER NPC into doc-ready markdown (### 2.177).

`tianlongsi/kurong.c` (枯荣大师, 大理段家, gen 14, class=bonze):
- JSON attempt_apprentice: null；UCL `characters "tianlongsi_kurong"` 有 `teach` 块但**无 `apprentice` 块**。
- teach_skills: lamaism (max 260, gongxian 0)、buddhism (max 260, gongxian 0)。
- recognize: allowed_skills = ["lamaism", "buddhism"]，shen_warn_below = -5000（低声望劝善非阻断），首次授艺置 mark/枯荣。
- no_teach: 10 项（literate, force, dodge, parry, finger, tiannan_step, kurong_changong, duanshi_xinfa, sun_finger, martial_cognize），各带 LPC 拒绝文案。
- inquiry_topics: 3 × ["六脉神剑/六脉神剑谱/六脉神剑剑谱", "me"] → UCL `inquiries` kind = "born_family_reply" (required_born_family = "段氏皇族")，纯文本回答，非武功授予。
- teach_pfm: []，accept_ask_body: null。

记为「无正式拜师流程 / 不收徒」（无 apprentice 块，LPC 无 attempt_apprentice），但保留 teach_skills + no_teach + recognize 供参考。

Tables for `set_skill` (自身武功) are emitted directly from tools/master_skills_raw.json.
"""
import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
dali = {e["file"]: e for e in RAW if e["family"] == "大理段家"}
assert len(dali) == 1, len(dali)

FILE_ORDER = [
    "tianlongsi/kurong.c",
]
for f in FILE_ORDER:
    assert f in dali, f

OUT = Path("tools/dali_kurong_entries_generated.md")

# UCL character IDs
UCL_ID = {
    "tianlongsi/kurong.c": "tianlongsi_kurong",
}

SECTION_TITLES = {
    "tianlongsi/kurong.c": ("2.177", "枯荣大师 (Kurong Dashi)"),
}

# ---------------------------------------------------------------------------
# Hand-written recruitment narrative blocks (LPC + UCL authoritative)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    'tianlongsi/kurong.c': (
        [
            '- LPC `tianlongsi/kurong.c` **无 `attempt_apprentice`**（`attempt_apprentice: null`），无自定义收徒逻辑，不调用 `permit_recruit`，无 `recruit` 收徒。',
            '  UCL `characters "tianlongsi_kurong"` 块：包含 `teach` 块（teach_skills lamaism/buddhism、recognize、no_teach），但**无 `apprentice` 块**——无正式收徒门控（无 min_exp/min_skills/shen/gender 数值门）。',
            '  `recognize` 块：`allowed_skills = ["lamaism", "buddhism"]`，`shen_warn_below = -5000`（侠义过低时劝善，非阻断拒绝），首次授艺置 `mark/枯荣`。',
            '  门神：无 `apprentice` 块，LPC 无 `attempt_apprentice`；枯荣大师不收任何正式徒弟，仅通过 recognize_apprentice 开放佛学两门武功学习。',
        ],
        '> 枯荣大师为天龙寺第十六代僧人（gen 14，男性，bonze，shen_type=1，combat_exp=2700000）。**不收正式徒弟**（UCL 无 `apprentice` 块，LPC 无 `attempt_apprentice`）。UCL `teach_skills` 仅开放 lamaism/佛学 两门（max=260，gongxian=0），其余 10 项自身武功列入 `no_teach`（逐字拒绝）。`inquiries` 为 3 条 `born_family_reply`（六脉神剑系列，required_born_family="段氏皇族"），纯文本回答，无绝招授予；teach_pfm 为 []，accept_ask_body 为 null。自身武功 12 项（见下表）。',
    ),
}

# ---------------------------------------------------------------------------
# UCL `no_teach` blocks (authoritative; JSON `no_teach` is [] for this NPC).
# ---------------------------------------------------------------------------
UCL_NO_TEACH = {
    "tianlongsi/kurong.c": [
        ("literate", "抱歉，想学文化请去找教书先生。"),
        ("force", "做人不要一味凶猛好杀，尽学一些杀伤人命的武技。"),
        ("dodge", "做人不要一味凶猛好杀，尽学一些杀伤人命的武技。"),
        ("parry", "做人不要一味凶猛好杀，尽学一些杀伤人命的武技。"),
        ("finger", "做人不要一味凶猛好杀，尽学一些杀伤人命的武技。"),
        ("tiannan_step", "做人不要一味凶猛好杀，尽学一些杀伤人命的武技。"),
        ("kurong_changong", "做人不要一味凶猛好杀，尽学一些杀伤人命的武技。"),
        ("duanshi_xinfa", "做人不要一味凶猛好杀，尽学一些杀伤人命的武技。"),
        ("sun_finger", "做人不要一味凶猛好杀，尽学一些杀伤人命的武技。"),
        ("martial_cognize", "做人不要一味凶猛好杀，尽学一些杀伤人命的武技。"),
    ],
}

# ---------------------------------------------------------------------------
# Per-NPC inquiry topic descriptions (from UCL `inquiries` + JSON `inquiry_topics`).
# ---------------------------------------------------------------------------
INQUIRY_ENTRIES = {
    "tianlongsi/kurong.c": [
        ("六脉神剑", "→ UCL `inquiries` kind = \"born_family_reply\"，required_born_family = \"段氏皇族\"；纯文本回答（msg_match/msg_other），非武功绝招授予。"),
        ("六脉神剑谱", "→ UCL `inquiries` kind = \"born_family_reply\"，required_born_family = \"段氏皇族\"；纯文本回答，非武功绝招授予。"),
        ("六脉神剑剑谱", "→ UCL `inquiries` kind = \"born_family_reply\"，required_born_family = \"段氏皇族\"；纯文本回答，非武功绝招授予。"),
    ],
}


def skill_table(e, label):
    rows = [f"| {label} |", "|------|------|"]
    for s in e["set_skill"]:
        rows.append(f"| {s['skill']} | {s['level']} |")
    return "\n".join(rows)


def no_teach_lines(ucl_id, e):
    skills = UCL_NO_TEACH.get(ucl_id, [])
    if not skills:
        return ["- 无 `no_teach`。", ""]
    out = []
    for sk, msg in skills:
        out.append(f"- `{sk}` — UCL `no_teach` 块：{msg}")
    return out + [""]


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
    e = dali[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]
    short_name = display_name.split(' (')[0]

    lines.append(f"### {sec_num} 大理段家 (Dali Royal Family) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{short_name}")
    lines.append("**位置**：天龙寺牟尼堂（`tianlongsi.ucl` room `munitang`）")
    lines.append('**数据文件**：`data/world/clone_lib.ucl` (characters "tianlongsi_kurong")；落位 `data/world/tianlongsi.ucl` room `munitang`')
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
    lines.append("- UCL `teach_skills` 仅开放 2 门（gongxian = 0，family = \"大理段家\"）：")
    lines.append("")
    lines.append("  1. `lamaism`（密宗，max = 260, gongxian = 0）")
    lines.append("  2. `buddhism`（佛学，max = 260, gongxian = 0）")
    lines.append("")
    lines.append("  `recognize` 块：`allowed_skills = [\"lamaism\", \"buddhism\"]`，`shen_warn_below = -5000`（侠义过低时劝善，非阻断）；首次授艺置 `mark/枯荣`。")
    lines.append("")
    lines.append(f"#### {short_name} ({ucl_id}) 自身武功 (LPC `{fname}`)")
    lines.append("")
    lines.append(skill_table(e, "武功 | 等级"))
    lines.append("")
    lines.append("#### 不可学习 (no_teach)")
    lines.append("")
    for line in no_teach_lines(fname, e):
        lines.append(line)
    lines.append("")
    lines.append("#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`")
    lines.append("")
    lines.append('- `teach_pfm` 为 []，`accept_ask_body` 为 null，JSON `inquiry_topics` 均为 `kind = "me"`（纯文本），非绝招授予。')
    lines.append("")
    for line in inquiry_lines(fname):
        lines.append(line)
    lines.append("---")
    lines.append("")

OUT.write_text(annotate_markdown("\n".join(lines)), encoding="utf-8")
print(f"Wrote {OUT} ({len(lines)} lines)")
