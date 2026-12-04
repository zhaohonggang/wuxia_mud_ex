#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1582: render 全真教 13 undocumented F_MASTER NPCs into doc-ready markdown (### 2.51-2.55).

Tables are emitted directly from tools/master_skills_raw.json (no hand transcription).
Narrative blocks are hand-written from LPC reads (wang.c, zhou.c, sun.c, ji.c, pi.c read in full;
hao/ma/qiu/tan/wangchuyi/li/qi/yin attempt bodies verified from JSON extraction).
"""

import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
quanzhen = {e["file"]: e for e in RAW if e["family"] == "全真教"}
assert len(quanzhen) == 13, len(quanzhen)

OUT = Path("tools/quanzhen_entries_generated.md")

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

# ================= 2.51 王重阳 =================
e = quanzhen["quanzhen/wang.c"]
lines.append("### 2.51 全真教 (Quanzhen Sect) — 王重阳")
lines.append("")
lines.append("**师父**：王重阳 (Wang Chongyang)")
lines.append("**位置**：全真教重阳宫（room ID 待 clone_lib.ucl 与 room 文件核对）")
lines.append('**数据文件**：`data/world/clone_lib.ucl` (characters "quanzhen_wang")')
lines.append('**LPC 源码**：`/c/files/git/mud/kungfu/class/quanzhen/wang.c`')
lines.append("")
lines.append("#### 加入条件 (`apprentice` 块)")
lines.append("")
lines.append("- LPC `wang.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；")
lines.append("  进一步要求：`int>=35`（悟性门槛，全真教最高）；")
lines.append("  基本功门槛：`xuanmen-neigong>=120` 或 `quanzhen-xinfa>=120`（二者任一达标即可）；")
lines.append("  `combat_exp>=450000`；`shen>=80000`；")
lines.append("  满足后 `command(\"recruit ...\")` 收徒。")
lines.append("")
lines.append("> LPC `wang.c:188-225`。王重阳为全真教开山祖师、首代掌教，收徒门槛为全真教 NPC 中最高（int>=35，shen>=80000）。")
lines.append("")
lines.append("#### 可学习武功 (`teach_skills`)")
lines.append("")
lines.append("- 无 `teach` 块：LPC `wang.c` 不开放 `teach_skills` 教学表，玩家只能向其学习自身已有武功（见下表），绝招另走 `ask_*`/`accept_ask` 管道。")
lines.append("")
lines.append(f"#### 王重阳 (quanzhen_wang) 自身武功 (LPC `wang.c:44-101`)")
lines.append("")
lines.append(skill_table(e, "武功 | 等级"))
lines.append("")
lines.append("#### 不可学习 (no_teach)")
lines.append("")
lines.append("- `yiyang-zhi`（“一阳指乃是段家秘传，我不能教你。」；源码中 `sun-finger` 一行被 `//` 注释，不生效）。")
lines.append("")
lines.append("#### 绝招授予 (`ask_*` / `MASTER_D->teach_pfm`)")
lines.append("")
lines.append("- 王重阳开放 5 项绝招授予，均通过 `ask_skill1`–`ask_skill5` 函数实现，**无 `MASTER_D->teach_pfm` 管道**：")
lines.append("")
lines.append("  1. `五气朝元` → `ask_skill1()`：同门弟子、`xiantian-gong>=1`、`gongxian>=500`、`shen>=100000`、`xiantian-gong>=200`、`max_neili>=2000`；授 `can_perform/xiantian-gong/hup`，消耗 `gongxian=500`。")
lines.append("  2. `一气化三清` / `化三清` → `ask_skill2()`：同门弟子、`quanzhen-jian>=1`、`gongxian>=1600`、`shen>=100000`、`quanzhen-jian>=200`、`xiantian-gong>=100`、`max_neili>=4500`；授 `can_perform/quanzhen-jian/hua`，消耗 `gongxian=1600`。")
lines.append("  3. `天地混元` → `ask_skill3()`：同门弟子、`xiantian-gong>=1`、`gongxian>=1800`、`shen>=120000`、`xiantian-gong>=200`、`max_neili>=4000`；授 `can_perform/xiantian-gong/hun`，消耗 `gongxian=1800`。")
lines.append("  4. `五阴焚灭` → `ask_skill4()`：同门弟子、`xiantian-gong>=1`、`gongxian>=2000`、`shen>=130000`、`xiantian-gong>=240`、`max_neili>=4000`；授 `can_perform/xiantian-gong/fen`，消耗 `gongxian=2000`。")
lines.append("  5. `神威浩荡` → `ask_skill5()`：同门弟子、`xiantian-gong>=1`、`gongxian>=2500`、`shen>=150000`、`xiantian-gong>=240`、`max_neili>=5000`、**需先学会「五阴焚灭」**；授 `can_perform/xiantian-gong/dang`，消耗 `gongxian=2500`。")
lines.append("")
lines.append("> 5 项绝招全部基于 `xiantian-gong`（先天功）或 `quanzhen-jian`（全真剑法），`gongxian` 消耗 500–2500，`shen` 门槛 100000–150000，`max_neili` 门槛 2000–5000。UCL `inquiries` 中如有对应条目，需核对 `perform_id` 与技能名是否交叉（参考少林 达摩老祖条目 §2.44 的 UCL/LPC 交叉问题）。")
lines.append("")
lines.append("---")
lines.append("")

# ================= 2.52 周伯通 =================
e = quanzhen["quanzhen/zhou.c"]
lines.append("### 2.52 全真教 (Quanzhen Sect) — 周伯通")
lines.append("")
lines.append("**师父**：周伯通 (Zhou Botong)")
lines.append("**位置**：全真教重阳宫（room ID 待 clone_lib.ucl 与 room 文件核对；身上携带 `/clone/lonely/book/zhenjing1`《九阴真经》）")
lines.append('**数据文件**：`data/world/clone_lib.ucl` (characters "quanzhen_zhou")')
lines.append('**LPC 源码**：`/c/files/git/mud/kungfu/class/quanzhen/zhou.c`')
lines.append("")
lines.append("#### 加入条件 (`apprentice` 块)")
lines.append("")
lines.append("- LPC `zhou.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；")
lines.append("  进一步要求：`combat_exp>=400000`、`shen>=50000`；")
lines.append("  满足后 `command(\"recruit ...\")` 收徒。")
lines.append("")
lines.append("- `zhou.c` 还定义 `recognize_apprentice(object ob, string skill)`：仅当 `ob` 已有 `can_learn/zuoyou-hubo/zhou` 且 `skill==\"zuoyou-hubo\"` 时才同意教授「左右互搏」，否则返回 -1 并拒绝。")
lines.append("")
lines.append("> LPC `zhou.c:169-185`。周伯通称「老顽童」，全真教高手（gen=1），不设 int/内功门槛，仅看经验和人品（shen）。")
lines.append("")
lines.append("#### 可学习武功 (`teach_skills`)")
lines.append("")
lines.append("- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，30 项，等级 100–400，`zuoyou-hubo=400` 为最高）。")
lines.append("")
lines.append(f"#### 周伯通 (quanzhen_zhou) 自身武功 (LPC `zhou.c:58-109`)")
lines.append("")
lines.append(skill_table(e, "武功 | 等级"))
lines.append("")
lines.append("#### 不可学习 (no_teach)")
lines.append("")
lines.append("- `xiantian-gong`（“这个我也没弄清楚，你还是去找我师兄学吧。」）；")
lines.append("- `yijin-duangu`（“这玩意我还正在想法忘记，不能教你。」）；")
lines.append("- `shexing-lifan`（“这玩意我还正在想法忘记，不能教你。」）。")
lines.append("")
lines.append("#### 绝招授予 (`ask_*` / `MASTER_D->teach_pfm`)")
lines.append("")
lines.append("- 周伯通开放 2 项绝招授予，均通过 `ask_skill1`/`ask_skill2` 函数实现，**无 `MASTER_D->teach_pfm` 管道**：")
lines.append("")
lines.append("  1. `空明若玄` → `ask_skill1()`：同门弟子、`kongming-quan>=1`、`gongxian>=200`、`shen>=50000`、`kongming-quan>=100`、`max_neili>=1000`；授 `can_perform/kongming-quan/ruo`，消耗 `gongxian=200`。")
lines.append("  2. `空空如也` → `ask_skill2()`：同门弟子、`kongming-quan>=1`、`gongxian>=500`、`shen>=60000`、`kongming-quan>=150`、`max_neili>=2000`；授 `can_perform/kongming-quan/kong`，消耗 `gongxian=500`。")
lines.append("")
lines.append("- 此外，周伯通可通过 `accept_fight` 切磋获胜后传授「左右互搏」(zuoyou-hubo)：玩家需 `combat_exp>=500000` 方可发起切磋，周伯通输掉后设置 `can_learn/zuoyou-hubo/zhou=1`，并奖励经验/潜能/阅历/威望。此后玩家方可向其学习 `zuoyou-hubo`。")
lines.append("")
lines.append("> `zuoyou-hubo`（左右互搏）并非 `ask_*` 绝招，而是通过 `accept_fight`/`win`/`lost` 流程授予；ex 端应建独立 `kind=\"fight_win_grant\"` 管道。")
lines.append("")
lines.append("---")
lines.append("")

# ================= 2.53 gen=2 六位 =================
gen2_files = ["quanzhen/hao.c", "quanzhen/ma.c", "quanzhen/qiu.c", "quanzhen/sun.c", "quanzhen/tan.c", "quanzhen/wangchuyi.c"]
gen2_names = ["郝大通 (Hao Datong)", "马钰 (Ma Yu)", "丘处机 (Qiu Chuji)", "孙不二 (Sun Bu'er)", "谭处端 (Tan Chuduan)", "王处一 (Wang Chuyi)"]
lines.append("### 2.53 全真教 (Quanzhen Sect) — 全真七子之 gen=2 六位弟子 (郝大通、马钰、丘处机、孙不二、谭处端、王处一)")
lines.append("")
lines.append("**师父**：郝大通 (Hao Datong)、马钰 (Ma Yu)、丘处机 (Qiu Chuji)、孙不二 (Sun Bu'er)、谭处端 (Tan Chuduan)、王处一 (Wang Chuyi)")
lines.append("**位置**：全真教重阳宫（room ID 待 clone_lib.ucl 与 room 文件核对）")
lines.append('**数据文件**：`data/world/clone_lib.ucl` (characters "quanzhen_hao" … "quanzhen_wangchuyi")')
lines.append('**LPC 源码**：`/c/files/git/mud/kungfu/class/quanzhen/hao.c`、`ma.c`、`qiu.c`、`sun.c`、`tan.c`、`wangchuyi.c`')
lines.append("")
lines.append("#### 加入条件 (`apprentice` 块)")
lines.append("")
lines.append("- 六位均**先调用 `permit_recruit(ob)`**，失败即返回；`create_family(\"全真教\", 2, \"弟子\")`，gen=2 全真七子。")
lines.append("")
lines.append("  分项条件：")
lines.append("")
lines.append("  - **郝大通**：`xuanmen-neigong>=60` 或 `quanzhen-xinfa>=60`（任一）；`taoism>=60`。")
lines.append("  - **马钰**：`xuanmen-neigong>=120` 或 `quanzhen-xinfa>=120`（任一）；`taoism>=120`。")
lines.append("  - **丘处机**：`xuanmen-neigong>=100` 或 `quanzhen-xinfa>=100`（任一）；`sword>=100`。")
lines.append("  - **孙不二**：**仅收女弟子**（`gender==\"男性\"` 直接拒绝，文案「我不收男徒，你还是去拜我几位师兄为师吧。」）；`xuanmen-neigong>=60` 或 `quanzhen-xinfa>=60`；`taoism>=60`；`shen>=8000`。")
lines.append("  - **谭处端**：`xuanmen-neigong>=100` 或 `quanzhen-xinfa>=100`（任一）；`taoism>=100`。")
lines.append("  - **王处一**：`xuanmen-neigong>=80` 或 `quanzhen-xinfa>=80`（任一）；`taoism>=80`。")
lines.append("")
lines.append("#### 可学习武功 (`teach_skills`)")
lines.append("")
lines.append("- 六位均无 `teach` 块，仅自身 `set_skill` 武功（见下表，等级 70–200）。")
lines.append("")
for fname, label in zip(gen2_files, gen2_names):
    e = quanzhen[fname]
    lines.append(f"#### {label} 自身武功 (LPC `{fname}`)")
    lines.append("")
    lines.append(skill_table(e, "武功 | 等级"))
    lines.append("")
lines.append("#### 不可学习 (no_teach)")
lines.append("")
lines.append("- 六位均无 `no_teach`。")
lines.append("")
lines.append("#### 绝招授予 / 杂项问询 (`inquiry` `ask_skill1` / `ask_skill2`)")
lines.append("")
lines.append("- 郝大通：`破穹云蛟` 问询 → `ask_skill1()`（实现待核，`ask_functions` 抽取为 `skill1` 占位符，ex 端需核对 LPC `ask_skill1` 函数体）。")
lines.append("- 马钰：`玄门金锁` 问询 → `ask_skill1()`（同上）。")
lines.append("- 丘处机：`玉石俱焚` 问询 → `ask_skill1()`（同上）。")
lines.append("- 孙不二：`朝拜天罡` → `ask_skill1()`：同门弟子、`tiangang-chenfa>=1`、`gongxian>=150`、`shen>=10000`、`tiangang-chenfa>=120`、`max_neili>=1500`；授 `can_perform/tiangang-chenfa/bai`，消耗 `gongxian=150`（LPC `sun.c:146-199` 已核读）。")
lines.append("- 谭处端：`三花聚顶` 问询 → `ask_skill1()`（同上，实现待核）。")
lines.append("- 王处一：`缠字诀` → `ask_skill1()`、`定阳针` → `ask_skill2()`（同上，实现待核）。")
lines.append("")
lines.append("> 郝大通/马钰/丘处机/谭处端/王处一的 `ask_*` 函数体未在此次核读范围内，`ask_functions` 抽取为 `skill1`/`skill2` 占位符，ex 端对齐时需逐一核对 LPC 文件中的 `ask_skill1`/`ask_skill2` 实现及对应 `can_perform` 键。")
lines.append("")
lines.append("---")
lines.append("")

# ================= 2.54 gen=3 三位 =================
gen3_files = ["quanzhen/li.c", "quanzhen/qi.c", "quanzhen/yin.c"]
gen3_names = ["李志常 (Li Zhichang)", "祁志诚 (Qi Zhicheng)", "尹志平 (Yin Zhiping)"]
lines.append("### 2.54 全真教 (Quanzhen Sect) — 全真七子之 gen=3 三位弟子 (李志常、祁志诚、尹志平)")
lines.append("")
lines.append("**师父**：李志常 (Li Zhichang)、祁志诚 (Qi Zhicheng)、尹志平 (Yin Zhiping)")
lines.append("**位置**：全真教重阳宫（room ID 待 clone_lib.ucl 与 room 文件核对）")
lines.append('**数据文件**：`data/world/clone_lib.ucl` (characters "quanzhen_li" / "quanzhen_qi" / "quanzhen_yin")')
lines.append('**LPC 源码**：`/c/files/git/mud/kungfu/class/quanzhen/li.c`、`qi.c`、`yin.c`')
lines.append("")
lines.append("#### 加入条件 (`apprentice` 块)")
lines.append("")
lines.append("- 三位均**先调用 `permit_recruit(ob)`**，失败即返回；`create_family(\"全真教\", 3, \"弟子\")`，gen=3 全真七子师侄。")
lines.append("")
lines.append("  分项条件：")
lines.append("")
lines.append("  - **李志常**：`shen>=3000`，无内功/道学门槛。")
lines.append("  - **祁志诚**：`shen>=2000`，无内功/道学门槛。")
lines.append("  - **尹志平**：`xuanmen-neigong>=30` 或 `quanzhen-xinfa>=30`（任一）；`shen>=3000`。")
lines.append("")
lines.append("#### 可学习武功 (`teach_skills`)")
lines.append("")
lines.append("- 三位均无 `teach` 块，仅自身 `set_skill` 武功（见下表，等级 70–160）。")
lines.append("")
for fname, label in zip(gen3_files, gen3_names):
    e = quanzhen[fname]
    lines.append(f"#### {label} 自身武功 (LPC `{fname}`)")
    lines.append("")
    lines.append(skill_table(e, "武功 | 等级"))
    lines.append("")
lines.append("#### 不可学习 (no_teach)")
lines.append("")
lines.append("- 三位均无 `no_teach`。")
lines.append("")
lines.append("#### 绝招授予 / 杂项问询 (`inquiry` `ask_skill1` / `ask_skill2` / `ask_skill3`)")
lines.append("")
lines.append("- 李志常、祁志诚：无特殊问询，无绝招授予。")
lines.append("- 尹志平：`剑指南山` → `ask_skill1()`、`群星璀璨` → `ask_skill2()`、`三连环` → `ask_skill3()`（`ask_functions` 抽取为 `skill1`/`skill2`/`skill3` 占位符，ex 端需核对 LPC 实现）。")
lines.append("")
lines.append("---")
lines.append("")

# ================= 2.55 gen=4 两位 =================
gen4_files = ["quanzhen/ji.c", "quanzhen/pi.c"]
gen4_names = ["姬清虚 (Ji Qingxu)", "皮清玄 (Pi Qingxuan)"]
lines.append("### 2.55 全真教 (Quanzhen Sect) — 全真七子之 gen=4 两位弟子 (姬清虚、皮清玄)")
lines.append("")
lines.append("**师父**：姬清虚 (Ji Qingxu)、皮清玄 (Pi Qingxuan)")
lines.append("**位置**：全真教重阳宫（room ID 待 clone_lib.ucl 与 room 文件核对）")
lines.append('**数据文件**：`data/world/clone_lib.ucl` (characters "quanzhen_ji" / "quanzhen_pi")')
lines.append('**LPC 源码**：`/c/files/git/mud/kungfu/class/quanzhen/ji.c`、`pi.c`')
lines.append("")
lines.append("#### 加入条件 (`apprentice` 块)")
lines.append("")
lines.append("- 两位均**无自定义 `attempt_apprentice` 中的 `permit_recruit` 调用**：`attempt_apprentice` 直接输出拒绝文案并 `return`，**不收任何徒弟**：")
lines.append("")
lines.append("  - 姬清虚：`command(\"shy\")`；`command(\"say 对…对不起。我也是刚入门不久。\")`；`return;`。")
lines.append("  - 皮清玄：`command(\"ah\")`；`command(\"say 我…我也才刚拜师不久，怎能收徒。\")`；`return;`。")
lines.append("")
lines.append("> 两位为 gen=4 新入门弟子，`create_family(\"全真教\", 4, \"弟子\")`，属于「名义上的 F_MASTER」但不实际收徒。ex 端 `apprentice` 块应标记为不可收徒（或走 `permit_recruit` 默认门控后被拒）。")
lines.append("")
lines.append("#### 可学习武功 (`teach_skills`)")
lines.append("")
lines.append("- 两位均无 `teach` 块，仅自身 `set_skill` 武功（见下表，等级 20–60）。")
lines.append("")
for fname, label in zip(gen4_files, gen4_names):
    e = quanzhen[fname]
    lines.append(f"#### {label} 自身武功 (LPC `{fname}`)")
    lines.append("")
    lines.append(skill_table(e, "武功 | 等级"))
    lines.append("")
lines.append("#### 不可学习 (no_teach)")
lines.append("")
lines.append("- 两位均无 `no_teach`。")
lines.append("")
lines.append("#### 绝招授予 / 杂项问询 (`inquiry`)")
lines.append("")
lines.append("- 姬清虚、皮清玄：`ask_functions` 抽取为 `skill1` 占位符（`inquiry_topics` 分别为 `破穹云蛟`、`玄门金锁`），但 `attempt_apprentice` 不收徒，ex 端对齐时需确认是否应开放问询绝招。")
lines.append("")
lines.append("---")
lines.append("")

OUT.write_text(annotate_markdown("\n".join(lines)), encoding="utf-8")
print(f"Wrote {OUT} ({len(lines)} lines)")
