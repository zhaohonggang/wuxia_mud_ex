#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1595: render 逍遥派 7 undocumented F_MASTER NPCs into doc-ready markdown (### 2.120-2.126).

Tables for `set_skill` (自身武功) and `no_teach` are emitted directly from tools/master_skills_raw.json.
`teach_skills` for all 7 NPCs are sourced from `data/world/clone_lib.ucl` `teach` 块
(verified against UCL reads: fanbail 56994-57011, fengas 57125-57142, goudu 57249-57265,
kanggl 57338-57356, shiqingl 57434-57450, wulingj 57745-57762, xuemuh 58210-58228);
all teach gongxian=0。无 `no_teach`，无 `teach_pfm`。
绝招：全部 7 位 JSON `teach_pfm` 为空；`inquiry_topics` 均为物品赠予/文本问询（非武功绝招）：
- 冯阿三: "铁八卦"→npc_item_grant, "布阵箱"→npc_item_grant
- 苟读: "论语"→npc_item_grant
- 薛慕华: "疗伤"→纯文本回答
Narrative blocks (attempt_apprentice) are hand-written from LPC reads：7 位均调用 `permit_recruit(ob)`，
再按 `int` + `xiaoyao-xinfa` 数值门控收徒，无直接拒绝。
"""

import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
xiaoyao = {e["file"]: e for e in RAW if e["family"] == "逍遥派" and e["file"].startswith("xiaoyao/")}
assert len(xiaoyao) == 7, len(xiaoyao)

FILE_ORDER = [
    "xiaoyao/fanbail.c",
    "xiaoyao/fengas.c",
    "xiaoyao/goudu.c",
    "xiaoyao/kanggl.c",
    "xiaoyao/shiqingl.c",
    "xiaoyao/wulingj.c",
    "xiaoyao/xuemuh.c",
]
for f in FILE_ORDER:
    assert f in xiaoyao, f

OUT = Path("tools/xiaoyao_entries_generated.md")

# ---------------------------------------------------------------------------
# UCL `teach.teach_skills` (verified against UCL reads). gongxian=0 for all.
# Keyed by UCL character ID. Each: (武功, 可教上限, 消费贡献度)
# ---------------------------------------------------------------------------
TEACH_SKILLS = {
    "xiaoyao_fanbail": [
        ("force", 180, 0), ("xiaoyao_xinfa", 180, 0), ("dodge", 160, 0), ("feiyan_zoubi", 160, 0),
        ("strike", 160, 0), ("panyang_zhang", 160, 0), ("hand", 160, 0), ("qingyun_shou", 160, 0),
        ("parry", 160, 0), ("blade", 160, 0), ("ruyi_dao", 160, 0), ("chess", 240, 0),
        ("literate", 160, 0), ("martial_cognize", 160, 0),
    ],
    "xiaoyao_fengas": [
        ("force", 120, 0), ("xiaoyao_xinfa", 120, 0), ("dodge", 120, 0), ("feiyan_zoubi", 120, 0),
        ("strike", 100, 0), ("panyang_zhang", 100, 0), ("hand", 100, 0), ("qingyun_shou", 100, 0),
        ("parry", 120, 0), ("blade", 120, 0), ("ruyi_dao", 120, 0), ("literate", 100, 0),
        ("qimen_wuxing", 180, 0), ("martial_cognize", 100, 0),
    ],
    "xiaoyao_goudu": [
        ("force", 120, 0), ("xiaoyao_xinfa", 120, 0), ("dodge", 100, 0), ("feiyan_zoubi", 100, 0),
        ("strike", 100, 0), ("panyang_zhang", 100, 0), ("hand", 100, 0), ("qingyun_shou", 100, 0),
        ("parry", 100, 0), ("blade", 80, 0), ("ruyi_dao", 80, 0), ("literate", 220, 0),
        ("martial_cognize", 80, 0),
    ],
    "xiaoyao_kanggl": [
        ("force", 180, 0), ("xiaoyao_xinfa", 180, 0), ("dodge", 160, 0), ("feiyan_zoubi", 160, 0),
        ("strike", 160, 0), ("panyang_zhang", 160, 0), ("hand", 160, 0), ("qingyun_shou", 160, 0),
        ("parry", 160, 0), ("blade", 180, 0), ("ruyi_dao", 180, 0), ("literate", 140, 0),
        ("tanqin_jifa", 220, 0), ("qiuyue_lai", 220, 0), ("martial_cognize", 160, 0),
    ],
    "xiaoyao_shiqingl": [
        ("force", 80, 0), ("xiaoyao_xinfa", 80, 0), ("dodge", 100, 0), ("feiyan_zoubi", 100, 0),
        ("strike", 80, 0), ("panyang_zhang", 80, 0), ("hand", 80, 0), ("qingyun_shou", 80, 0),
        ("parry", 80, 0), ("blade", 80, 0), ("ruyi_dao", 80, 0), ("literate", 120, 0),
        ("martial_cognize", 80, 0),
    ],
    "xiaoyao_wulingj": [
        ("force", 140, 0), ("xiaoyao_xinfa", 140, 0), ("dodge", 120, 0), ("feiyan_zoubi", 120, 0),
        ("strike", 120, 0), ("panyang_zhang", 120, 0), ("hand", 120, 0), ("qingyun_shou", 120, 0),
        ("parry", 120, 0), ("blade", 120, 0), ("ruyi_dao", 120, 0), ("drawing", 240, 0),
        ("literate", 140, 0), ("martial_cognize", 120, 0),
    ],
    "xiaoyao_xuemuh": [
        ("force", 160, 0), ("xiaoyao_xinfa", 160, 0), ("dodge", 140, 0), ("feiyan_zoubi", 140, 0),
        ("strike", 160, 0), ("panyang_zhang", 160, 0), ("hand", 160, 0), ("qingyun_shou", 160, 0),
        ("parry", 160, 0), ("blade", 140, 0), ("ruyi_dao", 140, 0), ("xiaoyao_qixue", 220, 0),
        ("medical", 220, 0), ("literate", 120, 0), ("martial_cognize", 140, 0),
    ],
}

# ---------------------------------------------------------------------------
# UCL character IDs
# ---------------------------------------------------------------------------
UCL_ID = {
    "xiaoyao/fanbail.c": "xiaoyao_fanbail",
    "xiaoyao/fengas.c": "xiaoyao_fengas",
    "xiaoyao/goudu.c": "xiaoyao_goudu",
    "xiaoyao/kanggl.c": "xiaoyao_kanggl",
    "xiaoyao/shiqingl.c": "xiaoyao_shiqingl",
    "xiaoyao/wulingj.c": "xiaoyao_wulingj",
    "xiaoyao/xuemuh.c": "xiaoyao_xuemuh",
}

SECTION_TITLES = {
    "xiaoyao/fanbail.c":   ("2.120", "范百龄 (Fan Baileng)"),
    "xiaoyao/fengas.c":    ("2.121", "冯阿三 (Feng Asan)"),
    "xiaoyao/goudu.c":     ("2.122", "苟读 (Gou Du)"),
    "xiaoyao/kanggl.c":    ("2.123", "康广陵 (Kang Guangling)"),
    "xiaoyao/shiqingl.c":  ("2.124", "石清露 (Shi Qinglu)"),
    "xiaoyao/wulingj.c":   ("2.125", "吴领军 (Wu Lingjun)"),
    "xiaoyao/xuemuh.c":    ("2.126", "薛慕华 (Xue Muhua)"),
}

# ---------------------------------------------------------------------------
# Hand-written attempt_apprentice narrative blocks (LPC authoritative)
# All 7: attempt_apprentice calls `permit_recruit(ob)` first, then int + xiaoyao-xinfa gates.
# Each: (gate_text_lines, note_line)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    "xiaoyao/fanbail.c": (
        [
            "- LPC `fanbail.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，再按 `int` + `xiaoyao-xinfa` 门控：",
            "  `if (ob->query_int() < 27)` → `command(\"sigh\")` + `command(\"say 学习棋道要求悟性极高之人，我看你并不适合。\");` + `return;`；",
            "  `if (ob->query_skill(\"xiaoyao-xinfa\", 1) < 30)` → `command(\"sigh\")` + `command(\"say 你连本门的入门心法都没有学好，教我如何收你？\");` + `return;`；",
            "  否则 `command(\"say 好吧，既然如此，我就收下你了。\");` + `command(\"recruit \" + ob->query(\"id\"));` 收徒。",
            "  UCL `apprentice` 块：`permit_recruit=true`，`hard_min_int=27`，`min_per=28`，`min_skills={xiaoyao_xinfa:30}`。",
        ],
        "> 范百龄为逍遥派三代弟子（苏星河二弟子，棋迷），**收徒**（`permit_recruit=true`，`int>=27`，`xiaoyao-xinfa>=30`，`per>=28`）。UCL 有 `teach` 块（14 项武功，gongxian=0），无绝招授予。",
    ),
    "xiaoyao/fengas.c": (
        [
            "- LPC `fengas.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，再按 `int` 门控：",
            "  `if (ob->query_int() < 26)` → `command(\"say 你脑袋又不灵光，能跟我做什么？\");` + `return;`；",
            "  否则 `command(\"say 好吧，我就收下你了，多干活，少说话！\");` + `command(\"recruit \" + ob->query(\"id\"));` 收徒。",
            "  UCL `apprentice` 块：`permit_recruit=true`，`hard_min_int=26`，`min_per=28`。",
        ],
        "> 冯阿三为逍遥派三代弟子（巧匠），**收徒**（`permit_recruit=true`，`int>=26`，`per>=28`）。UCL 有 `teach` 块（14 项武功，gongxian=0）；问询「铁八卦」、「布阵箱」→ `npc_item_grant` 赠予物品（非武功绝招）。",
    ),
    "xiaoyao/goudu.c": (
        [
            "- LPC `goudu.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，再按 `int` 门控：",
            "  `if (ob->query_int() < 26)` → `command(\"say 这个…你的头脑太不开窍…怎么能够逍遥？\");` + `return;`；",
            "  否则 `command(\"say 甚好，甚好！\");` + `command(\"say 有徒至远方来，不矣乐呼。\");` + `command(\"recruit \" + ob->query(\"id\"));` 收徒。",
            "  UCL `apprentice` 块：`permit_recruit=true`，`hard_min_int=26`，`min_per=28`。",
        ],
        "> 苟读为逍遥派三代弟子（书呆），**收徒**（`permit_recruit=true`，`int>=26`，`per>=28`）。UCL 有 `teach` 块（13 项武功，gongxian=0）；问询「论语」→ `npc_item_grant` 赠予《论语》旧书（非武功绝招）。",
    ),
    "xiaoyao/kanggl.c": (
        [
            "- LPC `kanggl.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，再按 `int` + `xiaoyao-xinfa` 门控：",
            "  `if (ob->query_int() < 28)` → `command(\"hmm\")` + `command(\"say 你的悟性太差，怎么学我的琴技？\");` + `return;`；",
            "  `if (ob->query_skill(\"xiaoyao-xinfa\", 1) < 30)` → `command(\"sigh\")` + `command(\"say 你连本门的入门心法都没有学好，教我如何收你？\");` + `return;`；",
            "  否则 `command(\"say 好吧，我收你为徒，多学些东西，别整天就想着练武。\");` + `command(\"recruit \" + ob->query(\"id\"));` 收徒。",
            "  UCL `apprentice` 块：`permit_recruit=true`，`hard_min_int=28`，`min_per=28`，`min_skills={xiaoyao_xinfa:30}`。",
        ],
        "> 康广陵为逍遥派三代弟子（琴颠），**收徒**（`permit_recruit=true`，`int>=28`，`xiaoyao-xinfa>=30`，`per>=28`）。UCL 有 `teach` 块（15 项武功，gongxian=0），无绝招授予。",
    ),
    "xiaoyao/shiqingl.c": (
        [
            "- LPC `shiqingl.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，再按 `int` 门控：",
            "  `if (ob->query_int() < 25)` → `command(\"say 唉，你悟性太差，逍遥派是不会收留的。\");` + `return;`；",
            "  否则 `command(\"say …嗯…那你以后就跟着我吧。\");` + `command(\"recruit \" + ob->query(\"id\"));` 收徒。",
            "  UCL `apprentice` 块：`permit_recruit=true`，`hard_min_int=25`，`min_per=28`。",
        ],
        "> 石清露为逍遥派三代弟子（苏星河最小徒弟，莳花少妇），**收徒**（`permit_recruit=true`，`int>=25`，`per>=28`）。UCL 有 `teach` 块（13 项武功，gongxian=0），无绝招授予。",
    ),
    "xiaoyao/wulingj.c": (
        [
            "- LPC `wulingj.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，再按 `int` + `xiaoyao-xinfa` 门控：",
            "  `if (ob->query_int() < 26)` → `command(\"say 你悟性太差，怎么学习丹青妙技？\");` + `return;`；",
            "  `if (ob->query_skill(\"xiaoyao-xinfa\", 1) < 20)` → `command(\"say 你还是先将本门入门心法学好吧。\");` + `return;`；",
            "  否则 `command(\"say 好吧，既然如此，我就收下你了。\");` + `command(\"recruit \" + ob->query(\"id\"));` 收徒。",
            "  UCL `apprentice` 块：`permit_recruit=true`，`hard_min_int=26`，`min_per=28`，`min_skills={xiaoyao_xinfa:20}`。",
        ],
        "> 吴领军为逍遥派三代弟子（苏星河四弟子，丹青名手），**收徒**（`permit_recruit=true`，`int>=26`，`xiaoyao-xinfa>=20`，`per>=28`）。UCL 有 `teach` 块（14 项武功，gongxian=0），无绝招授予。",
    ),
    "xiaoyao/xuemuh.c": (
        [
            "- LPC `xuemuh.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，再按 `int` + `xiaoyao-xinfa` 门控：",
            "  `if (ob->query_int() < 26)` → `command(\"sigh\")` + `command(\"say 虽然都说勤能补拙，可是……我看你还是走吧。\");` + `return;`；",
            "  `if (ob->query_skill(\"xiaoyao-xinfa\", 1) < 30)` → `command(\"sigh\")` + `command(\"say 你连本门的入门心法都没有学好，教我如何收你？\");` + `return;`；",
            "  否则 `command(\"say 好吧，我就收下你了，以后要多为逍遥派出力啊。\");` + `command(\"recruit \" + ob->query(\"id\"));` 收徒。",
            "  UCL `apprentice` 块：`permit_recruit=true`，`hard_min_int=26`，`min_per=28`，`min_skills={xiaoyao_xinfa:30}`。",
        ],
        "> 薛慕华为逍遥派三代弟子（阎王敌，神医），**收徒**（`permit_recruit=true`，`int>=26`，`xiaoyao-xinfa>=30`，`per>=28`）。UCL 有 `teach` 块（15 项武功，gongxian=0）；问询「疗伤」→ 纯文本回答（非武功绝招）。",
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
        if fname == "xiaoyao/fengas.c":
            out.append(f"  {n}. `{topic_name}` → `npc_item_grant` 赠予物品（非武功绝招，`ask_{fn}()`）")
        elif fname == "xiaoyao/goudu.c":
            out.append(f"  {n}. `{topic_name}` → `npc_item_grant` 赠予《论语》旧书（非武功绝招，`ask_{fn}()`）")
        elif fname == "xiaoyao/xuemuh.c":
            out.append(f"  {n}. `{topic_name}` → 纯文本回答（非武功绝招，无 `ask_*` 函数）")
        else:
            out.append(f"  {n}. `{topic_name}` → 普通问询（`ask_{fn}()`，非武功绝招）")
    return out + [""]


lines = []

for fname in FILE_ORDER:
    e = xiaoyao[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]

    lines.append(f"### {sec_num} 逍遥派 (Xiaoyao Sect) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{display_name.split(' (')[0]}")
    lines.append("**位置**：逍遥派（room ID 待 clone_lib.ucl 与 room 文件核对）")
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
