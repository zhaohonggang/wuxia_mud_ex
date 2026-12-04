#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1609: render 商家堡 1 undocumented F_MASTER NPC into doc-ready markdown (### 2.155).

商老太（shang/tai.c, gen 3, shen_type=-1, fighter，女性，绰号「八卦刀」商剑鸣夫人，create_family("商家堡", 3, "堡主夫人")）：
- LPC `tai.c` `attempt_apprentice(object ob)` 首行 `if (! permit_recruit(ob)) return;`；
  `shang.h::permit_recruit(object ob)` 恒 `command("say 我商家堡武功脱胎于八卦门，不对外收徒。"); return 0;` → `attempt_apprentice` 直接 return，**不收任何徒弟**（后续名字检查/recruit/class 继承分支不可达）。
- JSON `permit_recruit_first=true`, `permit_recruit_called=true`（解析标记，实际不生效）。
- UCL `apprentice` 块：`deny_all = true`，`deny_msg = "我商家堡武功脱胎于八卦门，不对外收徒。"` —— 无条件拒绝所有玩家拜师，无 min_exp/min_skills/shen/gender 数值门控。
- 门神：LPC permit_recruit 恒 0 + UCL deny_all=true，双重不收徒。
- UCL `teach` 块 21 项（force→martial_cognize，上限=自身等级，gongxian=4，family="商家堡"），受门控不生效。
- `no_teach`：LPC `bagua-dao` 字符串逐字拒绝；UCL `wai_bagua` 闭包 unlock（mark=`can_learn/shanglaotai/wai-bagua`，min_exp=100000）。
- `inquiries` 4 × 绝招（劈卦拳/背心钉/犀牛望月/天残剑诀），LPC `ask_skill1-4`，SectMaster.inquiry_grant 路径，要求 商家堡 门徒 + shen 负向上限 + gongxian + force/武功 上限；绝招授予走 improve_skill 1,500,000 + set can_perform + 扣 gongxian。
- `teach_pfm` 为 []，`accept_ask_body` 为 null（问询走 LPC `inquiry` 映射，非 accept_ask）。
"""

import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
shangjiabao = {e["file"]: e for e in RAW if e["family"] == "商家堡" and e["file"].startswith("shang/")}
assert len(shangjiabao) == 1, len(shangjiabao)

FILE_ORDER = [
    "shang/tai.c",
]
for f in FILE_ORDER:
    assert f in shangjiabao, f

OUT = Path("tools/shangjiabao_entries_generated.md")

# ---------------------------------------------------------------------------
# UCL `teach.teach_skills` (verified against clone_lib.ucl reads). gongxian=4 for all.
# Keyed by UCL character ID. Each: (武功, 可教上限, 消费贡献度)
# ---------------------------------------------------------------------------
TEACH_SKILLS = {
    "shang_tai": [
        ("force", 160, 4), ("shangjia_neigong", 160, 4), ("parry", 160, 4),
        ("wai_bagua", 160, 4), ("dodge", 160, 4), ("bagua_bu", 160, 4),
        ("unarmed", 140, 4), ("tan_tui", 140, 4), ("strike", 160, 4),
        ("bagua_zhang", 160, 4), ("cuff", 160, 4), ("bagua_quan", 160, 4),
        ("sword", 140, 4), ("quemen_jian", 140, 4), ("blade", 180, 4),
        ("bagua_dao", 180, 4), ("shangjia_dao", 160, 4), ("throwing", 160, 4),
        ("jinbiao_jue", 160, 4), ("literate", 200, 4), ("martial_cognize", 160, 4),
    ],
}

# UCL character IDs
UCL_ID = {
    "shang/tai.c": "shang_tai",
}

SECTION_TITLES = {
    "shang/tai.c": ("2.155", "商老太 (Shang Laotai)"),
}

# ---------------------------------------------------------------------------
# Hand-written recruitment narrative blocks (LPC + UCL authoritative)
# LPC `shang.h::permit_recruit` 恒返回 0 → attempt_apprentice 直接拒绝；
# UCL `apprentice { deny_all = true }` 兜底门控。
# Each: (gate_text_lines, note_line)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    'shang/tai.c': (
        [
            '- LPC `tai.c` `attempt_apprentice(object ob)` 首行 `if (! permit_recruit(ob)) return;`；',
            '  `shang.h::permit_recruit(object ob)` 恒 `command("say 我商家堡武功脱胎于八卦门，不对外收徒。");` + `return 0;`，',
            '  故 `attempt_apprentice` 直接 return，**不收任何徒弟**（后续「商剑鸣/商老太/商宝震」名字检查、`recruit`、class=fighter 继承等分支在运行时不可达）。',
            '  JSON `permit_recruit_first=true`, `permit_recruit_called=true`（解析标记；实际 permit_recruit 恒 0，不生效）。',
            '  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "我商家堡武功脱胎于八卦门，不对外收徒。"` —— 无条件回绝所有玩家拜师，无 min_exp/min_skills/shen/gender 数值门控。',
            '  门神：LPC `permit_recruit` 恒 0 与 UCL `deny_all=true` 双重不收徒，商老太不收任何徒弟。',
        ],
        '> 商老太为商家堡第三代弟子（gen 3，shen_type=-1 阴面，职业 fighter，女性，绰号「八卦刀」商剑鸣夫人，`create_family("商家堡", 3, "堡主夫人")`，LPC/UCL 均位于 `kungfu/class/shang/`）。**不收徒**（LPC `shang.h::permit_recruit` 恒返回 0 → `attempt_apprentice` 直接拒绝；UCL `apprentice { deny_all = true, deny_msg="我商家堡武功脱胎于八卦门，不对外收徒。" }` 兜底门控）。UCL 有 `teach` 块（21 项武功，gongxian=4，family="商家堡"），但受 LPC/UCL 门控不生效；通过 `inquiry` 绝招授予 4 项绝招（劈卦拳/背心钉/犀牛望月/天残剑诀），均要求 商家堡 门徒且 shen 达标；`no_teach` 屏蔽 bagua-dao（夫君商剑鸣亲授）+ wai-bagua（经验/标记闭包解锁）。',
    ),
}

# ---------------------------------------------------------------------------
# Per-NPC inquiry topic descriptions (from UCL `inquiries` + LPC `ask_skill1-4`).
# Keyed by LPC file. Each value: list of (topic_name, description).
# teach_pfm 为 []，accept_ask_body 为 null；4 个绝招均为 UCL inquiries 块（绝招授予，SectMaster.inquiry_grant 路径）。
# ---------------------------------------------------------------------------
INQUIRY_ENTRIES = {
    "shang/tai.c": [
        ("劈卦拳", '→ UCL `inquiries` 绝招授予 `bagua-quan/gua`（招式 cuff），`min_gongxian=100`，`max_shen=-10000`，`cost_gongxian=100`，`min_levels force=100/bagua_quan=70`，`family_deny="与我商家堡素无来往，何出此言？"`。LPC `ask_skill1`：商家堡门徒、gongxian≥100、shen≤-10000、force≥100、bagua-quan≥70 → `improve_skill(cuff/bagua-quan/martial-cognize, 1500000)`、`set can_perform/bagua-quan/gua`、`add gongxian -100`，学会「劈卦拳」。'),
        ("背心钉", '→ UCL `inquiries` 绝招授予 `bagua-zhang/ding`（招式 strike），`min_gongxian=150`，`max_shen=-20000`，`cost_gongxian=150`，`min_levels force=120/bagua_zhang=80`，`family_deny="与我商家堡素无来往，何出此言？"`。LPC `ask_skill2`：商家堡门徒、gongxian≥150、shen≤-20000、force≥120、bagua-zhang≥80 → `improve_skill(strike/bagua-zhang/martial-cognize, 1500000)`、`set can_perform/bagua-zhang/ding`、`add gongxian -150`，学会「背心钉」。'),
        ("犀牛望月", '→ UCL `inquiries` 绝招授予 `tan-tui/wang`（招式 unarmed），`min_gongxian=350`，`max_shen=-25000`，`cost_gongxian=350`，`min_levels force=150/tan_tui=120`，`family_deny="与我商家堡素无来往，何出此言？"`。LPC `ask_skill3`：商家堡门徒、gongxian≥350、shen≤-25000、force≥150、tan-tui≥120 → 绝招授予，学会「犀牛望月转回还」。'),
        ("天残剑诀", '→ UCL `inquiries` 绝招授予 `quemen-jian/can`（招式 sword），`min_gongxian=60`，`max_shen=-5000`，`cost_gongxian=60`，`min_levels force=120/quemen_jian=80`，`family_deny="与我商家堡素无来往，何出此言？"`。LPC `ask_skill4`：商家堡门徒、gongxian≥60、shen≤-5000、force≥120、quemen-jian≥80 → 绝招授予，学会「天残剑诀」。'),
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
    if "bagua-dao" in skills:
        out.append('- `bagua-dao` — LPC `set("no_teach/bagua-dao")`：`"八卦刀需由我夫君亲自传授。"`，逐字拒绝，无条件屏蔽（八卦刀由夫君商剑鸣亲授）。')
    out.append('- `wai-bagua` — UCL `no_teach` 闭包 unlock（mark=`can_learn/shanglaotai/wai-bagua`，min_exp=100000）：已持 mark 或 combat_exp>100000 放行（替夫君传「外八卦神功」），否则「你此时功力太浅，还是先学一些入门功夫吧。」')
    if not skills:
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
    e = shangjiabao[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]
    short_name = display_name.split(' (')[0]

    lines.append(f"### {sec_num} 商家堡 (Shangjiabao) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{short_name}")
    lines.append("**位置**：商家堡（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/shang/`）")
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
