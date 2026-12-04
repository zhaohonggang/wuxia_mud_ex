#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1608: render 华山剑宗 2 undocumented F_MASTER NPCs into doc-ready markdown (### 2.153-2.154).

丛不弃（cong_buqi, gen 13, shen_type=-1, swordsman）：LPC `attempt_apprentice` 直接
`command("say 老夫不想收徒。")` + return，**不调用 `permit_recruit`**，无条件拒收；
UCL 无 `apprentice` 块，无 `inquiries` 块；UCL `teach` 12 项（gongxian=0，family="华山剑宗"）
但受 LPC 门控不生效；无 ask_*/inquiry 绝招授予。

风清扬（feng, gen 0, shen_type=1, class=null）：LPC `attempt_apprentice` 自定义分支，**不调用
`permit_recruit`**——华山派/华山剑宗弟子 `say "走开！华山的弟子我一概不见。"` + return；
其余人 `say "我不收徒，你另请高明吧。"`；UCL 无 `apprentice` 块；UCL `teach` 15 项
（gongxian=0，family="华山剑宗"）受 LPC 门控不生效；UCL `inquiries` 8 × 独孤九剑破式
（`sect_master_unlock_perform`，perform_id="dugu-jiujian/po"）；UCL `no_teach` dugu_jiujian
max_level=100（check="feng_lonely_sword"）；UCL `recognize` 块 white-list sword/dugu-jiujian
（shen -100000..100000，weiwang<=10000，int>=39，sword>=100）。

Tables for `set_skill` (自身武功) are emitted directly from tools/master_skills_raw.json.
`teach_skills` for both NPCs are sourced from `data/world/clone_lib.ucl` `teach` 块 (verified against UCL reads):
- huashan_cong_buqi (line 25830): 12 items, family="华山剑宗", all gongxian=0; no `apprentice`/`inquiries` block
- huashan_feng (line 25929): 15 items, family="华山剑宗", all gongxian=0; `inquiries` 8 × 独孤九剑破式；`no_teach` dugu_jiujian max_level=100；`recognize` sword/dugu-jiujian 白名单
全部 2 位 LPC `attempt_apprentice` 非 null 但均直接拒绝，`permit_recruit_first=false`, `permit_recruit_called=false`。
跨区借用：LPC 位于 `kungfu/class/huashan/`，`create_family("华山剑宗")`。
"""
import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
huashan_jianzong = {e["file"]: e for e in RAW if e["family"] == "华山剑宗" and e["file"].startswith("huashan/")}
assert len(huashan_jianzong) == 2, len(huashan_jianzong)

FILE_ORDER = [
    "huashan/cong-buqi.c",
    "huashan/feng.c",
]
for f in FILE_ORDER:
    assert f in huashan_jianzong, f

OUT = Path("tools/huashan_jianzong_entries_generated.md")

# ---------------------------------------------------------------------------
# UCL `teach.teach_skills` (verified against UCL reads). gongxian=0 for all.
# Keyed by UCL character ID. Each: (武功, 可教上限, 消费贡献度)
# ---------------------------------------------------------------------------
TEACH_SKILLS = {
    "huashan_cong_buqi": [
        ("unarmed", 80, 0), ("sword", 160, 0), ("force", 120, 0),
        ("parry", 160, 0), ("dodge", 160, 0), ("literate", 50, 0),
        ("huashan_jian", 160, 0), ("huashan_xinfa", 120, 0),
        ("huashan_quanfa", 80, 0), ("huashan_zhangfa", 80, 0),
        ("huashan_shenfa", 160, 0),
    ],
    "huashan_feng": [
        ("force", 300, 0), ("zixia_shengong", 300, 0), ("huashan_xinfa", 280, 0),
        ("dodge", 300, 0), ("feiyan_huixiang", 300, 0), ("parry", 320, 0),
        ("sword", 320, 0), ("dugu_jiujian", 320, 0), ("strike", 280, 0),
        ("hunyuan_zhang", 280, 0), ("cuff", 280, 0), ("poyu_quan", 280, 0),
        ("literate", 280, 0), ("martial_cognize", 320, 0),
    ],
}

# UCL `no_teach` 块（JSON `no_teach` 均为 []，以 UCL 为准）。
# Keyed by UCL character ID. Each: (武功, max_level, check, 说明)
# ---------------------------------------------------------------------------
UCL_NO_TEACH = {
    "huashan_feng": [
        ("dugu_jiujian", 100, "feng_lonely_sword",
         'LPC `no_teach` 闭包 `(: teach_lonely_sword :)`（GAP #739）：已会独孤九剑 >100 时拒绝授艺，首次授艺前置 temp + 两句台词。'),
    ],
}

# UCL character IDs
# ---------------------------------------------------------------------------
UCL_ID = {
    "huashan/cong-buqi.c": "huashan_cong_buqi",
    "huashan/feng.c": "huashan_feng",
}

SECTION_TITLES = {
    "huashan/cong-buqi.c":   ("2.153", "丛不弃 (Cong Buqi)"),
    "huashan/feng.c":        ("2.154", "风清扬 (Feng Qingyang)"),
}

# ---------------------------------------------------------------------------
# Hand-written recruitment narrative blocks (LPC + UCL authoritative)
# Both: LPC `attempt_apprentice` 非 null 但直接拒绝，`permit_recruit_first=false`,
# `permit_recruit_called=false`，无 UCL `apprentice` 数值门槛块。
# Each: (gate_text_lines, note_line)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    'huashan/cong-buqi.c': (
        [
            '- LPC `cong-buqi.c` `attempt_apprentice(object ob)` 直接拒绝，**不调用 `permit_recruit(ob)`**：',
            '  `command("say 老夫不想收徒。");` + `return;`；不收任何徒弟。',
            '  JSON `permit_recruit_first=false`, `permit_recruit_called=false`（解析标记，实际不生效）。',
            '  UCL 无 `apprentice` 块，无 min_exp/min_skills/shen/gender 数值门控。',
            '  门神：LPC 直接拒绝，丛不弃不收任何徒弟。',
        ],
        '> 丛不弃为华山剑宗第十三代弟子（gen 13，shen_type=-1 阴面，职业 swordsman，LPC/UCL 均位于 `kungfu/class/huashan/` 但 `create_family("华山剑宗")`，跨区借用）。**不收徒**（LPC `attempt_apprentice` 直接拒绝，不调用 `permit_recruit`）。UCL 有 `teach` 块（12 项武功，gongxian=0，family="华山剑宗"），但受 LPC 门控不生效；无 `ask_*`/`inquiries` 绝招授予，无特殊问询。',
    ),
    'huashan/feng.c': (
        [
            '- LPC `feng.c` `attempt_apprentice(object ob)` 自定义分支，**不调用 `permit_recruit(ob)`**：',
            '  若玩家 `family/family_name == "华山派"` 或 `== "华山剑宗"` →',
            '    `command("say 走开！华山的弟子我一概不见。");` + `return;`（华山门下弟子走开）；',
            '  其余人 → `command("say 我不收徒，你另请高明吧。");`（拒收）。',
            '  JSON `permit_recruit_first=false`, `permit_recruit_called=false`（解析标记，实际不生效）。',
            '  UCL 无 `apprentice` 块，无 min_exp/min_skills/shen/gender 数值门控。',
            '  门神：LPC 直接拒绝，风清扬不收任何徒弟（华山门派弟子走开，其余人「我不收徒，你另请高明吧。」）。',
        ],
        '> 风清扬为华山剑宗长老（gen 0，shen_type=1 正派，职业 null，绰号「剑气冲霄」，LPC/UCL 均位于 `kungfu/class/huashan/` 但 `create_family("华山剑宗", 0, "高人")`，跨区借用）。**不收徒**（LPC `attempt_apprentice` 直接拒绝，不调用 `permit_recruit`）。UCL 有 `teach` 块（15 项武功，gongxian=0，family="华山剑宗"），但受 LPC 门控不生效；通过 `accept_ask`/`inquiries` 授予绝招 独孤九剑九式（破剑式/破刀式/破枪式/破鞭式/破索式/破掌式/破箭式/破气式）；UCL `no_teach` 屏蔽独孤九剑 max_level=100；`recognize` 块开放 sword/dugu-jiujian 白名单（shen -100000..100000、weiwang<=10000、int>=39、sword>=100）。',
    ),
}

# ---------------------------------------------------------------------------
# Per-NPC inquiry topic descriptions (from UCL `inquiries` + JSON `teach_pfm`).
# Keyed by LPC file. Each value: list of (topic_name, description).
# teach_pfm 为 []，inquiry_topics 为 []；风清扬 8 个 破式 为 UCL inquiries 块（sect_master_unlock_perform）。
# ---------------------------------------------------------------------------
INQUIRY_ENTRIES = {
    "huashan/cong-buqi.c": [],
    "huashan/feng.c": [
        ("破剑式", '→ UCL `inquiries` `sect_master_unlock_perform` 授予 `dugu-jiujian/po`（武器类型 sword），`min_potential=10`，`random_success=true`，`improve_skills=[sword, dugu-jiujian, martial-cognize]`。'),
        ("破刀式", '→ UCL `inquiries` `sect_master_unlock_perform` 授予 `dugu-jiujian/po`（武器类型 blade），`min_potential=10`，`random_success=true`，`improve_skills=[sword, dugu-jiujian, martial-cognize]`。'),
        ("破枪式", '→ UCL `inquiries` `sect_master_unlock_perform` 授予 `dugu-jiujian/po`（武器类型 staff），`min_potential=10`，`random_success=true`，`improve_skills=[sword, dugu-jiujian, martial-cognize]`。'),
        ("破鞭式", '→ UCL `inquiries` `sect_master_unlock_perform` 授予 `dugu-jiujian/po`（武器类型 hammer/club/dagger），`min_potential=10`，`random_success=true`，`improve_skills=[sword, dugu-jiujian, martial-cognize]`。'),
        ("破索式", '→ UCL `inquiries` `sect_master_unlock_perform` 授予 `dugu-jiujian/po`（武器类型 whip），`min_potential=10`，`random_success=true`，`improve_skills=[sword, dugu-jiujian, martial-cognize]`。'),
        ("破掌式", '→ UCL `inquiries` `sect_master_unlock_perform` 授予 `dugu-jiujian/po`（武器类型 unarmed/finger/claw/strike/hand/cuff），`min_potential=10`，`random_success=true`，`improve_skills=[sword, dugu-jiujian, martial-cognize]`。'),
        ("破箭式", '→ UCL `inquiries` `sect_master_unlock_perform` 授予 `dugu-jiujian/po`（武器类型 throwing），`min_potential=10`，`random_success=true`，`improve_skills=[sword, dugu-jiujian, martial-cognize]`。'),
        ("破气式", '→ UCL `inquiries` `sect_master_unlock_perform` 授予 `dugu-jiujian/po`（武器类型 force），`min_potential=10`，`random_success=true`，`improve_skills=[sword, dugu-jiujian, martial-cognize]`。'),
    ],
}


def skill_table(e, label):
    rows = [f"| {label} |", "|------|------|"]
    for s in e["set_skill"]:
        rows.append(f"| {s['skill']} | {s['level']} |")
    return "\n".join(rows)


def no_teach_lines(ucl_id, e):
    skills = e["no_teach"]
    ucl = UCL_NO_TEACH.get(ucl_id)
    out = []
    if skills:
        for sk in skills:
            out.append(f"- `{sk}` — LPC `set(\"no_teach/{sk}\")` 确认。")
    if ucl:
        for sk, mx, chk, desc in ucl:
            out.append(f"- `{sk}` — UCL `no_teach` 块 max_level={mx}，check={chk}：{desc}")
    if not skills and not ucl:
        out.append("- 无 `no_teach`（JSON 与 UCL 均无屏蔽武功）。")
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
    e = huashan_jianzong[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]
    short_name = display_name.split(' (')[0]

    lines.append(f"### {sec_num} 华山剑宗 (Huashan Jianzong) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{short_name}")
    lines.append('**位置**：华山剑宗（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/huashan/`，跨区借用 `create_family("华山剑宗")`）')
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
