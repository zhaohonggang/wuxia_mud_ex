#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1610: render 欧阳世家 1 undocumented F_MASTER NPC into doc-ready markdown (### 2.156).

欧阳克（ouyang/ouyangke.c, gen 6, shen_type=-1, class=null, 男性，绰号「玉面蛇心」，title「白驼山少庄主」，create_family("欧阳世家", 6, "传人")）：

- LPC `ouyangke.c` `attempt_apprentice(object ob)`：
  1. 女性且 `born_family != "欧阳世家"` → 拒绝（说「做我的小妾吧」）返回；
  2. `if (! permit_recruit(ob)) return;`（LPC 无自定义 permit_recruit，走 F_MASTER/UCL `gate_order=lpc_ouyang` 门控）；
  3. 通过后 `recruit` + 送「引路神蛇」口诀并 `set("special/shenshe", 1)`。
- UCL `apprentice` 块：`gate_order = "lpc_ouyang"`，`required_born_family = "欧阳世家"`（born_family_deny），`reject_student_names = ["欧阳锋","欧阳克"]`，`female_born_family_deny`（小妾拒绝），`betray_sect_deny`/`betray_times_deny`/`other_family_deny`，`accept_msg = "好... 很好！"`，收徒后 `post_recruit_say/whisper` 送引路神蛇口诀并设 `special/shenshe`。
- 门神：仅收 欧阳世家 出生弟子，拒收名为「欧阳锋/欧阳克」者，女性非本家出生→小妾拒绝；叛教/多次叛教/入他派均拒。
- UCL `teach` 块：`teach_skills` 仅 `lingshe_quan`（max=130, gongxian=0）；`no_teach`：`lingshe_quan` 锁在 mark `can_learn/lingshe-quan/ke`（require_mark_only=true，否则「没拜师就想学？」）；其余 17 项均字符串「我可没答应教你其他武功。」→ 实质对外不教武功（拜师并获 mark 后方可学蛇拳）。
- `inquiries`：2 × give_item「引路神蛇/神蛇」→ item `baituo:shenshe`，family 欧阳世家，cooldown 900s（`ask_shenshe` temp），非绝招授予。
- `teach_pfm` 为 []，`accept_ask_body` 为 null，`no_teach` JSON 为 []（以 UCL 为准）。
- 自身武功 18 项（force 130 → literate 100，hamagong/baituo-xinfa/lingshe-quan/medical/baituo-michuan 峰值 150/140/130）。

Tables for `set_skill` (自身武功) are emitted directly from tools/master_skills_raw.json.
`teach_skills` sourced from `data/world/clone_lib.ucl` `teach` 块 (verified against UCL reads).
"""

import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
ouyang = {e["file"]: e for e in RAW if e["family"] == "欧阳世家" and e["file"].startswith("ouyang/")}
assert len(ouyang) == 1, len(ouyang)

FILE_ORDER = [
    "ouyang/ouyangke.c",
]
for f in FILE_ORDER:
    assert f in ouyang, f

OUT = Path("tools/ouyangjia_entries_generated.md")

# ---------------------------------------------------------------------------
# UCL `teach.teach_skills` (verified against clone_lib.ucl reads).
# Keyed by UCL character ID. Each: (武功, 可教上限, 消费贡献度)
# ---------------------------------------------------------------------------
TEACH_SKILLS = {
    "ouyang_ouyangke": [
        ("lingshe_quan", 130, 0),
    ],
}

# UCL character IDs
UCL_ID = {
    "ouyang/ouyangke.c": "ouyang_ouyangke",
}

SECTION_TITLES = {
    "ouyang/ouyangke.c": ("2.156", "欧阳克 (Ouyang Ke)"),
}

# ---------------------------------------------------------------------------
# Hand-written recruitment narrative blocks (LPC + UCL authoritative)
# Each: (gate_text_lines, note_line)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    'ouyang/ouyangke.c': (
        [
            '- LPC `ouyangke.c` `attempt_apprentice(object ob)`：',
            '  1. 若玩家 `gender == "女性"` 且 `born_family != "欧阳世家"` →',
            '     `message_vision(... "这位真乃我的红颜知己，可惜家规所限，不能传你武功，你还还是做我的小妾吧。");` + `return;`（拒收，改做小妾）；',
            '  2. `if (! permit_recruit(ob)) return;`（LPC 无自定义 `permit_recruit`，走 UCL `gate_order = "lpc_ouyang"` 门控）；',
            '  3. 通过后 `command("recruit " + ob->query("id"))`，',
            '     若未持 `special/shenshe` → `say` + `whisper` 引路神蛇口诀，`set("special/shenshe", 1)`。',
            '  JSON `permit_recruit_first=false`, `permit_recruit_called=true`（解析标记；实际门控由 UCL `apprentice` + LPC default permit_recruit 执行）。',
            '  UCL `apprentice` 块：`gate_order = "lpc_ouyang"`，`required_born_family = "欧阳世家"`（born_family_deny），`reject_student_names = ["欧阳锋","欧阳克"]`，`female_born_family_deny`（小妾拒绝），`betray_sect_deny`/`betray_times_deny`/`other_family_deny`，`accept_msg = "好... 很好！"`，',
            '     收徒后 `post_recruit_say/whisper` 送引路神蛇口诀并设 `special/shenshe`。',
            '  门神：仅收 欧阳世家 出生弟子；拒收「欧阳锋/欧阳克」重名；女性非本家出生→小妾拒绝；叛教/多次叛教/入他派均拒。',
        ],
        '> 欧阳克为白驼山少庄主（gen 6，shen_type=-1 阴面，职业 null，男性，绰号「玉面蛇心」，`create_family("欧阳世家", 6, "传人")`，LPC/UCL 均位于 `kungfu/class/ouyang/`）。**极窄门槛收徒**：仅收 欧阳世家 出生弟子，拒收「欧阳锋/欧阳克」重名，女性非本家出生→「做我的小妾吧」拒绝，叛教/入他派均拒（UCL `apprentice { gate_order="lpc_ouyang", required_born_family="欧阳世家", ... }`）。LPC `attempt_apprentice` 先按女性非本家→小妾拒绝，再 `permit_recruit`，通过后 `recruit` 并送「引路神蛇」口诀。UCL `teach_skills` 仅 `lingshe_quan`（max=130, gongxian=0），但 `no_teach` 锁在 mark `can_learn/lingshe-quan/ke` 后，其余 17 项字符串拒绝 → 实质对外不教武功；问询「引路神蛇/神蛇」→ 给物品 `baituo:shenshe`（family 欧阳世家，900s 冷却）。',
    ),
}

# ---------------------------------------------------------------------------
# UCL `no_teach` 块（JSON `no_teach` 为 []，以 UCL 为准）。
# Keyed by UCL character ID. Each: (武功, 说明)
# ---------------------------------------------------------------------------
UCL_NO_TEACH = {
    "ouyang_ouyangke": [
        ("lingshe_quan",
         'UCL `no_teach` 闭包 unlock（mark=`can_learn/lingshe-quan/ke`，require_mark_only=true，locked="干嘛？没拜师就想向本少爷学东西？"`）：仅已获 mark 的欧阳世家弟子方可学蛇拳。'),
    ],
}

# UCL `teach.no_teach` 逐字拒绝的武功（除 lingshe_quan 外全部）。
NO_TEACH_STRING_SKILLS = [
    "cuff", "dodge", "parry", "force", "staff", "training", "hamagong",
    "baituo_xinfa", "chanchu_bufa", "baibian_daxue", "poison", "finger",
    "shedu_qiqiao", "medical", "baituo_michuan", "literate",
]

# ---------------------------------------------------------------------------
# Per-NPC inquiry topic descriptions (from UCL `inquiries` + JSON `inquiry_topics`).
# Keyed by LPC file. Each value: list of (topic_name, description).
# teach_pfm 为 []，accept_ask_body 为 null；2 个 ask 为 give_item（非绝招授予）。
# ---------------------------------------------------------------------------
INQUIRY_ENTRIES = {
    "ouyang/ouyangke.c": [
        ("引路神蛇", '→ UCL `inquiries` `give_item` 授予物品 `baituo:shenshe`（引路神蛇），`family = "欧阳世家"`，`cooldown_temp = "ask_shenshe"`，`cooldown_seconds = 900`，`cooldown_deny = "我不是刚刚给你一条吗？你怎么还要？"`，`success = "嗯，你可得收好了！别到处乱放。"`，`unique = false`，`count = shenshe_count`（reset_interval 900s，reset 5 条）。LPC `ask_shenshe`：900s 内重复询问拒绝。'),
        ("神蛇", '→ 同上，`give_item` 授予 `baituo:shenshe`，`match = "shenshe"`，同 900s 冷却与 5 条重置配额。'),
    ],
}


def skill_table(e, label):
    rows = [f"| {label} |", "|------|------|"]
    for s in e["set_skill"]:
        rows.append(f"| {s['skill']} | {s['level']} |")
    return "\n".join(rows)


def teach_table(ucl_id):
    skills = TEACH_SKILLS.get(ucl_id)
    if not skills:
        return ["- 无 `teach` 块，不授武功。", ""]
    rows = ["| 武功 | 可教上限 | 消费贡献度 |", "|------|----------|----------|"]
    for sk, mx, gx in skills:
        rows.append(f"| {sk} | {mx} | {gx} |")
    return rows + [""]


def no_teach_lines(ucl_id, e):
    skills = e["no_teach"]
    out = []
    ucl = UCL_NO_TEACH.get(ucl_id, [])
    for sk, desc in ucl:
        out.append(f'- `{sk}` — {desc}')
    for sk in NO_TEACH_STRING_SKILLS:
        out.append(f'- `{sk}` — UCL `no_teach` 字符串：`"我可没答应教你其他武功。"`，逐字拒绝。')
    if not skills and not ucl and not NO_TEACH_STRING_SKILLS:
        out.append("- 无 `no_teach`（JSON 与 UCL 均无屏蔽武功）。")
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
    e = ouyang[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]
    short_name = display_name.split(' (')[0]

    lines.append(f"### {sec_num} 欧阳世家 (Ouyang Sect) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{short_name}")
    lines.append("**位置**：白驼山/欧阳世家（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/ouyang/`）")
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
    lines.append("- 无 `ask_skill1`–`ask_skill4` 绝招授予；`teach_pfm` 为 []，`accept_ask_body` 为 null。")
    lines.append("")
    for line in inquiry_lines(fname):
        lines.append(line)
    lines.append("---")
    lines.append("")

OUT.write_text(annotate_markdown("\n".join(lines)), encoding="utf-8")
print(f"Wrote {OUT} ({len(lines)} lines)")
