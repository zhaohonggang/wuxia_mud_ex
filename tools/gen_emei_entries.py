#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1582: render 峨嵋派 13 undocumented F_MASTER NPCs into doc-ready markdown (### 2.56-2.60).

Tables are emitted directly from tools/master_skills_raw.json (no hand transcription).
Narrative blocks are hand-written from LPC reads (fengling.c, guoxiang.c, zhou.c read in full;
10 gen=4 师太 attempt bodies verified from JSON extraction, all identical).
"""

import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
emei = {e["file"]: e for e in RAW if e["family"] == "峨嵋派"}
assert len(emei) == 13, len(emei)

OUT = Path("tools/emei_entries_generated.md")

def skill_table(e, label):
    rows = [f"| {label} |", "|------|------|"]
    for s in e["set_skill"]:
        rows.append(f"| {s['skill']} | {s['level']} |")
    return "\n".join(rows)

def pfm_table(e):
    rows = ["| 绝招 | perform_id | skill | min_levels | min_shen | min_gongxian | cost_gongxian | gate_order |",
            "|------|------------|-------|------------|----------|--------------|---------------|------------|"]
    for p in e["teach_pfm"]:
        rows.append(f"| {p.get('name','?')} | {p.get('perform','?')} | {p.get('sk1','?')} | "
                    f"{p.get('sk1','?')}={p.get('lv1','?')} | {p.get('shen','?')} | "
                    f"{p.get('gongxian','?')} | {p.get('neili','?')} | — |")
    return "\n".join(rows)

lines = []

# ================= 2.56 风陵师太 =================
e = emei["emei/fengling.c"]
lines.append("### 2.56 峨嵋派 (Emei Sect) — 风陵师太")
lines.append("")
lines.append("**师父**：风陵师太 (Fengling Shitai)")
lines.append("**位置**：峨嵋派金顶（room ID 待 clone_lib.ucl 与 room 文件核对）")
lines.append('**数据文件**：`data/world/clone_lib.ucl` (characters "emei_fengling")')
lines.append('**LPC 源码**：`/c/files/git/mud/kungfu/class/emei/fengling.c`')
lines.append("")
lines.append("#### 加入条件 (`apprentice` 块)")
lines.append("")
lines.append("- LPC `fengling.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；")
lines.append("  进一步要求：`shen>=30000`、`combat_exp>=500000`、`mahayana>=150`、`linji-zhuang>=150`；")
lines.append("  满足后改法名 `灭`+`name[1..1]`，`NAME_D` 映射后 `command(\"recruit ...\")`。")
lines.append("")
lines.append("> LPC `fengling.c:105-125`。风陵为峨嵋派第二代掌门人，收徒门槛为峨嵋派 NPC 中最高（shen>=30000，exp>=500000），且要求 `mahayana` 和 `linji-zhuang` 均 >=150。")
lines.append("")
lines.append("#### 可学习武功 (`teach_skills`)")
lines.append("")
lines.append("- 无 `teach` 块：LPC `fengling.c` 不开放 `teach_skills` 教学表，玩家只能向其学习自身已有武功（见下表），绝招另走 `ask_*` 管道。")
lines.append("")
lines.append(f"#### 风陵师太 (emei_fengling) 自身武功 (LPC `fengling.c:28-70`)")
lines.append("")
lines.append(skill_table(e, "武功 | 等级"))
lines.append("")
lines.append("#### 不可学习 (no_teach)")
lines.append("")
lines.append("- `emei-jiuyang`（“这峨嵋九阳功乃残缺不全的九阳神功，临济十二庄胜之千倍，你还是学它好了。」）。")
lines.append("")
lines.append("#### 绝招授予 (`ask_skill1` / `ask_skill2`)")
lines.append("")
lines.append("- 风陵师太开放 2 项绝招授予，均要求 `family/master_id` 等于本 NPC id（仅其直属弟子可学）：")
lines.append("")
lines.append("  1. `云海明灯` → `ask_skill1()`：同门弟子且 `master_id` 匹配、`piaoxue-zhang>=1`、`gongxian>=1800`、`force>=200`、`max_neili>=2000`、`piaoxue-zhang>=150`、`shen>=40000`；授 `can_perform/piaoxue-zhang/yun`，消耗 `gongxian=1800`。")
lines.append("  2. `佛光普照` → `ask_skill2()`：同门弟子且 `master_id` 匹配、`piaoxue-zhang>=1`、`gongxian>=2200`、`force>=300`、`max_neili>=3500`、`piaoxue-zhang>=180`、`shen>=40000`；授 `can_perform/piaoxue-zhang/zhao`，消耗 `gongxian=2200`。")
lines.append("")
lines.append("> 2 项绝招均基于 `piaoxue-zhang`（飘雪穿云掌），`gongxian` 消耗 1800–2200，`shen>=40000`，`max_neili>=2000/3500`。UCL `inquiries` 中如有对应条目，需核对 `perform_id` 与技能名是否交叉。")
lines.append("")
lines.append("---")
lines.append("")

# ================= 2.57 郭襄 =================
e = emei["emei/guoxiang.c"]
lines.append("### 2.57 峨嵋派 (Emei Sect) — 郭襄")
lines.append("")
lines.append("**师父**：郭襄 (Guo Xiang)")
lines.append("**位置**：峨嵋派金顶（room ID 待 clone_lib.ucl 与 room 文件核对）")
lines.append('**数据文件**：`data/world/clone_lib.ucl` (characters "emei_guoxiang")')
lines.append('**LPC 源码**：`/c/files/git/mud/kungfu/class/emei/guoxiang.c`')
lines.append("")
lines.append("#### 加入条件 (`apprentice` 块)")
lines.append("")
lines.append("- LPC `guoxiang.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit`，直接拒绝**：")
lines.append("  `command(\"say 我不收徒，你还是找别人吧。\")`；`return;`。")
lines.append("")
lines.append("> LPC `guoxiang.c:110-114`。郭襄为峨嵋派开山祖师（gen=0），属于「名义上的 F_MASTER」但不实际收徒。ex 端 `apprentice` 块应标记为不可收徒。")
lines.append("")
lines.append("#### 可学习武功 (`teach_skills`)")
lines.append("")
lines.append("- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，等级 280–320）。")
lines.append("")
lines.append(f"#### 郭襄 (emei_guoxiang) 自身武功 (LPC `guoxiang.c:28-70`)")
lines.append("")
lines.append(skill_table(e, "武功 | 等级"))
lines.append("")
lines.append("#### 不可学习 (no_teach)")
lines.append("")
lines.append("- 无 `no_teach`。")
lines.append("")
lines.append("#### 绝招授予 / 杂项问询 (`inquiry`)")
lines.append("")
lines.append("- 郭襄：无 `ask_*` 函数，无绝招授予。`inquiry` 中包含 `剃度`/`出家`（均指向「要剃度找静玄。」）、`云海明灯`/`佛光普照` 等话题，但对应函数由风陵师太实现，非郭襄自身。")
lines.append("")
lines.append("---")
lines.append("")

# ================= 2.58 gen=4 十位师太 =================
gen4_files = ["emei/he.c", "emei/hui.c", "emei/jia.c", "emei/kong.c", "emei/xian.c",
              "emei/xin.c", "emei/xu.c", "emei/xuan.c", "emei/zhao.c", "emei/zhen.c"]
gen4_names = ["静和师太 (Jing He)", "静慧师太 (Jing Hui)", "静迦师太 (Jing Jia)", "静空师太 (Jing Kong)",
              "静闲师太 (Jing Xian)", "静心师太 (Jing Xin)", "静虚师太 (Jing Xu)", "静玄师太 (Jing Xuan)",
              "静照师太 (Jing Zhao)", "静真师太 (Jing Zhen)"]
lines.append("### 2.58 峨嵋派 (Emei Sect) — 峨嵋第四代十位师太 (静和、静慧、静迦、静空、静闲、静心、静虚、静玄、静照、静真)")
lines.append("")
lines.append("**师父**：静和师太 (Jing He)、静慧师太 (Jing Hui)、静迦师太 (Jing Jia)、静空师太 (Jing Kong)、静闲师太 (Jing Xian)、静心师太 (Jing Xin)、静虚师太 (Jing Xu)、静玄师太 (Jing Xuan)、静照师太 (Jing Zhao)、静真师太 (Jing Zhen)")
lines.append("**位置**：峨嵋派内部场景（room ID 待 clone_lib.ucl 与 room 文件核对）")
lines.append('**数据文件**：`data/world/clone_lib.ucl` (characters "emei_he" … "emei_zhen")')
lines.append('**LPC 源码**：`/c/files/git/mud/kungfu/class/emei/he.c`、`hui.c`、`jia.c`、`kong.c`、`xian.c`、`xin.c`、`xu.c`、`xuan.c`、`zhao.c`、`zhen.c`')
lines.append("")
lines.append("#### 加入条件 (`apprentice` 块)")
lines.append("")
lines.append("- 十位均**先调用 `permit_recruit(ob)`**，失败即返回；`create_family(\"峨嵋派\", 4, \"弟子\")`，gen=4 峨嵋第四代。")
lines.append("  进一步要求：`shen>=1000`、`mahayana>=50`（二者缺一不可）；满足后 `command(\"recruit ...\")` 收徒。")
lines.append("")
lines.append("#### 可学习武功 (`teach_skills`)")
lines.append("")
lines.append("- 十位均无 `teach` 块，仅自身 `set_skill` 武功（见下表，等级 70–160）。")
lines.append("")
for fname, label in zip(gen4_files, gen4_names):
    e = emei[fname]
    lines.append(f"#### {label} 自身武功 (LPC `{fname}`)")
    lines.append("")
    lines.append(skill_table(e, "武功 | 等级"))
    lines.append("")
lines.append("#### 不可学习 (no_teach)")
lines.append("")
lines.append("- 十位均 `no_teach` 仅 `linji-zhuang`（“想学临济十二庄找我师父去。」）。")
lines.append("")
lines.append("#### 绝招授予 / 杂项问询 (`inquiry` `ask_me`)")
lines.append("")
lines.append("- 十位均开放 `剃度`、`出家` 两项问询（`for_join` 类型，用于新手入门流程），无绝招授予，无 `ask_*` 函数。")
lines.append("")
lines.append("> 十位师太的 `attempt_apprentice` 完全相同，差异仅在各自 `set_skill` 等级上。`linji-zhuang` 被统一屏蔽，指引玩家向掌门人（风陵师太或郭襄）学习。")
lines.append("")
lines.append("---")
lines.append("")

# ================= 2.59 周芷若 =================
e = emei["emei/zhou.c"]
lines.append("### 2.59 峨嵋派 (Emei Sect) — 周芷若")
lines.append("")
lines.append("**师父**：周芷若 (Zhou Zhiruo)")
lines.append("**位置**：峨嵋派内部场景（room ID 待 clone_lib.ucl 与 room 文件核对）")
lines.append('**数据文件**：`data/world/clone_lib.ucl` (characters "emei_zhou")')
lines.append('**LPC 源码**：`/c/files/git/mud/kungfu/class/emei/zhou.c`')
lines.append("")
lines.append("#### 加入条件 (`apprentice` 块)")
lines.append("")
lines.append("- LPC `zhou.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；")
lines.append("  进一步要求：`int>=45`（峨嵋派 NPC 中最高悟性门槛，与 王重阳/int>=35 相比更高）；")
lines.append("  满足后 `command(\"recruit ...\")` 收徒，无 shen/exp/内功门槛。")
lines.append("")
lines.append("> LPC `zhou.c:169-182`。周芷若为峨嵋派第四代掌门弟子（gen=4），收徒仅看悟性 int>=45，不设 shen/exp 门槛。")
lines.append("")
lines.append("#### 可学习武功 (`teach_skills`)")
lines.append("")
lines.append("- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，29 项，等级 100–260）。")
lines.append("")
lines.append(f"#### 周芷若 (emei_zhou) 自身武功 (LPC `zhou.c:42-101`)")
lines.append("")
lines.append(skill_table(e, "武功 | 等级"))
lines.append("")
lines.append("#### 不可学习 (no_teach)")
lines.append("")
lines.append("- 周芷若 `no_teach` 共 6 项：")
lines.append("  - `linji-zhuang`（“想学临济十二庄找我师父去。」）")
lines.append("  - `shexing-lifan`（“蛇行狸翻？这也是种武功吗？」）")
lines.append("  - `yijin-duangu`（“你说的那是什么啊？」）")
lines.append("  - `cuixin-zhang`（“催心掌？听名字怪吓人的，这样的武功我可不会。」）")
lines.append("  - `jiuyin-baiguzhao`（“九阴白骨爪？这是什么武功啊？」）")
lines.append("  - `yinlong-bian`（“我只会剑法和刀法，鞭法师父从来没教过我。」）")
lines.append("")
lines.append("> 6 项 `no_teach` 均源自 LPC `no_teach` 映射中的幽默文案，ex 端应如实保留这些文案而非简化。")
lines.append("")
lines.append("#### 绝招授予 / 杂项问询 (`inquiry`)")
lines.append("")
lines.append("- 周芷若：无 `ask_*` 函数，无绝招授予。`inquiry` 中包含 `剃度`/`出家`/`还俗`/`张无忌`/`赵敏`/`倚天剑`/`屠龙刀`/`灭绝师太`/`九阴真经` 等多项纯文回答，均不授武功。")
lines.append("")
lines.append("---")
lines.append("")

OUT.write_text(annotate_markdown("\n".join(lines)), encoding="utf-8")
print(f"Wrote {OUT} ({len(lines)} lines)")
