#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1601: render 八卦门 3 undocumented F_MASTER NPCs into doc-ready markdown (### 2.141-2.143).

Tables for `set_skill` (自身武功) and `no_teach` are emitted directly from tools/master_skills_raw.json.
`teach_skills` for all 3 NPCs are sourced from `data/world/clone_lib.ucl` `teach` 块 (verified against UCL reads):
- zhenyuan_wangjianjie (line 62320): 16 teach_skills, no_teach: wai-bagua/nei-bagua/bagua-dao, 3 sect_master_grant inquiries
- zhenyuan_wangjianying (line 62519): 17 teach_skills, no_teach: nei-bagua/bagua-dao, 2 sect_master_grant inquiries
- zhenyuan_wangweiyang (line 62698): 22 teach_skills, no no_teach, 7 sect_master_grant + 1 give_item inquiries

LPC `attempt_apprentice` 非空（自定义 LPC 收徒逻辑）：先 `permit_recruit(me)`，再按数字门（exp/int/con/bagua_xinfa），达标后 `recruit`。
UCL `apprentice` 块：`permit_recruit=true`，`family="八卦门"`，`min_exp`/`min_skills`/`min_int_con_both`/`allow_families`/`allow_master_name` 镜像 LPC 门控。
绝招：JSON `teach_pfm` 为 []；`inquiry_topics` 与 UCL `inquiries` 块一致（sect_master_grant / give_item），gate_order 多为 `lpc_kunlun`，天刀八势走专属 `lpc_zhenyuan_tian`。
"""
import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
baguamen = {e["file"]: e for e in RAW if e["family"] == "八卦门" and e["file"].startswith("zhenyuan/")}
assert len(baguamen) == 3, len(baguamen)

FILE_ORDER = [
    "zhenyuan/wangjianjie.c",
    "zhenyuan/wangjianying.c",
    "zhenyuan/wangweiyang.c",
]
for f in FILE_ORDER:
    assert f in baguamen, f

OUT = Path("tools/baguamen_entries_generated.md")

# ---------------------------------------------------------------------------
# UCL `teach.teach_skills` (verified against UCL reads). gongxian=0 for all.
# Keyed by UCL character ID. Each: (武功, 可教上限, 消费贡献度)
# ---------------------------------------------------------------------------
TEACH_SKILLS = {
    "zhenyuan_wangjianjie": [
        ("parry", 160, 0), ("force", 160, 0), ("bagua_xinfa", 140, 0), ("dodge", 140, 0),
        ("bagua_bu", 140, 0), ("blade", 160, 0), ("kuimang_dao", 160, 0), ("strike", 160, 0),
        ("bagua_zhang", 140, 0), ("bazhen_zhang", 160, 0), ("cuff", 140, 0), ("bagua_quan", 140, 0),
        ("throwing", 140, 0), ("bagua_biao", 140, 0), ("literate", 160, 0), ("martial_cognize", 140, 0),
    ],
    "zhenyuan_wangjianying": [
        ("parry", 160, 0), ("wai_bagua", 160, 0), ("force", 180, 0), ("bagua_xinfa", 160, 0),
        ("dodge", 160, 0), ("bagua_bu", 160, 0), ("blade", 180, 0), ("kuimang_dao", 160, 0),
        ("strike", 160, 0), ("bagua_zhang", 160, 0), ("bazhen_zhang", 160, 0), ("cuff", 160, 0),
        ("bagua_quan", 160, 0), ("throwing", 160, 0), ("bagua_biao", 160, 0), ("literate", 140, 0),
        ("martial_cognize", 160, 0),
    ],
    "zhenyuan_wangweiyang": [
        ("force", 260, 0), ("nei_bagua", 260, 0), ("bagua_xinfa", 240, 0), ("parry", 260, 0),
        ("wai_bagua", 260, 0), ("dodge", 240, 0), ("bagua_bu", 240, 0), ("unarmed", 240, 0),
        ("youshen_zhang", 240, 0), ("strike", 240, 0), ("bagua_zhang", 240, 0), ("bazhen_zhang", 240, 0),
        ("cuff", 240, 0), ("bagua_quan", 240, 0), ("yanqing_quan", 240, 0), ("blade", 260, 0),
        ("bagua_dao", 260, 0), ("kuimang_dao", 240, 0), ("throwing", 240, 0), ("bagua_biao", 240, 0),
        ("literate", 220, 0), ("martial_cognize", 240, 0),
    ],
}

# ---------------------------------------------------------------------------
# UCL `teach.no_teach` (verified against UCL reads + LPC `set("no_teach/...")`).
# Keyed by UCL character ID. Each: (skill, custom denial message).
# ---------------------------------------------------------------------------
NO_TEACH_UCL = {
    "zhenyuan_wangjianjie": [
        ("wai-bagua", "这个…外八卦神功…你还是找我爹或是我哥教你好了。"),
        ("nei-bagua", "我爹说过了，内八卦神功不能随便传授，你直接找我爹好了。"),
        ("bagua-dao", "八卦刀法向来便是由我父亲亲自教授。"),
    ],
    "zhenyuan_wangjianying": [
        ("nei-bagua", "内八卦神功必须由我父亲亲自传授。"),
        ("bagua-dao", "八卦刀法向来便是由我父亲亲自教授。"),
    ],
}

# UCL character IDs
UCL_ID = {
    "zhenyuan/wangjianjie.c": "zhenyuan_wangjianjie",
    "zhenyuan/wangjianying.c": "zhenyuan_wangjianying",
    "zhenyuan/wangweiyang.c": "zhenyuan_wangweiyang",
}

SECTION_TITLES = {
    "zhenyuan/wangjianjie.c":   ("2.141", "王剑杰 (Wang Jianjie)"),
    "zhenyuan/wangjianying.c":  ("2.142", "王剑英 (Wang Jianying)"),
    "zhenyuan/wangweiyang.c":   ("2.143", "王维扬 (Wang Weiyang)"),
}

# ---------------------------------------------------------------------------
# Hand-written recruitment narrative blocks (LPC + UCL authoritative)
# All 3: custom LPC `attempt_apprentice` (non-null) = permit_recruit 先行，再按数字门，达标后 recruit。
# UCL `apprentice` 块镜像 LPC 门控；`min_skills` 为 AND 门。
# Each: (gate_text_lines, note_line)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    'zhenyuan/wangjianjie.c': (
        [
            '- LPC `wangjianjie.c` 自定义 `attempt_apprentice`（非 null）：先 `permit_recruit(me)`，失败直接 return；依次检查 combat_exp < 20000（拒），达标后 `say` 同意并 `recruit`。',
            '  UCL `apprentice` 块：`permit_recruit=true`，`min_exp=20000`，`family="八卦门"`，`betray_sect_deny`/`betray_times_deny`/`other_family_deny` 分别覆写叛师、背信、已有师承的拒绝文案，`accept_msg` 为收徒同意文案。无 min_skills、无 min_int_con_both。',
            '  门神：江湖经验 ≥ 20,000；本门或无师承（已有其他师父则以 `other_family_deny` 拒绝）；叛师/背信记录拒绝。',
        ],
        '> 王剑杰为王维扬次子、镇远镖局总镖头（gen 2，fighter，“八卦门第二代高手”）。**收徒**（`permit_recruit=true`，`exp>=20000`；无技能/侠义门控；已有师承或叛师背信均拒）。UCL 有 `teach` 块（16 项武功，gongxian=0，family="八卦门"）+`no_teach`（wai-bagua/nei-bagua/bagua-dao 由父/兄亲授）；问询「劈卦拳/背心钉/蝰蟒盘身」→ `sect_master_grant` 授予绝招，gate_order `lpc_kunlun`。',
    ),
    'zhenyuan/wangjianying.c': (
        [
            '- LPC `wangjianying.c` 自定义 `attempt_apprentice`（非 null）：先 `permit_recruit(me)`，失败直接 return；依次检查 combat_exp < 100000（拒）、bagua_xinfa < 80（拒），达标后 `say` 同意并 `recruit`。',
            '  UCL `apprentice` 块：`permit_recruit=true`，`min_exp=100000`，`min_skills={bagua_xinfa:80}`（AND 门，需 ≥80），`family="八卦门"`，`betray_sect_deny`/`betray_times_deny`/`other_family_deny` 覆写相应拒绝文案，`accept_msg` 为收徒同意文案。',
            '  门神：江湖经验 ≥ 100,000；八卦心法 bagua_xinfa ≥ 80（本门内功修为）；叛师/背信/已有师承均拒。',
        ],
        '> 王剑英为王维扬大子、当世八卦门第一高手（gen 2，fighter）。**收徒**（`permit_recruit=true`，`exp>=100000`，`bagua_xinfa>=80` AND 门；叛师/背信/已有师承均拒）。UCL 有 `teach` 块（17 项武功，gongxian=0，family="八卦门"）+`no_teach`（nei-bagua/bagua-dao 由父亲亲授）；问询「掌中夹镖/镖中现掌」→ `sect_master_grant` 授予绝招，gate_order `lpc_kunlun`，双技能存在门（bagua-zhang 与 bagua-biao 皆需≥1）。',
    ),
    'zhenyuan/wangweiyang.c': (
        [
            '- LPC `wangweiyang.c` 自定义 `attempt_apprentice`（非 null）：先 `permit_recruit(me)`，失败直接 return；依次检查 int<35 且 con<35（两项同时低于 35 才拒，即 min_int_con_both=35）、combat_exp < 320000（拒）、bagua_xinfa < 100（拒），达标后 `say` 同意并 `recruit`。',
            '  UCL `apprentice` 块：`permit_recruit=true`，`min_int_con_both=35`（int 与 con 双派生值均≥35 方放行，任一低于则拒），`min_exp=320000`，`min_skills={bagua_xinfa:100}`（本门内功 ≥100），`family="八卦门"`，`allow_families=["商家堡"]`、`allow_master_name="商剑鸣"`（他派门例外：商家堡弟子或师父为商剑鸣者放行），`betray_sect_deny`/`betray_times_deny`/`other_family_deny` 覆写拒绝文案，`accept_msg` 为收徒同意文案。',
            '  门神：智力 int≥35 且体质 con≥35（两项同时低于35才拒）；江湖经验 ≥ 320,000；八卦心法 bagua_xinfa ≥ 100。商家堡弟子或师父商剑鸣推荐者优先放行。叛师/背信/已有师承均拒。',
        ],
        '> 王维扬为镇远镖局创始人、八卦门掌门（gen 1，fighter，绰号「威震河朔」，“宁碰阎王，莫碰老王”）。**收徒**（`permit_recruit=true`，`int>=35 且 con>=35`，`exp>=320000`，`bagua_xinfa>=100`；商家堡弟子或师父商剑鸣者放行；叛师/背信/已有师承均拒）。UCL 有 `teach` 块（22 项武功，gongxian=0，family="八卦门"），无 `no_teach`（八卦门武学尽传）；问询「八卦震/神卦天印/乾坤一掷/翻卦连环掌/劈天神芒/天刀八势/杀龙无悔」→ `sect_master_grant` 授予绝招（gate_order `lpc_kunlun`，天刀八势走专属 `lpc_zhenyuan_tian` 并设商家堡专属分支）；「厚背紫金刀」→ `give_item` 授予 `clone_lib:houbeidao`（unique，master_id，owner_check，bagua_dao≥120）。',
    ),
}

# ---------------------------------------------------------------------------
# Per-NPC inquiry topic descriptions (from UCL `inquiries` + JSON `teach_pfm`).
# Keyed by LPC file. Each value: list of (topic_name, description).
# ---------------------------------------------------------------------------
INQUIRY_ENTRIES = {
    "zhenyuan/wangjianjie.c": [
        ("劈卦拳", '→ `sect_master_grant` 授予 `bagua-quan/gua`（「劈卦拳」），gate_order `lpc_kunlun`，min_gongxian=100/cost_gongxian=100，force≥100，bagua_quan≥70'),
        ("背心钉", '→ `sect_master_grant` 授予 `bagua-zhang/ding`（「背心钉」），gate_order `lpc_kunlun`，min_gongxian=150/cost_gongxian=150，force≥120，bagua_zhang≥80'),
        ("蝰蟒盘身", '→ `sect_master_grant` 授予 `kuimang-dao/pan`（「蝰蟒盘身」），gate_order `lpc_kunlun`，min_gongxian=50/cost_gongxian=50，force≥60，kuimang_dao≥40'),
    ],
    "zhenyuan/wangjianying.c": [
        ("掌中夹镖", '→ `sect_master_grant` 授予 `bagua-zhang/jia`（「掌中夹镖」），gate_order `lpc_kunlun`，presence_skills=[bagua-zhang, bagua-biao]，min_gongxian=400/cost_gongxian=400，bagua_zhang≥120，bagua_biao≥120，force≥150'),
        ("镖中现掌", '→ `sect_master_grant` 授予 `bagua-biao/xian`（「镖中现掌」），gate_order `lpc_kunlun`，presence_skills=[bagua-zhang, bagua-biao]，min_gongxian=400/cost_gongxian=400，bagua_zhang≥120，bagua_biao≥120，force≥200'),
    ],
    "zhenyuan/wangweiyang.c": [
        ("八卦震", '→ `sect_master_grant` 授予 `wai-bagua/zhen`（「八卦震」），gate_order `lpc_kunlun`，min_gongxian=100/cost_gongxian=100，force≥100，wai_bagua≥60'),
        ("神卦天印", '→ `sect_master_grant` 授予 `bazhen-zhang/yin`（「神卦天印」），gate_order `lpc_kunlun`，min_gongxian=500/cost_gongxian=500，force≥180，bazhen_zhang≥130'),
        ("乾坤一掷", '→ `sect_master_grant` 授予 `bagua-biao/zhi`（「乾坤一掷」），gate_order `lpc_kunlun`，min_gongxian=800/cost_gongxian=800，force≥200，bagua_biao≥120'),
        ("翻卦连环掌", '→ `sect_master_grant` 授予 `youshen-zhang/fan`（「翻卦连环掌」），gate_order `lpc_kunlun`，min_gongxian=500/cost_gongxian=500，force≥160，youshen_zhang≥120'),
        ("劈天神芒", '→ `sect_master_grant` 授予 `bagua-dao/mang`（「劈天神芒」），gate_order `lpc_kunlun`，min_gongxian=1000/cost_gongxian=1000，bagua_dao≥140，wai_bagua≥140，force≥200'),
        ("天刀八势", '→ `sect_master_grant` 授予 `bagua-dao/tian`（「天刀八势」），gate_order `lpc_zhenyuan_tian`（专属门序，family_exception="商家堡" 设专属拒绝文案），min_gongxian=2400/cost_gongxian=2400，bagua_dao≥200，wai_bagua≥200，nei_bagua≥200，max_neili≥3200'),
        ("杀龙无悔", '→ `sect_master_grant` 授予 `bagua-dao/sha`（「杀龙无悔」），gate_order `lpc_kunlun`，min_gongxian=1800/cost_gongxian=1800，bagua_dao≥180，force≥250'),
        ("厚背紫金刀", '→ `give_item` 授予 `clone_lib:houbeidao`（厚背紫金刀，unique），master_id=true（仅本师亲传），owner_check=true，min_skill_levels bagua_dao≥120'),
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
    e = baguamen[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]
    short_name = display_name.split(' (')[0]

    lines.append(f"### {sec_num} 八卦门 (Baguamen) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{short_name}")
    lines.append("**位置**：八卦门 / 镇远镖局（room ID 待 clone_lib.ucl 与 room 文件核对）")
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
