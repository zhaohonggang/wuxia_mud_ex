#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1611: render 昆仑派 4 undocumented F_MASTER NPCs into doc-ready markdown (### 2.157-2.160).

四位昆仑派 F_MASTER 均 `attempt_apprentice=null`（LPC 无自定义收徒逻辑），走 UCL `apprentice { permit_recruit=true }` 默认门控，各自叠加性别/经验/技能/侠义/智力门控。

1) 班淑娴 (kunlun/banshuxian.c, gen 4, 女性, class=null, 掌门夫人, shen_type 未标注/中立)
   - UCL apprentice: family=昆仑派, permit_recruit=true, gender=女性,
     gender_deny="我看见你们这些臭男人就烦，快给我滚开！",
     min_exp=150000, min_skills={kunlun_xinfa=80},
     betray_sect_deny/betray_times_deny/other_family_deny。
   - 门神：仅收女性，min_exp=150000，kunlun_xinfa≥80，拒叛教/他派。
   - teach_skills: 21 项（force 210 → martial_cognize 200，全部 gongxian=0）。
   - no_teach: 无（JSON []，UCL 无 no_teach 块）。
   - inquiries: 2 × sect_master_grant 绝招（损筋诀/min_gongxian=400；无声无色/min_gongxian=1200）
     + 5 × 纯文本（域外梵音/流星电闪/玉碎昆冈/石破天惊/迅雷一击 →「这招你找我丈夫学去，别来烦我。」）
     + 2 × 纯文本（绝技/绝招 →「你要问什么绝技？」）。
   - teach_pfm=[], accept_ask_body=null。

2) 何足道 (kunlun/hezudao.c, gen 1, 男性, class=null, 祖师, 昆仑三圣, shen_type=1 正派)
   - UCL apprentice: family=昆仑派, permit_recruit=true,
     min_shen=10000, min_exp=400000, hard_min_int=38,
     min_skills={liangyi_shengong=100, zhengliangyi_jian=100},
     betray_sect_deny/betray_times_deny/other_family_deny。
   - 门神：正派 shen≥10000，min_exp=400000，int≥38，liangyi_shengong≥100 且 zhengliangyi_jian≥100，拒叛教/他派。
   - teach_skills: 29 项（force 300 → martial_cognize 300，sword/qiankun_jian/tanqin_jifa/jian_jia/qiuyue_lai/chess=320，literate=280，全部 gongxian=0）。
   - no_teach: 无。
   - inquiries: 4 × sect_master_grant 绝招（乾坤劲/日月乾坤/逆转乾坤/日入空山）
     + 1 × npc_item_grant（两极剑 clone_lib:liangjijian，count=1，master_id=true，
       min_skill_levels qiankun_jian=150，OR tanqin_jifa=120/chess=120）
     + 2 × 纯文本（绝技/绝招）。
   - teach_pfm=[], accept_ask_body=null。

3) 卫四娘 (kunlun/weisiniang.c, gen 5, 女性, class=null, 弟子, 闪电娘娘, shen_type 未标注)
   - UCL apprentice: family=昆仑派, permit_recruit=true, gender=女性,
     gender_deny="师傅不准我收男弟子，你去找我师兄去吧。",
     min_exp=10000, min_skills={kunlun_xinfa=30},
     betray_sect_deny/betray_times_deny/other_family_deny。
   - 门神：仅收女性，min_exp=10000，kunlun_xinfa≥30，拒叛教/他派。
   - teach_skills: 17 项（force 130 → martial_cognize 120，全部 gongxian=0）。
   - no_teach: UCL {liangyi_shengong="两仪神功需得掌门人亲自传授。",
     zhengliangyi_jian="正两仪剑法乃本门神功，需要掌门人亲自传授。"}（JSON no_teach 同两项，已合并）。
   - inquiries: 无。
   - teach_pfm=[], accept_ask_body=null。

4) 西华子 (kunlun/xihuazi.c, gen 5, 男性, class=null, 弟子, shen_type 未标注)
   - UCL apprentice: family=昆仑派, permit_recruit=true, gender=男性,
     gender_deny="师傅不准我收女弟子，你去找我几个师妹吧。",
     min_exp=10000, min_skills={kunlun_xinfa=30},
     betray_sect_deny/betray_times_deny/other_family_deny。
   - 门神：仅收男性，min_exp=10000，kunlun_xinfa≥30，拒叛教/他派。
   - teach_skills: 17 项（force 150 → martial_cognize 100，全部 gongxian=0）。
   - no_teach: UCL 同卫四娘。
   - inquiries: 无。
   - inherit F_GUARDER（守前厅，拒擅闯/背负他人），注：meta.guarder 由 loader 转换。
   - teach_pfm=[], accept_ask_body=null。

Tables for `set_skill` (自身武功) are emitted directly from tools/master_skills_raw.json.
`teach_skills` sourced from `data/world/clone_lib.ucl` `teach` 块 (verified against UCL reads).
All `inquiry` entries sourced from `data/world/clone_lib.ucl` `inquiries` 块 + JSON `inquiry_topics`.
"""

import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
kunlun = {e["file"]: e for e in RAW if e["family"] == "昆仑派" and e["file"].startswith("kunlun/")}
assert len(kunlun) == 4, len(kunlun)

FILE_ORDER = [
    "kunlun/banshuxian.c",
    "kunlun/hezudao.c",
    "kunlun/weisiniang.c",
    "kunlun/xihuazi.c",
]
for f in FILE_ORDER:
    assert f in kunlun, f

OUT = Path("tools/kunlun_entries_generated.md")

# ---------------------------------------------------------------------------
# UCL `teach.teach_skills` (verified against clone_lib.ucl reads). gongxian=0 for all.
# Keyed by UCL character ID. Each: (武功, 可教上限, 消费贡献度)
# ---------------------------------------------------------------------------
TEACH_SKILLS = {
    "kunlun_banshuxian": [
        ("force", 210, 0), ("kunlun_xinfa", 200, 0), ("liangyi_shengong", 210, 0),
        ("dodge", 180, 0), ("chuanyun_bu", 180, 0), ("hand", 210, 0),
        ("sanyin_shou", 210, 0), ("cuff", 210, 0), ("zhentian_quan", 210, 0),
        ("parry", 200, 0), ("sword", 200, 0), ("kunlun_jian", 200, 0),
        ("xunlei_jian", 200, 0), ("zhengliangyi_jian", 200, 0), ("throwing", 180, 0),
        ("kunlun_qifa", 180, 0), ("tanqin_jifa", 160, 0), ("qiuyue_lai", 160, 0),
        ("literate", 220, 0), ("martial_cognize", 200, 0),
    ],
    "kunlun_hezudao": [
        ("force", 300, 0), ("kunlun_xinfa", 300, 0), ("liangyi_shengong", 300, 0),
        ("dodge", 300, 0), ("chuanyun_bu", 300, 0), ("strike", 300, 0),
        ("kunlun_zhang", 300, 0), ("hand", 300, 0), ("sanyin_shou", 300, 0),
        ("cuff", 300, 0), ("zhentian_quan", 300, 0), ("parry", 300, 0),
        ("sword", 320, 0), ("kunlun_jian", 300, 0), ("xunlei_jian", 300, 0),
        ("zhengliangyi_jian", 300, 0), ("qiankun_jian", 320, 0), ("throwing", 300, 0),
        ("kunlun_qifa", 300, 0), ("tanqin_jifa", 320, 0), ("jian_jia", 320, 0),
        ("qiuyue_lai", 320, 0), ("tieqin_yin", 300, 0), ("chess", 320, 0),
        ("literate", 280, 0), ("martial_cognize", 300, 0),
    ],
    "kunlun_weisiniang": [
        ("force", 130, 0), ("kunlun_xinfa", 130, 0), ("dodge", 130, 0),
        ("chuanyun_bu", 130, 0), ("hand", 140, 0), ("sanyin_shou", 140, 0),
        ("cuff", 140, 0), ("zhentian_quan", 140, 0), ("parry", 140, 0),
        ("sword", 130, 0), ("xunlei_jian", 130, 0), ("throwing", 140, 0),
        ("kunlun_qifa", 140, 0), ("literate", 140, 0), ("liangyi_shengong", 130, 0),
        ("zhengliangyi_jian", 130, 0), ("martial_cognize", 120, 0),
    ],
    "kunlun_xihuazi": [
        ("force", 150, 0), ("kunlun_xinfa", 150, 0), ("dodge", 120, 0),
        ("chuanyun_bu", 120, 0), ("hand", 120, 0), ("sanyin_shou", 120, 0),
        ("cuff", 120, 0), ("zhentian_quan", 120, 0), ("parry", 120, 0),
        ("sword", 150, 0), ("xunlei_jian", 150, 0), ("throwing", 120, 0),
        ("kunlun_qifa", 120, 0), ("literate", 140, 0), ("liangyi_shengong", 120, 0),
        ("zhengliangyi_jian", 120, 0), ("martial_cognize", 100, 0),
    ],
}

# UCL character IDs
UCL_ID = {
    "kunlun/banshuxian.c": "kunlun_banshuxian",
    "kunlun/hezudao.c": "kunlun_hezudao",
    "kunlun/weisiniang.c": "kunlun_weisiniang",
    "kunlun/xihuazi.c": "kunlun_xihuazi",
}

SECTION_TITLES = {
    "kunlun/banshuxian.c":   ("2.157", "班淑娴 (Ban Shuxian)"),
    "kunlun/hezudao.c":      ("2.158", "何足道 (He Zudao)"),
    "kunlun/weisiniang.c":   ("2.159", "卫四娘 (Wei Siniang)"),
    "kunlun/xihuazi.c":      ("2.160", "西华子 (Xi Huazi)"),
}

# ---------------------------------------------------------------------------
# UCL `no_teach` 块（JSON `no_teach` 与 UCL 重复的技能已合并，仅保留 UCL 详细描述）。
# Keyed by UCL character ID. Each: (武功, 说明)
# ---------------------------------------------------------------------------
UCL_NO_TEACH = {
    "kunlun_weisiniang": [
        ("liangyi_shengong", "两仪神功需得掌门人亲自传授。（JSON no_teach 同项，已合并）"),
        ("zhengliangyi_jian", "正两仪剑法乃本门神功，需要掌门人亲自传授。（JSON no_teach 同项，已合并）"),
    ],
    "kunlun_xihuazi": [
        ("liangyi_shengong", "两仪神功需得掌门人亲自传授。（JSON no_teach 同项，已合并）"),
        ("zhengliangyi_jian", "正两仪剑法乃本门神功，需要掌门人亲自传授。（JSON no_teach 同项，已合并）"),
    ],
}

# JSON `no_teach` 数组中尚未被 UCL_NO_TEACH 覆盖的技能（纯字符串逐字拒绝）。
JSON_NO_TEACH_EXTRA = {
    "kunlun_banshuxian": [],
    "kunlun_hezudao": [],
    "kunlun_weisiniang": [],
    "kunlun_xihuazi": [],
}

# ---------------------------------------------------------------------------
# Hand-written recruitment narrative blocks (UCL `apprentice` authoritative).
# All: LPC `attempt_apprentice=null` → UCL `permit_recruit=true` 默认门控 + 各自门槛。
# Each: (gate_text_lines, note_line)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    'kunlun/banshuxian.c': (
        [
            '- LPC `banshuxian.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice { permit_recruit=true }` 默认门控。',
            '  UCL `apprentice` 块：`family = "昆仑派"`，`permit_recruit = true`，`gender = "女性"`，',
            '  `gender_deny = "我看见你们这些臭男人就烦，快给我滚开！"`，',
            '  `min_exp = 150000`，`min_skills = { kunlun_xinfa = 80 }`，',
            '  `betray_sect_deny` / `betray_times_deny` / `other_family_deny`（拒叛教与入他派）。',
            '  门神：仅收 女性，min_exp≥150000，kunlun_xinfa≥80，拒叛教/他派。',
        ],
        '> 班淑娴为昆仑派第四代弟子（gen 4，女性，职业 null，title「昆仑派掌门夫人」，`create_family("昆仑派", 4, "掌门夫人")`，shen_type 未标注/中立，LPC/UCL 均位于 `kungfu/class/kunlun/`）。**收徒门控**：仅收 女性，江湖经验≥150000，本门内功昆仑心法≥80，拒收叛教/入他派者。UCL `teach` 块 21 项武功（全部 gongxian=0）；`no_teach` 无；通过 `inquiry` 授予 2 项绝招（损筋诀/无声无色）及 7 项纯文本问询（含「域外梵音」等 5 项指向夫君）。',
    ),
    'kunlun/hezudao.c': (
        [
            '- LPC `hezudao.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice { permit_recruit=true }` 默认门控。',
            '  UCL `apprentice` 块：`family = "昆仑派"`，`permit_recruit = true`，',
            '  `min_shen = 10000`（正派门控），`min_exp = 400000`，`hard_min_int = 38`，',
            '  `min_skills = { liangyi_shengong = 100, zhengliangyi_jian = 100 }`（两项需同时达标），',
            '  `betray_sect_deny` / `betray_times_deny` / `other_family_deny`（拒叛教与入他派）。',
            '  门神：正派 shen≥10000，min_exp≥400000，int≥38，两仪神功≥100 且 正两仪剑法≥100，拒叛教/他派。',
        ],
        '> 何足道为昆仑派开山祖师（gen 1，男性，shen_type=1 正派，职业 null，绰号「昆仑三圣」，title「昆仑派开山祖师」，`create_family("昆仑派", 1, "祖师")`，LPC/UCL 均位于 `kungfu/class/kunlun/`）。**收徒门控**：正派 侠义值≥10000，江湖经验≥400000，悟性≥38，两仪神功≥100 且 正两仪剑法≥100，拒收叛教/入他派者。UCL `teach` 块 29 项武功（全部 gongxian=0）；`no_teach` 无；通过 `inquiry` 授予 4 项绝招（乾坤劲/日月乾坤/逆转乾坤/日入空山）+ 1 项物品授予（两极剑）及 2 项纯文本问询。',
    ),
    'kunlun/weisiniang.c': (
        [
            '- LPC `weisiniang.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice { permit_recruit=true }` 默认门控。',
            '  UCL `apprentice` 块：`family = "昆仑派"`，`permit_recruit = true`，`gender = "女性"`，',
            '  `gender_deny = "师傅不准我收男弟子，你去找我师兄去吧。"`，',
            '  `min_exp = 10000`，`min_skills = { kunlun_xinfa = 30 }`，',
            '  `betray_sect_deny` / `betray_times_deny` / `other_family_deny`（拒叛教与入他派）。',
            '  门神：仅收 女性，min_exp≥10000，kunlun_xinfa≥30，拒叛教/他派。',
        ],
        '> 卫四娘为昆仑派第五代弟子（gen 5，女性，职业 null，绰号「闪电娘娘」，title「弟子」，`create_family("昆仑派", 5, "弟子")`，shen_type 未标注，LPC/UCL 均位于 `kungfu/class/kunlun/`）。**收徒门控**：仅收 女性，江湖经验≥10000，本门内功昆仑心法≥30，拒收叛教/入他派者。UCL `teach` 块 17 项武功（全部 gongxian=0）；`no_teach` 屏蔽 两仪神功/正两仪剑法（均由掌门人亲传，字符串逐字拒绝）；无 `inquiry` 绝招授予。',
    ),
    'kunlun/xihuazi.c': (
        [
            '- LPC `xihuazi.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice { permit_recruit=true }` 默认门控。',
            '  UCL `apprentice` 块：`family = "昆仑派"`，`permit_recruit = true`，`gender = "男性"`，',
            '  `gender_deny = "师傅不准我收女弟子，你去找我几个师妹吧。"`，',
            '  `min_exp = 10000`，`min_skills = { kunlun_xinfa = 30 }`，',
            '  `betray_sect_deny` / `betray_times_deny` / `other_family_deny`（拒叛教与入他派）。',
            '  门神：仅收 男性，min_exp≥10000，kunlun_xinfa≥30，拒叛教/他派。',
        ],
        '> 西华子为昆仑派第五代弟子（gen 5，男性，职业 null，title「弟子」，`create_family("昆仑派", 5, "弟子")`，shen_type 未标注，LPC/UCL 均位于 `kungfu/class/kunlun/`，**继承 F_GUARDER**（守前厅，拒擅闯/背负他人，`meta.guarder` 由 loader 转换）。**收徒门控**：仅收 男性，江湖经验≥10000，本门内功昆仑心法≥30，拒收叛教/入他派者。UCL `teach` 块 17 项武功（全部 gongxian=0）；`no_teach` 屏蔽 两仪神功/正两仪剑法（均由掌门人亲传，字符串逐字拒绝）；无 `inquiry` 绝招授予。',
    ),
}

# ---------------------------------------------------------------------------
# Per-NPC inquiry topic descriptions (from UCL `inquiries` + JSON `inquiry_topics`).
# Keyed by LPC file. Each value: list of (topic_name, description).
# teach_pfm 为 []，accept_ask_body 为 null 于全部 4 位。
# ---------------------------------------------------------------------------
INQUIRY_ENTRIES = {
    "kunlun/banshuxian.c": [
        ("损筋诀", '→ UCL `inquiries` `sect_master_grant` 授予 `sanyin-shou/sun`（招式 hand），`gate_order = "lpc_kunlun"`，`family = "昆仑派"`，`min_gongxian = 400`，`cost_gongxian = 400`，`min_levels force = 200 / sanyin_shou = 140`，`level_order = ["force", "sanyin-shou"]`，`improve_skills = [hand, sanyin-shou, martial-cognize]`。LPC `ask_skill1`：昆仑派门徒、gongxian≥400、force≥200、sanyin-shou≥140 → 绝招授予，学会「损筋诀」。'),
        ("无声无色", '→ UCL `inquiries` `sect_master_grant` 授予 `zhengliangyi-jian/wu`（招式 sword），`gate_order = "lpc_kunlun"`，`family = "昆仑派"`，`min_gongxian = 1200`，`cost_gongxian = 1200`，`min_levels force = 220 / dodge = 220 / dex = 45 / zhengliangyi_jian = 160`，`level_order = ["force", "dodge", "dex", "zhengliangyi-jian"]`，`improve_skills = [sword, zhengliangyi-jian, martial-cognize]`。LPC `ask_skill2`：昆仑派门徒、gongxian≥1200、force≥220、dodge≥220、dex≥45、zhengliangyi-jian≥160 → 绝招授予，学会「无声无色」。'),
        ("域外梵音", '→ 纯文本回答："这招你找我丈夫学去，别来烦我。"（班淑娴将三阴手绝技让给夫君贺兰铁心/何足道等掌门人亲授）。'),
        ("流星电闪", '→ 纯文本回答："这招你找我丈夫学去，别来烦我。"'),
        ("玉碎昆冈", '→ 纯文本回答："这招你找我丈夫学去，别来烦我。"'),
        ("石破天惊", '→ 纯文本回答："这招你找我丈夫学去，别来烦我。"'),
        ("迅雷一击", '→ 纯文本回答："这招你找我丈夫学去，别来烦我。"'),
        ("绝技", '→ 纯文本回答："你要问什么绝技？"'),
        ("绝招", '→ 纯文本回答："你要问什么绝招？"'),
    ],
    "kunlun/hezudao.c": [
        ("乾坤劲", '→ UCL `inquiries` `sect_master_grant` 授予 `qiankun-jian/qian`（招式 sword），`gate_order = "lpc_kunlun"`，`family = "昆仑派"`，`min_gongxian = 300`，`cost_gongxian = 300`，`min_levels force = 150 / qiankun_jian = 100`，`level_order = ["force", "qiankun-jian"]`，`improve_skills = [sword, qiankun-jian, martial-cognize]`。LPC `ask_skill1`：昆仑派门徒、gongxian≥300、force≥150、qiankun-jian≥100 → 绝招授予，学会「乾坤劲」。'),
        ("日月乾坤", '→ UCL `inquiries` `sect_master_grant` 授予 `qiankun-jian/riyue`（招式 sword），`gate_order = "lpc_kunlun"`，`family = "昆仑派"`，`min_gongxian = 1500`，`cost_gongxian = 1500`，`min_levels force = 220 / qiankun_jian = 150`，`level_order = ["force", "qiankun-jian"]`，`improve_skills = [sword, qiankun-jian, martial-cognize]`。LPC `ask_skill2`：昆仑派门徒、gongxian≥1500、force≥220、qiankun-jian≥150 → 绝招授予，学会「日月乾坤」。'),
        ("逆转乾坤", '→ UCL `inquiries` `sect_master_grant` 授予 `qiankun-jian/ni`（招式 sword），`gate_order = "lpc_kunlun"`，`family = "昆仑派"`，`requires_perform = "qiankun-jian/qian"`（须先通晓乾坤劲），`min_gongxian = 1800`，`cost_gongxian = 1800`，`min_levels force = 300 / qiankun_jian = 180`，`level_order = ["force", "qiankun-jian"]`，`improve_skills = [force, liangyi-shengong, sword, qiankun-jian, martial-cognize]`。LPC `ask_skill3`：昆仑派门徒、已会乾坤劲、gongxian≥1800、force≥300、qiankun-jian≥180 → 绝招授予，学会「逆转乾坤」。'),
        ("日入空山", '→ UCL `inquiries` `sect_master_grant` 授予 `kunlun-zhang/kong`（招式 strike），`gate_order = "lpc_kunlun"`，`family = "昆仑派"`，`min_gongxian = 600`，`cost_gongxian = 600`，`min_levels force = 150 / kunlun_zhang = 120`，`level_order = ["force", "kunlun-zhang"]`，`improve_skills = [strike, kunlun-zhang, martial-cognize]`。LPC `ask_skill4`：昆仑派门徒、gongxian≥600、force≥150、kunlun-zhang≥120 → 绝招授予，学会「日入空山」。'),
        ("两极剑", '→ UCL `inquiries` `npc_item_grant` 授予物品 `clone_lib:liangjijian`（两极剑），`count = liangji_count`（reset 1 条），`family = "昆仑派"`，`master_id = true`（仅弟子），`min_skill_levels = { qiankun_jian = 150 }`，`min_skill_levels_or = { tanqin_jifa = 120, chess = 120 }`（琴或棋≥120 亦可），`success = "既然这样，我这柄两极剑你就暂时拿去用吧。"`，`no_item = "你来晚了，我的两极剑现在并不在我手中。"`。LPC `accept_object`：非两极剑拒收（"你给我这种东西干什么？"）。'),
        ("绝技", '→ 纯文本回答："你要问什么绝技？"'),
        ("绝招", '→ 纯文本回答："你要问什么绝招？"'),
    ],
    "kunlun/weisiniang.c": [],
    "kunlun/xihuazi.c": [],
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
    """JSON no_teach 与 UCL no_teach 已合并（UCL 详细描述优先），避免重复。"""
    json_skills = set(e["no_teach"])
    ucl = UCL_NO_TEACH.get(ucl_id, [])
    ucl_skill_names = {sk for sk, _ in ucl}
    out = []
    for sk, desc in ucl:
        out.append(f'- `{sk}` — {desc}')
    for sk in JSON_NO_TEACH_EXTRA.get(ucl_id, []):
        if sk not in ucl_skill_names:
            out.append(f'- `{sk}` — UCL `no_teach` / JSON `no_teach` 字符串逐字拒绝。')
    if not json_skills and not ucl:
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
    e = kunlun[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]
    short_name = display_name.split(' (')[0]

    lines.append(f"### {sec_num} 昆仑派 (Kunlun Sect) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{short_name}")
    lines.append("**位置**：昆仑山（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/kunlun/`）")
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
    lines.append("- `teach_pfm` 为 []，`accept_ask_body` 为 null。")
    lines.append("")
    for line in inquiry_lines(fname):
        lines.append(line)
    lines.append("---")
    lines.append("")

OUT.write_text(annotate_markdown("\n".join(lines)), encoding="utf-8")
print(f"Wrote {OUT} ({len(lines)} lines)")
