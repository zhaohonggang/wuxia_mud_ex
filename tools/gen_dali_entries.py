#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1589: render 段氏皇族 11 undocumented F_MASTER NPCs into doc-ready markdown (### 2.76-2.86).

Tables are emitted directly from tools/master_skills_raw.json (no hand transcription).
Narrative blocks are hand-written from LPC reads (duan/chu.c, daobf.c, duanzc.c, duanzm.c,
fan.c, fu.c, gao.c, gu.c, hua.c, yideng.c, zhu.c read in full).

All 11 段氏皇族 entries report "no_teach": [] in JSON, and LPC reads confirmed no
set("no_teach/...") calls exist — so no NO_TEACH_OVERRIDE is needed (unlike gaibang).
"""

import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
dali = {e["file"]: e for e in RAW if e["family"] == "段氏皇族"}
assert len(dali) == 11, len(dali)

OUT = Path("tools/dali_entries_generated.md")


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


def inquiry_lines(e):
    """Render inquiry_topics / ask_skill grant blocks from JSON inquiry_topics."""
    topics = e["inquiry_topics"] or []
    if not topics:
        return ["- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。", ""]
    out = []
    skill_fn_map = {
        "duan/daobf.c": {
            "skill1": ("凤栖于梧", "feifeng-bian/xi"),
        },
        "duan/duanzc.c": {
            "skill1": ("乾阳神指", "qiantian-zhi/zhi"),
            "skill2": ("风云变幻", "wuluo-zhang/bian"),
            "skill3": ("金玉满堂", "jinyu-quan/man"),
            "skill4": ("惊天一剑", "duanjia-jian/jing"),
        },
        "duan/duanzm.c": {
            "skill1": ("五绝连环", "duanjia-jian/lian"),
            "skill2": ("起死回生", "yiyang-zhi/heal"),
            "skill3": ("神指点穴", "yiyang-zhi/dian"),
            "skill4": ("一指乾坤", "yiyang-zhi/qian"),
            "maijing1": ("王叔和脉经", "— (maijing 问询，非武功授予)"),
            "maijing2": ("玉颧神脉经", "— (majing 问询，非武功授予)"),
        },
        "duan/gu.c": {
            "skill1": ("错字诀", "pangen-cuojiefu/cuo"),
        },
        "duan/hua.c": {
            "skill1": ("弑元诀", "yuezhao-gong/shi"),
        },
        "duan/yideng.c": {
            "skill1": ("阳关三叠", "yiyang-zhi/die"),
            "skill2": ("先天功乾阳剑气", "xiantian-gong/jian"),
        },
        "duan/zhu.c": {
            "skill1": ("透骨钉", "qingliang-daxuefa/ding"),
        },
    }
    mapping = skill_fn_map.get(e["file"], {})
    n = 0
    for topic_name, fn in topics:
        if fn in mapping:
            display_name, pfm = mapping[fn]
            n += 1
            out.append(f"  {n}. `{display_name}` → `ask_{fn}()`（`{pfm}`）")
        else:
            n += 1
            out.append(f"  {n}. `{topic_name}` → `ask_{fn}()`")
    if not out:
        return ["- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。", ""]
    return out + [""]


lines = []

# ================= 2.76 褚万里 =================
e = dali["duan/chu.c"]
lines.append("### 2.76 段氏皇族 (Dali Royal Family) — 褚万里")
lines.append("")
lines.append('**师父**：褚万里 (Chu Wanli)')
lines.append("**位置**：大理（room ID 待 clone_lib.ucl 与 room 文件核对）")
lines.append('**数据文件**：`data/world/clone_lib.ucl` (characters "duan_chu")')
lines.append('**LPC 源码**：`/c/files/git/mud/kungfu/class/duan/chu.c`')
lines.append("")
lines.append("#### 加入条件 (`apprentice` 块)")
lines.append("")
lines.append("- LPC `chu.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，随后直接拒绝：`command(\"shake\")` + `command(\"say 世子殿下何需如此，只要有事吩咐在下一声便是。\")`；不收任何徒弟。")
lines.append("")
lines.append("> 褚万里为段氏皇族家臣（gen=15），不收徒弟。ex 端 `apprentice` 块应标记为不可收徒。")
lines.append("")
lines.append("#### 可学习武功 (`teach_skills`)")
lines.append("")
lines.append("- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，13 项，等级 80–140）。")
lines.append("")
lines.append(f"#### 褚万里 (duan_chu) 自身武功 (LPC `chu.c`)")
lines.append("")
lines.append(skill_table(e, "武功 | 等级"))
lines.append("")
lines.append("#### 不可学习 (no_teach)")
lines.append("")
for line in no_teach_lines(e):
    lines.append(line)
lines.append("")
lines.append("#### 绝招授予 (`ask_skill1`–`ask_skill4`)")
lines.append("")
for line in inquiry_lines(e):
    lines.append(line)
lines.append("---")
lines.append("")

# ================= 2.77 刀白凤 =================
e = dali["duan/daobf.c"]
lines.append("### 2.77 段氏皇族 (Dali Royal Family) — 刀白凤")
lines.append("")
lines.append('**师父**：刀白凤 (Dao Baifeng)')
lines.append("**位置**：大理（room ID 待 clone_lib.ucl 与 room 文件核对）")
lines.append('**数据文件**：`data/world/clone_lib.ucl` (characters "duan_daobf")')
lines.append('**LPC 源码**：`/c/files/git/mud/kungfu/class/duan/daobf.c`')
lines.append("")
lines.append("#### 加入条件 (`apprentice` 块)")
lines.append("")
lines.append("- LPC `daobf.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，随后拒绝：`command(\"sigh\")` + `command(\"say 我早已看破红尘，你又来烦我做甚？\")`；若弟子为女性，进一步说 `command(\"say 待他日你功力深厚，我倒是可以传你一套鞭法。\")`；不收任何徒弟。")
lines.append("")
lines.append("> 刀白凤为段氏皇族王妃（gen=15，女性），不收徒弟，但对女性弟子敞开鞭法传授之门。ex 端 `apprentice` 块应标记为不可收徒。")
lines.append("")
lines.append("#### 可学习武功 (`teach_skills`)")
lines.append("")
lines.append("- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，19 项，等级 100–240）。")
lines.append("")
lines.append(f"#### 刀白凤 (duan_daobf) 自身武功 (LPC `daobf.c`)")
lines.append("")
lines.append(skill_table(e, "武功 | 等级"))
lines.append("")
lines.append("#### 不可学习 (no_teach)")
lines.append("")
for line in no_teach_lines(e):
    lines.append(line)
lines.append("")
lines.append("#### 绝招授予 (`ask_skill1`) / `recognize_apprentice`")
lines.append("")
lines.append("- `recognize_apprentice` 单独开放 `whip`/`feifeng-bian` 学习权限，要求 段氏皇族 家族且女性，`combat_exp>=30000`。")
lines.append("")
for line in inquiry_lines(e):
    lines.append(line)
lines.append("---")
lines.append("")

# ================= 2.78 段正淳 =================
e = dali["duan/duanzc.c"]
lines.append("### 2.78 段氏皇族 (Dali Royal Family) — 段正淳")
lines.append("")
lines.append('**师父**：段正淳 (Duan Zhengchun)')
lines.append("**位置**：大理（room ID 待 clone_lib.ucl 与 room 文件核对）")
lines.append('**数据文件**：`data/world/clone_lib.ucl` (characters "duan_duanzc")')
lines.append('**LPC 源码**：`/c/files/git/mud/kungfu/class/duan/duanzc.c`')
lines.append("")
lines.append("#### 加入条件 (`apprentice` 块)")
lines.append("")
lines.append("- LPC `duanzc.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；满足后 `command(\"nod\")` + `command(\"say 我就收下你，望你好好学习我段家武技，将来有所作为。\")` + `command(\"recruit \" + ob->query(\"id\"))` 收徒。")
lines.append("")
lines.append("> 段正淳为段氏皇族传人（gen=15），`attempt_apprentice` 直接 `recruit` 收徒，无额外门槛（除先通过 `permit_recruit`）。")
lines.append("")
lines.append("#### 可学习武功 (`teach_skills`)")
lines.append("")
lines.append("- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，18 项，等级 180–240）。")
lines.append("")
lines.append(f"#### 段正淳 (duan_duanzc) 自身武功 (LPC `duanzc.c`)")
lines.append("")
lines.append(skill_table(e, "武功 | 等级"))
lines.append("")
lines.append("#### 不可学习 (no_teach)")
lines.append("")
for line in no_teach_lines(e):
    lines.append(line)
lines.append("")
lines.append("#### 绝招授予 (`ask_skill1`–`ask_skill4`)")
lines.append("")
for line in inquiry_lines(e):
    lines.append(line)
lines.append("---")
lines.append("")

# ================= 2.79 段正明 =================
e = dali["duan/duanzm.c"]
lines.append("### 2.79 段氏皇族 (Dali Royal Family) — 段正明")
lines.append("")
lines.append('**师父**：段正明 (Duan Zhengming)')
lines.append("**位置**：大理（room ID 待 clone_lib.ucl 与 room 文件核对）")
lines.append('**数据文件**：`data/world/clone_lib.ucl` (characters "duan_duanzm")')
lines.append('**LPC 源码**：`/c/files/git/mud/kungfu/class/duan/duanzm.c`')
lines.append("")
lines.append("#### 加入条件 (`apprentice` 块)")
lines.append("")
lines.append("- LPC `duanzm.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；进一步要求：`shen>=50000`；`duanshi-xinfa>=100`；`combat_exp>=400000`；满足后 `command(\"recruit \" + ob->query(\"id\"))` 收徒。")
lines.append("")
lines.append("> 段正明为段氏皇族传人（gen=15），收徒门槛较高（shen>=50000，duanshi-xinfa>=100，exp>=400000，需先通过 `permit_recruit`）。")
lines.append("")
lines.append("#### 可学习武功 (`teach_skills`)")
lines.append("")
lines.append("- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，20 项，等级 240–280）。")
lines.append("")
lines.append(f"#### 段正明 (duan_duanzm) 自身武功 (LPC `duanzm.c`)")
lines.append("")
lines.append(skill_table(e, "武功 | 等级"))
lines.append("")
lines.append("#### 不可学习 (no_teach)")
lines.append("")
for line in no_teach_lines(e):
    lines.append(line)
lines.append("")
lines.append("#### 绝招授予 (`ask_skill1`–`ask_skill4`) + 问询 (`maijing1`/`maijing2`)")
lines.append("")
for line in inquiry_lines(e):
    lines.append(line)
lines.append("---")
lines.append("")

# ================= 2.80 范骅 =================
e = dali["duan/fan.c"]
lines.append("### 2.80 段氏皇族 (Dali Royal Family) — 范骅")
lines.append("")
lines.append('**师父**：范骅 (Fan Hua)')
lines.append("**位置**：大理（room ID 待 clone_lib.ucl 与 room 文件核对）")
lines.append('**数据文件**：`data/world/clone_lib.ucl` (characters "duan_fan")')
lines.append('**LPC 源码**：`/c/files/git/mud/kungfu/class/duan/fan.c`')
lines.append("")
lines.append("#### 加入条件 (`apprentice` 块)")
lines.append("")
lines.append("- LPC `fan.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，随后拒绝：`command(\"smile\")` + `command(\"say 世子殿下何需如此，只要有事吩咐在下一声便是。\")`；不收任何徒弟。")
lines.append("")
lines.append("> 范骅为段氏皇族司马（gen=15），不收徒弟。ex 端 `apprentice` 块应标记为不可收徒。")
lines.append("")
lines.append("#### 可学习武功 (`teach_skills`)")
lines.append("")
lines.append("- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，13 项，等级 120–180）。")
lines.append("")
lines.append(f"#### 范骅 (duan_fan) 自身武功 (LPC `fan.c`)")
lines.append("")
lines.append(skill_table(e, "武功 | 等级"))
lines.append("")
lines.append("#### 不可学习 (no_teach)")
lines.append("")
for line in no_teach_lines(e):
    lines.append(line)
lines.append("")
lines.append("#### 绝招授予 (`ask_skill1`–`ask_skill4`)")
lines.append("")
for line in inquiry_lines(e):
    lines.append(line)
lines.append("---")
lines.append("")

# ================= 2.81 傅思归 =================
e = dali["duan/fu.c"]
lines.append("### 2.81 段氏皇族 (Dali Royal Family) — 傅思归")
lines.append("")
lines.append('**师父**：傅思归 (Fu Sigui)')
lines.append("**位置**：大理（room ID 待 clone_lib.ucl 与 room 文件核对）")
lines.append('**数据文件**：`data/world/clone_lib.ucl` (characters "duan_fu")')
lines.append('**LPC 源码**：`/c/files/git/mud/kungfu/class/duan/fu.c`')
lines.append("")
lines.append("#### 加入条件 (`apprentice` 块)")
lines.append("")
lines.append("- LPC `fu.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，随后拒绝：`command(\"ah\")` + `command(\"say 世子殿下何需如此，只要有事吩咐在下一声便是。\")`；不收任何徒弟。")
lines.append("")
lines.append("> 傅思归为段氏皇族家臣（gen=15），不收徒弟。ex 端 `apprentice` 块应标记为不可收徒。")
lines.append("")
lines.append("#### 可学习武功 (`teach_skills`)")
lines.append("")
lines.append("- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，13 项，等级 80–140）。")
lines.append("")
lines.append(f"#### 傅思归 (duan_fu) 自身武功 (LPC `fu.c`)")
lines.append("")
lines.append(skill_table(e, "武功 | 等级"))
lines.append("")
lines.append("#### 不可学习 (no_teach)")
lines.append("")
for line in no_teach_lines(e):
    lines.append(line)
lines.append("")
lines.append("#### 绝招授予 (`ask_skill1`–`ask_skill4`)")
lines.append("")
for line in inquiry_lines(e):
    lines.append(line)
lines.append("---")
lines.append("")

# ================= 2.82 高升泰 =================
e = dali["duan/gao.c"]
lines.append("### 2.82 段氏皇族 (Dali Royal Family) — 高升泰")
lines.append("")
lines.append('**师父**：高升泰 (Gao Shengtai)')
lines.append("**位置**：大理（room ID 待 clone_lib.ucl 与 room 文件核对）")
lines.append('**数据文件**：`data/world/clone_lib.ucl` (characters "duan_gao")')
lines.append('**LPC 源码**：`/c/files/git/mud/kungfu/class/duan/gao.c`')
lines.append("")
lines.append("#### 加入条件 (`apprentice` 块)")
lines.append("")
lines.append("- LPC `gao.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，随后拒绝：`command(\"haha\")` + `command(\"say 世子殿下何需如此，有事吩咐在下一声便是。\")`；不收任何徒弟。")
lines.append("")
lines.append("> 高升泰为段氏皇族善阐侯（gen=15），不收徒弟。ex 端 `apprentice` 块应标记为不可收徒。")
lines.append("")
lines.append("#### 可学习武功 (`teach_skills`)")
lines.append("")
lines.append("- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，13 项，等级 200–220）。")
lines.append("")
lines.append(f"#### 高升泰 (duan_gao) 自身武功 (LPC `gao.c`)")
lines.append("")
lines.append(skill_table(e, "武功 | 等级"))
lines.append("")
lines.append("#### 不可学习 (no_teach)")
lines.append("")
for line in no_teach_lines(e):
    lines.append(line)
lines.append("")
lines.append("#### 绝招授予 (`ask_skill1`–`ask_skill4`)")
lines.append("")
for line in inquiry_lines(e):
    lines.append(line)
lines.append("---")
lines.append("")

# ================= 2.83 古笃诚 =================
e = dali["duan/gu.c"]
lines.append("### 2.83 段氏皇族 (Dali Royal Family) — 古笃诚")
lines.append("")
lines.append('**师父**：古笃诚 (Gu Ducheng)')
lines.append("**位置**：大理（room ID 待 clone_lib.ucl 与 room 文件核对）")
lines.append('**数据文件**：`data/world/clone_lib.ucl` (characters "duan_gu")')
lines.append('**LPC 源码**：`/c/files/git/mud/kungfu/class/duan/gu.c`')
lines.append("")
lines.append("#### 加入条件 (`apprentice` 块)")
lines.append("")
lines.append("- LPC `gu.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，随后拒绝：`command(\"ah\")` + `command(\"say 世子殿下何需如此，只要有事吩咐在下一声便是。\")` + `command(\"say 若世子不嫌弃，我这里倒是有一套斧法可以传授予你。\")`；不收任何徒弟。")
lines.append("")
lines.append("> 古笃诚为段氏皇族家臣（gen=15），不收徒弟，但对世子敞开斧法传授之门。ex 端 `apprentice` 块应标记为不可收徒。")
lines.append("")
lines.append("#### 可学习武功 (`teach_skills`)")
lines.append("")
lines.append("- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，13 项，等级 80–140）。")
lines.append("")
lines.append(f"#### 古笃诚 (duan_gu) 自身武功 (LPC `gu.c`)")
lines.append("")
lines.append(skill_table(e, "武功 | 等级"))
lines.append("")
lines.append("#### 不可学习 (no_teach)")
lines.append("")
for line in no_teach_lines(e):
    lines.append(line)
lines.append("")
lines.append("#### 绝招授予 (`ask_skill1`) / `recognize_apprentice`")
lines.append("")
lines.append("- `recognize_apprentice` 单独开放 `hammer`/`pangen-cuojiefu` 学习权限，要求 段氏皇族 家族。")
lines.append("")
for line in inquiry_lines(e):
    lines.append(line)
lines.append("---")
lines.append("")

# ================= 2.84 华赫艮 =================
e = dali["duan/hua.c"]
lines.append("### 2.84 段氏皇族 (Dali Royal Family) — 华赫艮")
lines.append("")
lines.append('**师父**：华赫艮 (Hua Hegeng)')
lines.append("**位置**：大理（room ID 待 clone_lib.ucl 与 room 文件核对）")
lines.append('**数据文件**：`data/world/clone_lib.ucl` (characters "duan_hua")')
lines.append('**LPC 源码**：`/c/files/git/mud/kungfu/class/duan/hua.c`')
lines.append("")
lines.append("#### 加入条件 (`apprentice` 块)")
lines.append("")
lines.append("- LPC `hua.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，随后拒绝：`command(\"smile\")` + `command(\"say 世子殿下何需如此，只要有事吩咐在下一声便是。\")` + `command(\"say 若世子不嫌弃，我这里倒是有一套爪法可以传授予你。\")`；不收任何徒弟。")
lines.append("")
lines.append("> 华赫艮为段氏皇族司徒（gen=15），不收徒弟，但对世子敞开爪法传授之门。ex 端 `apprentice` 块应标记为不可收徒。")
lines.append("")
lines.append("#### 可学习武功 (`teach_skills`)")
lines.append("")
lines.append("- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，13 项，等级 120–180）。")
lines.append("")
lines.append(f"#### 华赫艮 (duan_hua) 自身武功 (LPC `hua.c`)")
lines.append("")
lines.append(skill_table(e, "武功 | 等级"))
lines.append("")
lines.append("#### 不可学习 (no_teach)")
lines.append("")
for line in no_teach_lines(e):
    lines.append(line)
lines.append("")
lines.append("#### 绝招授予 (`ask_skill1`) / `recognize_apprentice`")
lines.append("")
lines.append("- `recognize_apprentice` 单独开放 `claw`/`yuezhao-gong` 学习权限，要求 段氏皇族 家族。")
lines.append("")
for line in inquiry_lines(e):
    lines.append(line)
lines.append("---")
lines.append("")

# ================= 2.85 一灯大师 =================
e = dali["duan/yideng.c"]
lines.append("### 2.85 段氏皇族 (Dali Royal Family) — 一灯大师")
lines.append("")
lines.append('**师父**：一灯大师 (Yi Deng Dashi)')
lines.append("**位置**：大理（room ID 待 clone_lib.ucl 与 room 文件核对）")
lines.append('**数据文件**：`data/world/clone_lib.ucl` (characters "duan_yideng")')
lines.append('**LPC 源码**：`/c/files/git/mud/kungfu/class/duan/yideng.c`')
lines.append("")
lines.append("#### 加入条件 (`apprentice` 块)")
lines.append("")
lines.append("- LPC `yideng.c` **无 `attempt_apprentice`**（`attempt_apprentice: null`），没有 `recruit` 收徒块；`recognize_apprentice` 单独开放 `sanscrit`/`buddhism` 学习权限，要求 `shen>=0`。")
lines.append("")
lines.append("> 一灯大师为段氏皇族传人（gen=11），无 `attempt_apprentice` 收徒逻辑；ex 端 `apprentice` 块应标记为不可收徒，仅通过 `recognize_apprentice` 开放经文/佛学类武功学习。")
lines.append("")
lines.append("#### 可学习武功 (`teach_skills`)")
lines.append("")
lines.append("- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，23 项，等级 240–340）。")
lines.append("")
lines.append(f"#### 一灯大师 (duan_yideng) 自身武功 (LPC `yideng.c`)")
lines.append("")
lines.append(skill_table(e, "武功 | 等级"))
lines.append("")
lines.append("#### 不可学习 (no_teach)")
lines.append("")
for line in no_teach_lines(e):
    lines.append(line)
lines.append("")
lines.append("#### 绝招授予 (`ask_skill1`–`ask_skill2`) / `inquiry`")
lines.append("")
for line in inquiry_lines(e):
    lines.append(line)
lines.append("> `先天功乾阳剑气` 向 全真教 和 段氏皇族 双家族开放。")
lines.append("---")
lines.append("")

# ================= 2.86 朱丹臣 =================
e = dali["duan/zhu.c"]
lines.append("### 2.86 段氏皇族 (Dali Royal Family) — 朱丹臣")
lines.append("")
lines.append('**师父**：朱丹臣 (Zhu Danchen)')
lines.append("**位置**：大理（room ID 待 clone_lib.ucl 与 room 文件核对）")
lines.append('**数据文件**：`data/world/clone_lib.ucl` (characters "duan_zhu")')
lines.append('**LPC 源码**：`/c/files/git/mud/kungfu/class/duan/zhu.c`')
lines.append("")
lines.append("#### 加入条件 (`apprentice` 块)")
lines.append("")
lines.append("- LPC `zhu.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，随后拒绝：`command(\"smile\")` + `command(\"say 世子殿下何需如此，只要有事吩咐在下一声便是。\")` + `command(\"say 若世子不嫌弃，我这里倒是有一套笔法可以传授予你。\")`；不收任何徒弟。")
lines.append("")
lines.append("> 朱丹臣为段氏皇族家臣（gen=15），不收徒弟，但对世子敞开笔法传授之门。ex 端 `apprentice` 块应标记为不可收徒。")
lines.append("")
lines.append("#### 可学习武功 (`teach_skills`)")
lines.append("")
lines.append("- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，13 项，等级 120–280）。")
lines.append("")
lines.append(f"#### 朱丹臣 (duan_zhu) 自身武功 (LPC `zhu.c`)")
lines.append("")
lines.append(skill_table(e, "武功 | 等级"))
lines.append("")
lines.append("#### 不可学习 (no_teach)")
lines.append("")
for line in no_teach_lines(e):
    lines.append(line)
lines.append("")
lines.append("#### 绝招授予 (`ask_skill1`) / `recognize_apprentice`")
lines.append("")
lines.append("- `recognize_apprentice` 单独开放 `dagger`/`qingliang-daxuefa` 学习权限，要求 段氏皇族 家族。")
lines.append("")
for line in inquiry_lines(e):
    lines.append(line)
lines.append("---")
lines.append("")

OUT.write_text(annotate_markdown("\n".join(lines)), encoding="utf-8")
print(f"Wrote {OUT} ({len(lines)} lines)")
