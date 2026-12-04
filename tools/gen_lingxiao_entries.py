#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task #1612: render 凌霄城 10 undocumented F_MASTER NPCs into doc-ready markdown (### 2.161-2.170).

全部 10 位凌霄城 F_MASTER `attempt_apprentice=null`（LPC 无自定义收徒逻辑），UCL `apprentice { deny_all = true, deny_msg = "对不起，我雪山剑派不对外收徒。" }`，**全部不收徒**。全部 `shen_type = 1` (正派)，全部 `teach_skills` gongxian = 0，全部 `teach_pfm = []`，`accept_ask_body = null`。

1) 白自在 (lingxiao/baizizai.c, lingxiao_baizizai, gen 5, 男性, shen_type=1 正派, 绰号「威德先生」, create_family("凌霄城", 5, "掌门"), 城主/掌门)
   - UCL apprentice: deny_all = true（不收任何徒弟）。
   - teach_skills: 19 项（force 300 → martial_cognize 250，shangqing_jian 280，gongxian=0）。
   - no_teach: UCL { shangqing_jian = "上清剑法不外传……玄素庄庄主石清与我交好，他可传你此剑法。" }。
   - inquiries: 3 × sect_master_grant 绝招（三连环/lingxiao-quan/san、剑气封喉/xueshan-jian/feng、神倒鬼跌三连环/lingxiao-quan/san）+ 2 × 纯文本（雪花六出/风回雪舞 →「这招你让吾儿教你便成」）。

2) 耿万钟 (lingxiao/gengwanzhong.c, lingxiao_gengwanzhong, gen 6, 男性, 弟子)
   - deny_all 不收徒。teach_skills: 14 项（force 100 → martial_cognize 80，sword/hanmei_jian 120，gongxian=0）。无 no_teach, 无 inquiries。

3) 花万紫 (lingxiao/huawanzi.c, lingxiao_huawanzi, gen 6, 女性, 弟子, 绰号「寒梅女侠」)
   - deny_all 不收徒。teach_skills: 14 项（cuff/lingxiao_quan/strike/piaoxu_zhang 80, sword/hanmei_jian 140, 其余 100, gongxian=0）。无 no_teach, 无 inquiries。

4) 呼延万善 (lingxiao/huyanwanshan.c, lingxiao_huyanwanshan, gen 6, 男性, 弟子)
   - deny_all 不收徒。teach_skills: 14 项（force→martial_cognize 120/120/100/80, yunhe_jian 120, gongxian=0）。无 no_teach, 无 inquiries。

5) 柯万钧 (lingxiao/kewanjun.c, lingxiao_kewanjun, gen 6, 男性, 弟子)
   - deny_all 不收徒。teach_skills: 14 项（force→martial_cognize 100/100/100/80, sword/yunhe_jian 120, gongxian=0）。无 no_teach, 无 inquiries。

6) 陆万通 (lingxiao/luwantong.c, lingxiao_luwantong, gen 6, 男性, 弟子)
   - deny_all 不收徒（LPC 注释: attempt_apprentice → permit_recruit 恒 0 (lingxiao.h)）。继承 F_GUARDER（守凌霄殿，拒擅闯/背负他人），coagents 呼唤白万剑 (startroom=lingxiao:qihan)。teach_skills: 14 项（同柯万钧，gongxian=0）。无 no_teach, 无 inquiries。

7) 史婆婆 (lingxiao/shipopo.c, lingxiao_shipopo, gen 5, 女性, shen_type=1 正派, 掌门夫人, 白自在之妻)
   - deny_all 不收徒。teach_skills: 18 项（force 220 → martial_cognize 180, blade/jinwu_daofa 240, gongxian=0）。无 no_teach。
   - inquiries: 1 × sect_master_grant 绝招（赤焰暴长/jinwu-daofa/chi，min_gongxian=800, force=150/jinwu_daofa=120）。

8) 王万仞 (lingxiao/wangwanren.c, lingxiao_wangwanren, gen 6, 男性, 弟子)
   - deny_all 不收徒（守卫，好酒贪杯被罚守卫）。teach_skills: 14 项（同耿万钟，gongxian=0）。无 no_teach, 无 inquiries。

9) 闻万夫 (lingxiao/wenwanfu.c, lingxiao_wenwanfu, gen 6, 男性, 弟子)
   - deny_all 不收徒（LPC 注释: attempt_apprentice → permit_recruit 恒 0）。meta.rescue（救助 lingxiao dizi）。teach_skills: 14 项（同柯万钧，gongxian=0）。无 no_teach, 无 inquiries。

10) 张万风 (lingxiao/zhangwanfeng.c, lingxiao_zhangwanfeng, gen 6, 男性, 弟子)
   - deny_all 不收徒（正在喝酒）。teach_skills: 14 项（同柯万钧，gongxian=0）。无 no_teach, 无 inquiries。

Tables for `set_skill` (自身武功) are emitted directly from tools/master_skills_raw.json.
`teach_skills` sourced from `data/world/clone_lib.ucl` `teach` 块 (verified against UCL reads).
All `inquiry` entries sourced from `data/world/clone_lib.ucl` `inquiries` 块 + JSON `inquiry_topics`.
"""

import json
from pathlib import Path
from skill_name_zh import annotate_markdown

RAW = json.load(open("tools/master_skills_raw.json", encoding="utf-8"))
lingxiao = {e["file"]: e for e in RAW if e["family"] == "凌霄城" and e["file"].startswith("lingxiao/")}
assert len(lingxiao) == 10, len(lingxiao)

FILE_ORDER = [
    "lingxiao/baizizai.c",
    "lingxiao/gengwanzhong.c",
    "lingxiao/huawanzi.c",
    "lingxiao/huyanwanshan.c",
    "lingxiao/kewanjun.c",
    "lingxiao/luwantong.c",
    "lingxiao/shipopo.c",
    "lingxiao/wangwanren.c",
    "lingxiao/wenwanfu.c",
    "lingxiao/zhangwanfeng.c",
]
for f in FILE_ORDER:
    assert f in lingxiao, f

OUT = Path("tools/lingxiao_entries_generated.md")

# ---------------------------------------------------------------------------
# UCL `teach.teach_skills` (verified against clone_lib.ucl reads). gongxian=0 for all.
# Keyed by UCL character ID. Each: (武功, 可教上限, 消费贡献度)
# ---------------------------------------------------------------------------
COMMON_DISCIPLE = [
    ("force", 100, 0), ("xueshan_neigong", 100, 0), ("dodge", 100, 0),
    ("taxue_wuhen", 100, 0), ("cuff", 100, 0), ("lingxiao_quan", 100, 0),
    ("strike", 100, 0), ("piaoxu_zhang", 100, 0), ("sword", 120, 0),
    ("parry", 100, 0), ("literate", 100, 0), ("martial_cognize", 80, 0),
]
# 花万紫：cuff/lingxiao_quan/strike/piaoxu_zhang=80, sword/hanmei_jian=140
HUAWANZI = [
    ("force", 100, 0), ("xueshan_neigong", 100, 0), ("dodge", 100, 0),
    ("taxue_wuhen", 100, 0), ("cuff", 80, 0), ("lingxiao_quan", 80, 0),
    ("strike", 80, 0), ("piaoxu_zhang", 80, 0), ("sword", 140, 0),
    ("hanmei_jian", 140, 0), ("parry", 100, 0), ("literate", 100, 0),
    ("martial_cognize", 80, 0),
]
# 呼延万善：全部 120 除 literate=100, martial_cognize=80, 加 yunhe_jian=120
HUYANWANSHAN = [
    ("force", 120, 0), ("xueshan_neigong", 120, 0), ("dodge", 120, 0),
    ("taxue_wuhen", 120, 0), ("cuff", 120, 0), ("lingxiao_quan", 120, 0),
    ("strike", 120, 0), ("piaoxu_zhang", 120, 0), ("sword", 120, 0),
    ("yunhe_jian", 120, 0), ("parry", 120, 0), ("literate", 100, 0),
    ("martial_cognize", 80, 0),
]
# 白自在：19 项
BAIZIZAI = [
    ("force", 300, 0), ("xueshan_neigong", 280, 0), ("wuwang_shengong", 300, 0),
    ("dodge", 260, 0), ("taxue_wuhen", 260, 0), ("cuff", 260, 0),
    ("lingxiao_quan", 260, 0), ("strike", 260, 0), ("piaoxu_zhang", 260, 0),
    ("sword", 280, 0), ("hanmei_jian", 280, 0), ("yunhe_jian", 280, 0),
    ("xueshan_jian", 280, 0), ("shangqing_jian", 280, 0), ("parry", 260, 0),
    ("literate", 250, 0), ("martial_cognize", 250, 0),
]
# 史婆婆：18 项
SHIPOPO = [
    ("force", 220, 0), ("xueshan_neigong", 220, 0), ("wuwang_shengong", 180, 0),
    ("dodge", 220, 0), ("taxue_wuhen", 220, 0), ("cuff", 220, 0),
    ("lingxiao_quan", 220, 0), ("strike", 220, 0), ("piaoxu_zhang", 220, 0),
    ("sword", 200, 0), ("hanmei_jian", 200, 0), ("yunhe_jian", 200, 0),
    ("xueshan_jian", 200, 0), ("blade", 240, 0), ("jinwu_daofa", 240, 0),
    ("parry", 200, 0), ("literate", 200, 0), ("martial_cognize", 180, 0),
]

TEACH_SKILLS = {
    "lingxiao_baizizai": BAIZIZAI,
    "lingxiao_gengwanzhong": COMMON_DISCIPLE + [("hanmei_jian", 120, 0)],
    "lingxiao_huawanzi": HUAWANZI,
    "lingxiao_huyanwanshan": HUYANWANSHAN,
    "lingxiao_kewanjun": COMMON_DISCIPLE + [("yunhe_jian", 120, 0)],
    "lingxiao_luwantong": COMMON_DISCIPLE + [("yunhe_jian", 120, 0)],
    "lingxiao_shipopo": SHIPOPO,
    "lingxiao_wangwanren": COMMON_DISCIPLE + [("hanmei_jian", 120, 0)],
    "lingxiao_wenwanfu": COMMON_DISCIPLE + [("yunhe_jian", 120, 0)],
    "lingxiao_zhangwanfeng": COMMON_DISCIPLE + [("yunhe_jian", 120, 0)],
}

# UCL character IDs
UCL_ID = {
    "lingxiao/baizizai.c": "lingxiao_baizizai",
    "lingxiao/gengwanzhong.c": "lingxiao_gengwanzhong",
    "lingxiao/huawanzi.c": "lingxiao_huawanzi",
    "lingxiao/huyanwanshan.c": "lingxiao_huyanwanshan",
    "lingxiao/kewanjun.c": "lingxiao_kewanjun",
    "lingxiao/luwantong.c": "lingxiao_luwantong",
    "lingxiao/shipopo.c": "lingxiao_shipopo",
    "lingxiao/wangwanren.c": "lingxiao_wangwanren",
    "lingxiao/wenwanfu.c": "lingxiao_wenwanfu",
    "lingxiao/zhangwanfeng.c": "lingxiao_zhangwanfeng",
}

SECTION_TITLES = {
    "lingxiao/baizizai.c":     ("2.161", "白自在 (Bai Zizai)"),
    "lingxiao/gengwanzhong.c": ("2.162", "耿万钟 (Geng Wanzhong)"),
    "lingxiao/huawanzi.c":     ("2.163", "花万紫 (Hua Wanzi)"),
    "lingxiao/huyanwanshan.c": ("2.164", "呼延万善 (Huyan Wanshan)"),
    "lingxiao/kewanjun.c":      ("2.165", "柯万钧 (Ke Wanjun)"),
    "lingxiao/luwantong.c":    ("2.166", "陆万通 (Lu Wantong)"),
    "lingxiao/shipopo.c":      ("2.167", "史婆婆 (Shi Popo)"),
    "lingxiao/wangwanren.c":   ("2.168", "王万仞 (Wang Wanren)"),
    "lingxiao/wenwanfu.c":     ("2.169", "闻万夫 (Wen Wanfu)"),
    "lingxiao/zhangwanfeng.c": ("2.170", "张万风 (Zhang Wanfeng)"),
}

# ---------------------------------------------------------------------------
# UCL `no_teach` 块。Keyed by UCL character ID. Each: (武功, 说明)
# ---------------------------------------------------------------------------
UCL_NO_TEACH = {
    "lingxiao_baizizai": [
        ("shangqing_jian",
         "上清剑法乃是得上清观上代掌门天虚道长所授，并不外传。白自在又道：这剑法虽不及我雪山剑法精妙，但也颇具威力，玄素庄庄主石清与我交好，他可传你此剑法。"),
    ],
}

# ---------------------------------------------------------------------------
# Hand-written recruitment narrative blocks (UCL `apprentice` authoritative).
# All: LPC `attempt_apprentice=null` → UCL `apprentice { deny_all = true }` 不收徒。
# Each: (gate_text_lines, note_line)
# ---------------------------------------------------------------------------
RECRUIT_NARRATIVE = {
    'lingxiao/baizizai.c': (
        [
            '- LPC `baizizai.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice` 默认门控。',
            '  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我雪山剑派不对外收徒。"` —— 无条件回绝所有玩家拜师，无 min_exp/min_skills/shen/gender 数值门控。',
            '  门神：`deny_all` 无条件拒绝，白自在不收任何徒弟。',
        ],
        '> 白自在为凌霄城城主、雪山剑派掌门（gen 5，男性，shen_type=1 正派，绰号「威德先生」，title「掌门」，`create_family("凌霄城", 5, "掌门")`，LPC/UCL 均位于 `kungfu/class/lingxiao/`）。**不收徒**（UCL `apprentice { deny_all = true }`）。UCL 有 `teach` 块（19 项武功，gongxian=0），但受门控不生效；`no_teach` 屏蔽 上清剑法（shangqing_jian，不外传，由石清亲传）；通过 `inquiry` 授予 3 项绝招（三连环/剑气封喉/神倒鬼跌三连环）及 2 项纯文本问询（雪花六出/风回雪舞，均指向其子教学）。',
    ),
    'lingxiao/gengwanzhong.c': (
        [
            '- LPC `gengwanzhong.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice` 默认门控。',
            '  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我雪山剑派不对外收徒。"` —— 无条件回绝所有玩家拜师。',
            '  门神：`deny_all` 无条件拒绝，耿万钟不收任何徒弟。',
        ],
        '> 耿万钟为凌霄城六代弟子（gen 6，男性，shen_type=1 正派，title「弟子」，`create_family("凌霄城", 6, "弟子")`，LPC/UCL 均位于 `kungfu/class/lingxiao/`）。**不收徒**（UCL `apprentice { deny_all = true }`）。UCL 有 `teach` 块（14 项武功，gongxian=0），但受门控不生效；无 `no_teach`，无 `inquiry` 绝招授予。',
    ),
    'lingxiao/huawanzi.c': (
        [
            '- LPC `huawanzi.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice` 默认门控。',
            '  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我雪山剑派不对外收徒。"` —— 无条件回绝所有玩家拜师。',
            '  门神：`deny_all` 无条件拒绝，花万紫不收任何徒弟。',
        ],
        '> 花万紫为凌霄城六代弟子（gen 6，女性，shen_type=1 正派，绰号「寒梅女侠」，title「弟子」，`create_family("凌霄城", 6, "弟子")`，LPC/UCL 均位于 `kungfu/class/lingxiao/`）。**不收徒**（UCL `apprentice { deny_all = true }`）。UCL 有 `teach` 块（14 项武功，gongxian=0），但受门控不生效；无 `no_teach`，无 `inquiry` 绝招授予。',
    ),
    'lingxiao/huyanwanshan.c': (
        [
            '- LPC `huyanwanshan.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice` 默认门控。',
            '  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我雪山剑派不对外收徒。"` —— 无条件回绝所有玩家拜师。',
            '  门神：`deny_all` 无条件拒绝，呼延万善不收任何徒弟。',
        ],
        '> 呼延万善为凌霄城六代弟子（gen 6，男性，shen_type=1 正派，title「弟子」，`create_family("凌霄城", 6, "弟子")`，LPC/UCL 均位于 `kungfu/class/lingxiao/`）。**不收徒**（UCL `apprentice { deny_all = true }`）。UCL 有 `teach` 块（14 项武功，gongxian=0），但受门控不生效；无 `no_teach`，无 `inquiry` 绝招授予。',
    ),
    'lingxiao/kewanjun.c': (
        [
            '- LPC `kewanjun.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice` 默认门控。',
            '  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我雪山剑派不对外收徒。"` —— 无条件回绝所有玩家拜师。',
            '  门神：`deny_all` 无条件拒绝，柯万钧不收任何徒弟。',
        ],
        '> 柯万钧为凌霄城六代弟子（gen 6，男性，shen_type=1 正派，title「弟子」，`create_family("凌霄城", 6, "弟子")`，LPC/UCL 均位于 `kungfu/class/lingxiao/`）。**不收徒**（UCL `apprentice { deny_all = true }`）。UCL 有 `teach` 块（14 项武功，gongxian=0），但受门控不生效；无 `no_teach`，无 `inquiry` 绝招授予。',
    ),
    'lingxiao/luwantong.c': (
        [
            '- LPC `luwantong.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice` 默认门控；LPC 注释：`attempt_apprentice → permit_recruit 恒 0（lingxiao.h）` → 不收徒。',
            '  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我雪山剑派不对外收徒。"` —— 无条件回绝所有玩家拜师。',
            '  门神：`deny_all` 无条件拒绝，陆万通不收任何徒弟。',
        ],
        '> 陆万通为凌霄城六代弟子（gen 6，男性，shen_type=1 正派，title「弟子」，`create_family("凌霄城", 6, "弟子")`，LPC/UCL 均位于 `kungfu/class/lingxiao/`，**继承 F_GUARDER**（守凌霄殿，拒擅闯/背负他人，`meta.guarder` 由 loader 转换），`meta.coagents` 被击杀时呼唤白万剑（startroom=lingxiao:qihan）。**不收徒**（UCL `apprentice { deny_all = true }`，LPC permit_recruit 恒 0）。UCL 有 `teach` 块（14 项武功，gongxian=0），但受门控不生效；无 `no_teach`，无 `inquiry` 绝招授予。',
    ),
    'lingxiao/shipopo.c': (
        [
            '- LPC `shipopo.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice` 默认门控。',
            '  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我雪山剑派不对外收徒。"` —— 无条件回绝所有玩家拜师。',
            '  门神：`deny_all` 无条件拒绝，史婆婆不收任何徒弟。',
        ],
        '> 史婆婆为凌霄城掌门夫人（gen 5，女性，shen_type=1 正派，title「掌门夫人」，`create_family("凌霄城", 5, "掌门夫人")`，白自在之妻，LPC/UCL 均位于 `kungfu/class/lingxiao/`。（注：UCL `title` 字段为「金乌派开山祖师」，与 LPC/JSON `create_family.title="掌门夫人"` 不一致，文档以 LPC/JSON 为准。）**不收徒**（UCL `apprentice { deny_all = true }`）。UCL 有 `teach` 块（18 项武功，gongxian=0），但受门控不生效；无 `no_teach`；通过 `inquiry` 授予 1 项绝招（赤焰暴长）。',
    ),
    'lingxiao/wangwanren.c': (
        [
            '- LPC `wangwanren.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice` 默认门控。',
            '  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我雪山剑派不对外收徒。"` —— 无条件回绝所有玩家拜师。',
            '  门神：`deny_all` 无条件拒绝，王万仞不收任何徒弟。',
        ],
        '> 王万仞为凌霄城六代弟子（gen 6，男性，shen_type=1 正派，title「弟子」，`create_family("凌霄城", 6, "弟子")`，专门负责接送新入门弟子上山，因好酒贪杯被罚守卫，LPC/UCL 均位于 `kungfu/class/lingxiao/`）。**不收徒**（UCL `apprentice { deny_all = true }`）。UCL 有 `teach` 块（14 项武功，gongxian=0），但受门控不生效；无 `no_teach`，无 `inquiry` 绝招授予。',
    ),
    'lingxiao/wenwanfu.c': (
        [
            '- LPC `wenwanfu.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑）；LPC 注释：`attempt_apprentice → permit_recruit 恒 0（lingxiao.h）` → 不收徒。',
            '  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我雪山剑派不对外收徒。"` —— 无条件回绝所有玩家拜师。',
            '  门神：`deny_all` 无条件拒绝，闻万夫不收任何徒弟。',
        ],
        '> 闻万夫为凌霄城六代弟子（gen 6，男性，shen_type=1 正派，title「弟子」，`create_family("凌霄城", 6, "弟子")`，LPC/UCL 均位于 `kungfu/class/lingxiao/`，`meta.rescue`：遇敌时救助 lingxiao dizi 并联合作战。**不收徒**（UCL `apprentice { deny_all = true }`，LPC permit_recruit 恒 0）。UCL 有 `teach` 块（14 项武功，gongxian=0），但受门控不生效；无 `no_teach`，无 `inquiry` 绝招授予。',
    ),
    'lingxiao/zhangwanfeng.c': (
        [
            '- LPC `zhangwanfeng.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice` 默认门控。',
            '  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我雪山剑派不对外收徒。"` —— 无条件回绝所有玩家拜师。',
            '  门神：`deny_all` 无条件拒绝，张万风不收任何徒弟。',
        ],
        '> 张万风为凌霄城六代弟子（gen 6，男性，shen_type=1 正派，title「弟子」，`create_family("凌霄城", 6, "弟子")`，LPC/UCL 均位于 `kungfu/class/lingxiao/`）。**不收徒**（UCL `apprentice { deny_all = true }`）。UCL 有 `teach` 块（14 项武功，gongxian=0），但受门控不生效；无 `no_teach`，无 `inquiry` 绝招授予。',
    ),
}

# ---------------------------------------------------------------------------
# Per-NPC inquiry topic descriptions (from UCL `inquiries` + JSON `inquiry_topics`).
# Keyed by LPC file. Each value: list of (topic_name, description).
# teach_pfm 为 []，accept_ask_body 为 null 于全部 10 位。
# ---------------------------------------------------------------------------
INQUIRY_ENTRIES = {
    "lingxiao/baizizai.c": [
        ("三连环", '→ UCL `inquiries` `sect_master_grant` 授予 `lingxiao-quan/san`（招式 cuff），`gate_order = "lpc_kunlun"`，`family = "凌霄城"`，`min_gongxian = 1500`，`cost_gongxian = 1500`，`min_levels force = 250 / lingxiao_quan = 180`，`level_order = ["force", "lingxiao-quan"]`，`improve_skills = [cuff, lingxiao-quan, martial-cognize]`。LPC `ask_skill2`：凌霄城门徒、gongxian≥1500、force≥250、lingxiao-quan≥180 → 绝招授予，学会「神倒鬼跌三连环」。'),
        ("剑气封喉", '→ UCL `inquiries` `sect_master_grant` 授予 `xueshan-jian/feng`（招式 sword），`gate_order = "lpc_kunlun"`，`family = "凌霄城"`，`min_gongxian = 2000`，`cost_gongxian = 2000`，`min_levels force = 250 / xueshan_jian = 160`，`level_order = ["force", "xueshan-jian"]`，`improve_skills = [sword, xueshan-jian, martial-cognize]`。LPC `ask_skill1`：凌霄城门徒、gongxian≥2000、force≥250、xueshan-jian≥160 → 绝招授予，学会「剑气封喉」。'),
        ("神倒鬼跌三连环", '→ UCL `inquiries` `sect_master_grant` 授予 `lingxiao-quan/san`（招式 cuff），与「三连环」同一 perform_id，`min_gongxian = 1500`，`cost_gongxian = 1500`，`min_levels force = 250 / lingxiao_quan = 180`，`improve_skills = [cuff, lingxiao-quan, martial-cognize]`。LPC `ask_skill2`：凌霄城门徒、gongxian≥1500、force≥250、lingxiao-quan≥180 → 绝招授予，学会「神倒鬼跌三连环」。'),
        ("雪花六出", '→ 纯文本回答："这招你让吾儿教你便成，用不着来麻烦老夫。"（白自在将雪花六出让给其子张万风/白万剑等亲授）。'),
        ("风回雪舞", '→ 纯文本回答："这招你让吾儿教你便成，用不着来麻烦老夫。"'),
    ],
    "lingxiao/shipopo.c": [
        ("赤焰暴长", '→ UCL `inquiries` `sect_master_grant` 授予 `jinwu-daofa/chi`（招式 blade），`gate_order = "lpc_kunlun"`，`family = "凌霄城"`，`min_gongxian = 800`，`cost_gongxian = 800`，`min_levels force = 150 / jinwu_daofa = 120`，`level_order = ["force", "jinwu-daofa"]`，`improve_skills = [blade, jinwu-daofa, martial-cognize]`。LPC `ask_skill1`：凌霄城门徒、gongxian≥800、force≥150、jinwu-daofa≥120 → 绝招授予，学会「赤焰暴长」。'),
    ],
    "lingxiao/gengwanzhong.c": [],
    "lingxiao/huawanzi.c": [],
    "lingxiao/huyanwanshan.c": [],
    "lingxiao/kewanjun.c": [],
    "lingxiao/luwantong.c": [],
    "lingxiao/wangwanren.c": [],
    "lingxiao/wenwanfu.c": [],
    "lingxiao/zhangwanfeng.c": [],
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
    json_skills = set(e["no_teach"])
    ucl = UCL_NO_TEACH.get(ucl_id, [])
    ucl_skill_names = {sk for sk, _ in ucl}
    out = []
    for sk, desc in ucl:
        out.append(f'- `{sk}` — UCL `no_teach`：{desc}')
    for sk in sorted(json_skills):
        if sk not in ucl_skill_names:
            out.append(f'- `{sk}` — JSON `no_teach` 数组项，逐字拒绝。')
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
    e = lingxiao[fname]
    sec_num, display_name = SECTION_TITLES[fname]
    ucl_id = UCL_ID.get(fname)
    ucl_line = (
        f'`**数据文件**：`data/world/clone_lib.ucl` (characters "{ucl_id}")`'
        if ucl_id
        else "**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）"
    )
    gate_lines, note_line = RECRUIT_NARRATIVE[fname]
    short_name = display_name.split(' (')[0]

    lines.append(f"### {sec_num} 凌霄城 (Lingxiao City) — {display_name}")
    lines.append("")
    lines.append(f"**师父**：{short_name}")
    lines.append("**位置**：凌霄城/雪山剑派（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/lingxiao/`）")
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
