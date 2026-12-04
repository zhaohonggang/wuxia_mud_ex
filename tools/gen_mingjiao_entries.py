#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1592: render 明教 6 undocumented F_MASTER NPCs into doc-ready markdown (### 2.102-2.107).

Tables for `set_skill` (自身武功) and `no_teach` are emitted directly from tools/master_skills_raw.json.
`teach_skills` for all 6 are sourced from `data/world/clone_lib.ucl` `teach` 块 (verified against UCL reads);
all have gongxian=0 and max = NPC's own skill level.
Absolute-skill (绝招) grants are NOT in JSON `inquiry_topics` (all empty); they come from UCL `inquiries`
(kind=sect_master_grant) / LPC `accept_ask` teach_pfm. These are hand-coded in `ABSOLUTE_SKILLS` below,
verified against UCL inquiry blocks (lengqian 35000-35024, weiyixiao 35132-35182, xiexun 35476-35554,
yangxiao 35670-35790, yintianzheng 35897-35953, zhangwuji 35998-36246).
Narrative blocks (attempt_apprentice) are hand-written from LPC reads + UCL `apprentice` 块.
All 6 use gate_order="lpc_mingjiao", permit_recruit=true, no class/gender restriction.
"""

import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
mingjiao = {e["file"]: e for e in RAW if e["family"] == "明教" and e["file"].startswith("mingjiao/")}
assert len(mingjiao) == 6, len(mingjiao)

OUT = Path("tools/mingjiao_entries_generated.md")

# ---------------------------------------------------------------------------
# UCL `teach.teach_skills` for all 6 (verified against UCL reads). gongxian=0 for all.
# Keyed by UCL character ID. Each: (武功, 可教上限, 消费贡献度)
# ---------------------------------------------------------------------------
TEACH_SKILLS = {
    "mingjiao_lengqian": [
        ("force", 140, 0), ("shenghuo_xinfa", 140, 0), ("dodge", 120, 0), ("shenghuo_bu", 120, 0),
        ("cuff", 140, 0), ("pili_quan", 140, 0), ("parry", 140, 0), ("strike", 140, 0),
        ("sword", 140, 0), ("literate", 120, 0), ("martial_cognize", 100, 0),
    ],
    "mingjiao_weiyixiao": [
        ("force", 220, 0), ("dodge", 240, 0), ("strike", 240, 0), ("sword", 220, 0),
        ("claw", 220, 0), ("sougu_yingzhua", 220, 0), ("parry", 220, 0), ("shenghuo_xinfa", 220, 0),
        ("qingfu_shenfa", 240, 0), ("shenghuo_bu", 240, 0), ("hanbing_mianzhang", 240, 0),
        ("literate", 200, 0), ("martial_cognize", 180, 0),
    ],
    "mingjiao_xiexun": [
        ("force", 280, 0), ("dodge", 260, 0), ("parry", 260, 0), ("hand", 280, 0), ("cuff", 280, 0),
        ("shenghuo_xinfa", 280, 0), ("shenghuo_bu", 260, 0), ("pili_shou", 280, 0), ("pili_quan", 280, 0),
        ("qishang_quan", 280, 0), ("literate", 240, 0), ("martial_cognize", 220, 0),
    ],
    "mingjiao_yangxiao": [
        ("force", 320, 0), ("dodge", 340, 0), ("strike", 340, 0), ("sword", 320, 0), ("parry", 320, 0),
        ("cuff", 320, 0), ("unarmed", 320, 0), ("pili_quan", 320, 0), ("shenghuo_xinfa", 320, 0),
        ("shenghuo_bu", 340, 0), ("pomopima_jian", 340, 0), ("xiaoyao_jian", 340, 0),
        ("literate", 300, 0), ("martial_cognize", 280, 0),
    ],
    "mingjiao_yintianzheng": [
        ("force", 280, 0), ("dodge", 260, 0), ("parry", 260, 0), ("strike", 280, 0), ("cuff", 280, 0),
        ("pili_quan", 280, 0), ("finger", 280, 0), ("shenghuo_xinfa", 280, 0), ("shenghuo_bu", 260, 0),
        ("yinfeng_dao", 280, 0), ("tougu_zhen", 280, 0), ("literate", 240, 0), ("martial_cognize", 220, 0),
    ],
    "mingjiao_zhangwuji": [
        ("force", 360, 0), ("unarmed", 340, 0), ("dodge", 340, 0), ("parry", 340, 0), ("cuff", 340, 0),
        ("sword", 340, 0), ("jiuyang_shengong", 360, 0), ("shenghuo_shengong", 360, 0),
        ("shenghuo_xinfa", 360, 0), ("qiankun_danuoyi", 360, 0), ("shenghuo_bu", 340, 0),
        ("qishang_quan", 340, 0), ("taiji_quan", 340, 0), ("taiji_jian", 340, 0), ("shenghuo_ling", 340, 0),
    ],
}

# ---------------------------------------------------------------------------
# Absolute-skill (绝招) grants from UCL `inquiries` (sect_master_grant) / LPC `accept_ask`.
# Keyed by file. Each item: (display_name, perform_id, condition_str).
# condition_str summarizes min_shen / min_gongxian / cost_gongxian / min_levels from UCL.
# Items with kind=give_item / kind=quest are flagged non-pfm.
# ---------------------------------------------------------------------------
ABSOLUTE_SKILLS = {
    "mingjiao/lengqian.c": [
        ("紫雷劲", "pili-quan/jin", "min_shen=500, min_gongxian=80, cost=80, pili_quan>=40, force>=120"),
    ],
    "mingjiao/weiyixiao.c": [
        ("赤血爪", "sougu-yingzhua/xue", "min_shen=11000, min_gongxian=200, cost=200, sougu_yingzhua>=60, force>=80"),
        ("连绵不绝", "hanbing-mianzhang/jue", "min_shen=14000, min_gongxian=480, cost=480, hanbing_mianzhang>=100"),
    ],
    "mingjiao/xiexun.c": [
        ("天地混元", "pili-shou/hun", "min_shen=48000, min_gongxian=550, cost=550, pili_shou>=140, force>=240"),
        ("伤字诀", "qishang-quan/shang", "min_shen=48000, min_gongxian=550, cost=550, qishang_quan>=120, force>=180"),
        ("魂魄飞扬", "qishang-quan/fei", "min_shen=68000, min_gongxian=850, cost=850, qishang_quan>=160, force>=260"),
    ],
    "mingjiao/yangxiao.c": [
        ("醉里乾坤", "pomopima-jian/zui", "min_shen=80000, min_gongxian=700, cost=700, pomopima_jian>=120, force>=180"),
        ("飞剑诀", "xiaoyao-jian/fei", "min_shen=80000, min_gongxian=400, cost=400, xiaoyao_jian>=60"),
        ("快剑诀", "xiaoyao-jian/kuai", "min_shen=85000, min_gongxian=680, cost=680, xiaoyao_jian>=160, dodge>=260"),
        ("奇剑诀", "xiaoyao-jian/qi", "min_shen=88000, min_gongxian=780, cost=780, xiaoyao_jian>=160, max_neili>=3000"),
        ("幻灵剑", "give_item(huanlingjian)", "give_item, 非武功授予；min_shen=80000, xiaoyao_jian>=120, 仅限弟子"),
    ],
    "mingjiao/yintianzheng.c": [
        ("封杀", "tougu-zhen/feng", "min_shen=68000, min_gongxian=750, cost=750, tougu_zhen>=100, force>=260, max_neili>=2400"),
        ("绝杀", "yinfeng-dao/jue", "min_shen=68000, min_gongxian=750, cost=750, yinfeng_dao>=140, force>=260, max_neili>=2400"),
    ],
    "mingjiao/zhangwuji.c": [
        ("吸焰令", "shenghuo-ling/xi", "min_shen=100000, min_gongxian=800, cost=800, shenghuo_ling>=140, max_neili>=2000"),
        ("敛心令", "shenghuo-ling/lian", "min_shen=100000, min_gongxian=800, cost=800, shenghuo_ling>=160, max_neili>=2200"),
        ("光华令", "shenghuo-ling/hua", "min_shen=80000, min_gongxian=900, cost=900, shenghuo_ling>=160, max_neili>=2400"),
        ("残血令", "shenghuo-ling/can", "min_shen=100000, min_gongxian=1000, cost=1000, shenghuo_ling>=220, force>=350, max_neili>=5000"),
        ("混沌一阳", "jiuyang-shengong/hun", "no_family_check, jiuyang_shengong>=180, force>=270, max_neili>=2000"),
        ("九曦混阳", "jiuyang-shengong/jiu", "no_family_check, jiuyang_shengong>=200, force>=320, max_neili>=5000"),
        ("金阳破岭", "jiuyang-shengong/po", "no_family_check, jiuyang_shengong>=220, sword>=240, force>=240, max_neili>=5500"),
        ("骄阳劈天", "jiuyang-shengong/pi", "no_family_check, jiuyang_shengong>=220, blade>=240, force>=240, max_neili>=5500"),
        ("魔光日无极", "jiuyang-shengong/ri", "no_family_check, jiuyang_shengong>=260, max_neili>=8000"),
        ("历练/历炼", "quest(mingjiao_lilian)", "quest, 非武功授予；明教大殿历练任务"),
    ],
}

# ---------------------------------------------------------------------------
# UCL character IDs
# ---------------------------------------------------------------------------
UCL_ID = {
    "mingjiao/lengqian.c": "mingjiao_lengqian",
    "mingjiao/weiyixiao.c": "mingjiao_weiyixiao",
    "mingjiao/xiexun.c": "mingjiao_xiexun",
    "mingjiao/yangxiao.c": "mingjiao_yangxiao",
    "mingjiao/yintianzheng.c": "mingjiao_yintianzheng",
    "mingjiao/zhangwuji.c": "mingjiao_zhangwuji",
}

SECTION_TITLES = {
    "mingjiao/lengqian.c":  ("2.102", "冷谦 (Leng Qian)"),
    "mingjiao/weiyixiao.c": ("2.103", "韦一笑 (Wei Yixiao)"),
    "mingjiao/xiexun.c":    ("2.104", "谢逊 (Xie Xun)"),
    "mingjiao/yangxiao.c":  ("2.105", "杨逍 (Yang Xiao)"),
    "mingjiao/yintianzheng.c": ("2.106", "殷天正 (Yin Tianzheng)"),
    "mingjiao/zhangwuji.c": ("2.107", "张无忌 (Zhang Wuji)"),
}

# LPC file order matches section order 2.102-2.107
FILE_ORDER = [
    "mingjiao/lengqian.c",
    "mingjiao/weiyixiao.c",
    "mingjiao/xiexun.c",
    "mingjiao/yangxiao.c",
    "mingjiao/yintianzheng.c",
    "mingjiao/zhangwuji.c",
]

# ---------------------------------------------------------------------------
# Hand-written attempt_apprentice narrative blocks (LPC + UCL authoritative)
# Each: (gate_text_lines, note_line)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    "mingjiao/lengqian.c": (
        [
            "- LPC `lengqian.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；",
            "  进一步要求：`shen >= 0`（`shen < 0` 即拒绝，"'"阁下身染邪气，还是及早回头得好。"'"）；满足后 `command(\"recruit \" + ob->query(\"id\"))` 收徒。",
            "  UCL `apprentice` 块：`permit_recruit=true`，`gate_order=lpc_mingjiao`，`min_shen=0`，`min_shen_deny=\"阁下身染邪气，还是及早回头得好。\"`。",
        ],
        "> 冷谦为明教五散人（gen=37，冷面先生），收徒门槛最低（shen>=0，无 class/性别限制，需先通过 `permit_recruit`）。",
    ),
    "mingjiao/weiyixiao.c": (
        [
            "- LPC `weiyixiao.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；",
            "  进一步要求：`shen >= 10000`；`shenghuo-xinfa >= 100`；`dodge >= 100`；满足后收徒。",
            "  UCL `apprentice` 块：`permit_recruit=true`，`gate_order=lpc_mingjiao`，`min_shen=10000`，`min_skills={shenghuo_xinfa=100, dodge=100}`，`recruit_skill_order=[shenghuo-xinfa, dodge]`。",
        ],
        "> 韦一笑为明教青翼蝠王（gen=36），收徒门槛中等（shen>=10000，圣火心法>=100，基本轻功>=100，需先通过 `permit_recruit`）。",
    ),
    "mingjiao/xiexun.c": (
        [
            "- LPC `xiexun.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；",
            "  进一步要求：`shen >= 40000`；`shenghuo-xinfa >= 140`；`combat_exp >= 380000`；满足后收徒。",
            "  UCL `apprentice` 块：`permit_recruit=true`，`gate_order=lpc_mingjiao`，`min_shen=40000`，`min_skills={shenghuo_xinfa=140}`，`min_exp=380000`，`recruit_skill_order=[shenghuo-xinfa]`。",
        ],
        "> 谢逊为明教金毛狮王（gen=36），收徒门槛较高（shen>=40000，圣火心法>=140，经验>=380000，需先通过 `permit_recruit`）。",
    ),
    "mingjiao/yangxiao.c": (
        [
            "- LPC `yangxiao.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；",
            "  进一步要求：`shen >= 80000`；`shenghuo-xinfa >= 160`；`dodge >= 160`；`combat_exp >= 700000`；满足后收徒。",
            "  UCL `apprentice` 块：`permit_recruit=true`，`gate_order=lpc_mingjiao`，`min_shen=80000`，`min_skills={shenghuo_xinfa=160, dodge=160}`，`min_exp=700000`，`recruit_skill_order=[shenghuo-xinfa, dodge]`。",
        ],
        "> 杨逍为明教光明左使（gen=36），收徒门槛较高（shen>=80000，圣火心法>=160，基本轻功>=160，经验>=700000，需先通过 `permit_recruit`）。",
    ),
    "mingjiao/yintianzheng.c": (
        [
            "- LPC `yintianzheng.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；",
            "  进一步要求：`shen >= 60000`；`shenghuo-xinfa >= 180`；`combat_exp >= 450000`；满足后收徒。",
            "  UCL `apprentice` 块：`permit_recruit=true`，`gate_order=lpc_mingjiao`，`min_shen=60000`，`min_skills={shenghuo_xinfa=180}`，`min_exp=450000`，`recruit_skill_order=[shenghuo-xinfa]`。",
        ],
        "> 殷天正为明教白眉鹰王（gen=36），收徒门槛较高（shen>=60000，圣火心法>=180，经验>=450000，需先通过 `permit_recruit`）。",
    ),
    "mingjiao/zhangwuji.c": (
        [
            "- LPC `zhangwuji.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；",
            "  进一步要求：`shen >= 90000`；`shenghuo-xinfa >= 180`；`force >= 180`；`combat_exp >= 800000`；满足后收徒。",
            "  UCL `apprentice` 块：`permit_recruit=true`，`gate_order=lpc_mingjiao`，`min_shen=90000`，`min_skills={shenghuo_xinfa=180, force=180}`，`min_exp=800000`，`recruit_skill_order=[shenghuo-xinfa, force]`。",
        ],
        "> 张无忌为明教教主（gen=36，title=教主），收徒门槛最高（shen>=90000，圣火心法>=180，基本内功>=180，经验>=800000，需先通过 `permit_recruit`）。",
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
    skills = ABSOLUTE_SKILLS.get(fname, [])
    if not skills:
        return ["- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。", ""]
    out = []
    n = 0
    for display_name, perform_id, cond in skills:
        n += 1
        if perform_id.startswith("give_item"):
            out.append(f"  {n}. `{display_name}` → 物品授予（{perform_id}） —— {cond}")
        elif perform_id.startswith("quest"):
            out.append(f"  {n}. `{display_name}` → 任务授予（{perform_id}） —— {cond}")
        else:
            out.append(f"  {n}. `{display_name}` → `accept_ask()` / `inquiry`（`{perform_id}`） —— {cond}")
    return out + [""]


lines = []

for fname in FILE_ORDER:
    e = mingjiao[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]

    lines.append(f"### {sec_num} 明教 (Mingjiao) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{display_name.split(' (')[0]}")
    lines.append("**位置**：明教（room ID 待 clone_lib.ucl 与 room 文件核对）")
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
    lines.append("#### 绝招授予 (`accept_ask` / `inquiry` / `sect_master_grant`)")
    lines.append("")
    for line in inquiry_lines(e):
        lines.append(line)
    lines.append("---")
    lines.append("")

OUT.write_text(annotate_markdown("\n".join(lines)), encoding="utf-8")
print(f"Wrote {OUT} ({len(lines)} lines)")
