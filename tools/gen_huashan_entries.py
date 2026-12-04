#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1594: render 华山派 7 undocumented F_MASTER NPCs into doc-ready markdown (### 2.113-2.119).

Tables for `set_skill` (自身武功) and `no_teach` are emitted directly from tools/master_skills_raw.json.
`teach_skills` for cheng-buyou/feng-buping/lao/linghu/yue-wife are sourced from `data/world/clone_lib.ucl` `teach` 块
(verified against UCL reads: cheng 25759-25814, feng_buping 26333-26389, lao 26542-26601, linghu 94-173, yue_wife 342-421);
ai-laozhe/gao-laozhe 无 `teach` 块（无独立 UCL characters 块）。所有 teach gongxian=0。
绝招：cheng-buyou 天外飞龙/风扫落叶；feng-buping 风起云涌/夺命连环三仙剑；lao 截手式/飞絮飘渺/苍松式/剑掌五连环；
yue-wife 宁氏一剑 + 历练/历炼/锻炼 任务；linghu "琴谱" → give_item qin；ai-laozhe/gao-laozhe 无。
Narrative blocks (attempt_apprentice) are hand-written from LPC reads：
- ai-laozhe/gao-laozhe: recruit logic commented out，directly refuse "我不收徒弟！"（permit_recruit_first 字段为 true 但 LPC 实际不调用，按直接拒绝处理）。
- cheng-buyou/feng-buping/linghu: 直接拒绝，不调用 permit_recruit。
- lao: 调用 permit_recruit(ob)，shen < 0 拒绝，否则收徒（permit_recruit=true，min_shen=0）。
- yue-wife: call_out do_recruit，名额 3 + 2 秒延迟；apprentice 块 permit_recruit=true，gender=女性，min_shen=20000，min_skills 双门槛。
"""

import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
huashan = {e["file"]: e for e in RAW if e["family"] == "华山派" and e["file"].startswith("huashan/")}
assert len(huashan) == 7, len(huashan)

# Only 7 华山派 NPCs (exclude cong-buqi.c / feng.c = 华山剑宗)
FILE_ORDER = [
    "huashan/ai-laozhe.c",
    "huashan/cheng-buyou.c",
    "huashan/feng-buping.c",
    "huashan/gao-laozhe.c",
    "huashan/lao.c",
    "huashan/linghu.c",
    "huashan/yue-wife.c",
]
for f in FILE_ORDER:
    assert f in huashan, f

OUT = Path("tools/huashan_entries_generated.md")

# ---------------------------------------------------------------------------
# UCL `teach.teach_skills` (verified against UCL reads). gongxian=0 for all.
# Keyed by UCL character ID. None = 无 teach 块（ai-laozhe / gao-laozhe 无独立 UCL characters 块）。
# Each: (武功, 可教上限, 消费贡献度)
# ---------------------------------------------------------------------------
TEACH_SKILLS = {
    "huashan_cheng_buyou": [
        ("unarmed", 240, 0), ("cuff", 240, 0), ("strike", 240, 0), ("huashan_zhang", 240, 0),
        ("sword", 280, 0), ("force", 200, 0), ("parry", 280, 0), ("dodge", 240, 0),
        ("literate", 150, 0), ("huashan_jian", 280, 0), ("huashan_xinfa", 200, 0),
        ("huashan_quan", 200, 0), ("huashan_shenfa", 240, 0),
    ],
    "huashan_feng_buping": [
        ("unarmed", 240, 0), ("cuff", 240, 0), ("strike", 240, 0), ("huashan_zhang", 240, 0),
        ("sword", 280, 0), ("force", 200, 0), ("parry", 280, 0), ("dodge", 240, 0),
        ("literate", 150, 0), ("huashan_jian", 280, 0), ("huashan_xinfa", 200, 0),
        ("huashan_quan", 200, 0), ("huashan_shenfa", 240, 0),
    ],
    "huashan_lao": [
        ("unarmed", 120, 0), ("sword", 140, 0), ("force", 140, 0), ("cuff", 120, 0),
        ("strike", 120, 0), ("parry", 120, 0), ("dodge", 120, 0), ("literate", 100, 0),
        ("martial_cognize", 100, 0), ("huashan_jian", 140, 0), ("huashan_xinfa", 140, 0),
        ("huashan_quan", 120, 0), ("huashan_zhang", 120, 0), ("huashan_shenfa", 120, 0),
    ],
    "huashan_linghu": [
        ("blade", 200, 0), ("cuff", 200, 0), ("feiyan_huixiang", 200, 0), ("strike", 200, 0),
        ("huashan_zhang", 200, 0), ("unarmed", 200, 0), ("huashan_quan", 120, 0), ("force", 200, 0),
        ("yijinjing", 200, 0), ("dodge", 200, 0), ("parry", 220, 0), ("sword", 240, 0),
        ("huashan_jian", 240, 0), ("chongling_jian", 240, 0), ("dugu_jiujian", 240, 0),
        ("literate", 140, 0), ("tanqin_jifa", 240, 0), ("xiaoao_jianghu", 240, 0),
        ("qingxin_pushan", 240, 0),
    ],
    "huashan_yue_wife": [
        ("unarmed", 240, 0), ("cuff", 240, 0), ("strike", 240, 0), ("sword", 260, 0),
        ("blade", 260, 0), ("force", 260, 0), ("parry", 240, 0), ("dodge", 240, 0),
        ("literate", 180, 0), ("huashan_jian", 260, 0), ("shunv_jian", 260, 0),
        ("fanliangyi_dao", 260, 0), ("huashan_xinfa", 260, 0), ("huashan_quan", 240, 0),
        ("poyu_quan", 240, 0), ("huashan_zhang", 240, 0), ("hunyuan_zhang", 240, 0),
        ("huashan_shenfa", 240, 0), ("martial_cognize", 200, 0),
    ],
    # ai-laozhe / gao-laozhe: 无独立 UCL characters 块
}

# ---------------------------------------------------------------------------
# UCL character IDs
# ---------------------------------------------------------------------------
UCL_ID = {
    "huashan/ai-laozhe.c": None,
    "huashan/cheng-buyou.c": "huashan_cheng_buyou",
    "huashan/feng-buping.c": "huashan_feng_buping",
    "huashan/gao-laozhe.c": None,
    "huashan/lao.c": "huashan_lao",
    "huashan/linghu.c": "huashan_linghu",
    "huashan/yue-wife.c": "huashan_yue_wife",
}

SECTION_TITLES = {
    "huashan/ai-laozhe.c":   ("2.113", "矮老者 (Ai Lao Zhe)"),
    "huashan/cheng-buyou.c": ("2.114", "成不忧 (Cheng Buyou)"),
    "huashan/feng-buping.c": ("2.115", "封不平 (Feng Buping)"),
    "huashan/gao-laozhe.c":  ("2.116", "高老者 (Gao Lao Zhe)"),
    "huashan/lao.c":         ("2.117", "劳德诺 (Lao Denuo)"),
    "huashan/linghu.c":      ("2.118", "令狐冲 (Linghu Chong)"),
    "huashan/yue-wife.c":    ("2.119", "岳夫人 (Yue Furen)"),
}

# ---------------------------------------------------------------------------
# Hand-written attempt_apprentice narrative blocks (LPC authoritative)
# Each: (gate_text_lines, note_line)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    "huashan/ai-laozhe.c": (
        [
            "- LPC `ai-laozhe.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit(ob)`**，直接拒绝：",
            "  `command(\"say 我不收徒弟！\");` + `return;`；不收任何徒弟。",
            "  原 `permit_recruit` 相关门控逻辑在 LPC 源码中被 `/* ... */` 注释掉，不生效；",
            "  `permit_recruit_first=true`/`permit_recruit_called=true` 为解析层面标记，**实际行为为直接拒绝**。",
            "  UCL 无 `apprentice` 数值门槛块（无独立 `characters` 块）。",
        ],
        "> 矮老者为华山派十二代弟子，**不收徒弟**（LPC 直接拒绝，招收逻辑被注释）。无独立 UCL `characters` 块，不授武功。",
    ),
    "huashan/cheng-buyou.c": (
        [
            "- LPC `cheng-buyou.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit(ob)`**，直接拒绝：",
            "  `command(\"say 老夫从不收徒。\");`；不收任何徒弟。",
            "  UCL 无 `apprentice` 数值门槛块；`permit_recruit_first=false`。",
        ],
        "> 成不忧为华山剑宗第十三代弟子（归附于华山派条目，family=`华山派`），**不收徒弟**（LPC 直接拒绝，不调用 `permit_recruit`）。UCL 虽有 `teach` 块（13 项武功，gongxian=0），但受 LPC 门控不生效；通过 `accept_ask` 授予绝招“天外飞龙”、“风扫落叶”（`sect_master_grant`）。",
    ),
    "huashan/feng-buping.c": (
        [
            "- LPC `feng-buping.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit(ob)`**，直接拒绝：",
            "  `command(\"say 我从不收徒弟！\");` + `return;`；不收任何徒弟。",
            "  UCL 无 `apprentice` 数值门槛块；`permit_recruit_first=false`。",
        ],
        "> 封不平为华山剑宗第十三代弟子（归附于华山派条目，family=`华山派`），**不收徒弟**（LPC 直接拒绝，不调用 `permit_recruit`）。UCL 虽有 `teach` 块（13 项武功，gongxian=0），但受 LPC 门控不生效；通过 `accept_ask` 授予绝招“风起云涌”、“夺命连环三仙剑”（`sect_master_grant`）。",
    ),
    "huashan/gao-laozhe.c": (
        [
            "- LPC `gao-laozhe.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit(ob)`**，直接拒绝：",
            "  `command(\"say 我不收徒弟！\");` + `return;`；不收任何徒弟。",
            "  原 `permit_recruit` 相关门控逻辑在 LPC 源码中被 `/* ... */` 注释掉，不生效；",
            "  `permit_recruit_first=true`/`permit_recruit_called=true` 为解析层面标记，**实际行为为直接拒绝**。",
            "  UCL 无 `apprentice` 数值门槛块（无独立 `characters` 块）。",
        ],
        "> 高老者为华山派十二代弟子，**不收徒弟**（LPC 直接拒绝，招收逻辑被注释）。无独立 UCL `characters` 块，不授武功。",
    ),
    "huashan/lao.c": (
        [
            "- LPC `lao.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，再按 `shen` 门控：",
            "  `if (ob->query(\"shen\") < 0)` → `command(\"shake\")` + `command(\"say 我华山派乃名门正派，不收你这种心术不正之徒！\");` + `return;`；",
            "  否则 `command(\"say 好吧，我就收下你了。\");` + `command(\"recruit \" + ob->query(\"id\"));` 收徒。",
            "  UCL `apprentice` 块：`permit_recruit=true`，`min_shen=0`（即 shen>=0 即可）。",
        ],
        "> 劳德诺为华山派十四代弟子（岳不群二弟子），**收徒**（`permit_recruit=true`，`min_shen=0`，拒收恶人 shen<0）。UCL 有 `teach` 块（13 项武功，gongxian=0）与 4 项 `sect_master_grant` 绝招。",
    ),
    "huashan/linghu.c": (
        [
            "- LPC `linghu.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit(ob)`**，直接拒绝：",
            "  `command(\"say 我一生最喜欢逍遥自在，想入华山派还是找我师傅吧！\");` + `return ;`；不收任何徒弟。",
            "  UCL 无 `apprentice` 数值门槛块；`permit_recruit_first=false`。",
            "  UCL 有 `recognize` 块（GAP #741）：只认「弹琴技法」、「笑傲江湖曲」、「清心普善咒」三门琴艺，其他技能求艺一律拒绝。",
        ],
        "> 令狐冲为华山派十四代弟子（大师兄），**不收徒弟**（LPC 直接拒绝，不调用 `permit_recruit`）。UCL 有 `teach` 块（19 项武功，gongxian=0）+ `no_teach`（少林易筋经、独孤九剑）+ `recognize` 琴艺白名单；问询「琴谱」→ `give_item` 赠予 qin 秘籍。",
    ),
    "huashan/yue-wife.c": (
        [
            "- LPC `yue-wife.c` 自定义 `attempt_apprentice(object ob)`，**不直接调用 `permit_recruit(ob)`**，走 `call_out('do_recruit', 2, ob)`（2 秒延迟收徒）：",
            "  若 `query(\"apprentice_available\")` 为真且无进行中的 `do_recruit`，则延迟 2 秒收徒；否则 `command(\"say 今天好累哟。\");` 拒绝。",
            "  名额 3（reset 时重设）。",
            "  UCL `apprentice` 块：`permit_recruit=true`，`gender=女性`，`min_shen=20000`，`min_skills={huashan_xinfa:140, huashan_jian:140}`。",
        ],
        "> 岳夫人（宁中则）为华山派十三代弟子（掌门夫人），**收徒**（`permit_recruit=true`，仅限女性，`min_shen>=20000`，`huashan_xinfa>=140` 且 `huashan_jian>=140`，名额 3 + 2 秒延迟）。UCL 有 `teach` 块（18 项武功，gongxian=0）与 1 项 `sect_master_grant` 绝招“宁氏一剑”及“历练/历炼/锻炼”历练任务。",
    ),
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
    for topic_name, fn in topics:
        n += 1
        if fname == "huashan/linghu.c" and fn == "me":
            out.append(f"  {n}. `{topic_name}` → `give_item` 赠予 qin 秘籍（令狐冲琴谱，非武功绝招）")
        else:
            out.append(f"  {n}. `{topic_name}` → 普通问询（`ask_{fn}()`，非武功绝招）")
    return out + [""]


lines = []

for fname in FILE_ORDER:
    e = huashan[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]

    lines.append(f"### {sec_num} 华山派 (Huashan Sect) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{display_name.split(' (')[0]}")
    lines.append("**位置**：华山派（room ID 待 clone_lib.ucl 与 room 文件核对）")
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
    lines.append(f"#### {display_name.split(' (')[0]} ({ucl_id or fname.replace('.c','')}) 自身武功 (LPC `{fname}`)")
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
