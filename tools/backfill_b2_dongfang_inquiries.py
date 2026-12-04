"""Idempotent B2 backfill: replace 东方不败's six unimplemented inquiries.

LPC source: C:/files/git/mud/kungfu/class/riyue/dongfang/dongfang.c
  - ask_kuihua()  -> dedicated `dongfang_kuihua` staged teaching chain
  - ask_skill1..5 -> `sect_master_grant` with no family/gongxian/shen gates

Run from the repository root. Writes LF-only UCL like every other backfill tool.
"""

from __future__ import annotations

from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TARGET = ROOT / "data/world/heimuya.ucl"

COMMON = """      kind = "sect_master_grant"
      hostile_gender = "无性"
      gender_bypass_skill = "guimai"
      hostile_emote = "哼了一声"
      perform_id = "{perform}"
      skill = "kuihua-mogong"
      min_levels = {{ kuihua_mogong = {level} }}
      no_family_check = true
      maxed = "{maxed}"
      skill_deny = "你葵花魔功还不够娴熟，还不快下去多加练习。"
      level_deny = "你葵花魔功还不够娴熟，还不快下去多加练习。"
      improve_skills = [{improve}]
      no_default_msg = true
      private_msg = "{private}"
      npc_say = "{say}"
      learned = "{learned}"
"""

GRANTS = {
    "无声无息": COMMON.format(
        perform="kuihua-mogong/sheng",
        level=200,
        maxed="我不是已经传了你这招吗？怎么又来问我！",
        improve='"dodge", "kuihua-mogong", "martial-cognize"',
        private="{HIR}{nl}东方不败身子忽进忽退，身形诡秘异常，在你身边飘忽不定，不久又回到了原地。{NOR}{nl}",
        say="看清楚了？！",
        learned="你学会了「无声无息」。",
    ),
    "无穷无尽": COMMON.format(
        perform="kuihua-mogong/qiong",
        level=250,
        maxed="我不是已经传了你这招吗？怎么又来问我！",
        improve='"force", "kuihua-mogong", "martial-cognize"',
        private="{HIR}{nl}东方不败尖啸一声，猛然进步欺前，一招竟直袭向虚空，速度之快，令人称奇。{NOR}{nl}",
        say="看清楚了？！{nl}这招精要在于快、准、狠，对于实战经验较低的人可能会一招使其毙命！{nl}你下去一定要勤加练习。",
        learned="你学会了「无穷无尽」。",
    ),
    "无边无际": COMMON.format(
        perform="pixie-jian/po",
        level=260,
        maxed="下去好好练习吧，没事别来烦我！",
        improve='"force", "kuihua-mogong", "martial-cognize"',
        private="{HIR}{nl}东方不败一声尖啸，身体猛然旋转不定，霎那间似乎有千万根银针，齐齐卷向虚空 ……{NOR}{nl}",
        say="这招威力巨大，能伤对方丹元，使其短期内不能施展任何外功！{nl}你下去一定要勤加练习。",
        learned="你学会了「无边无际」。",
    ),
    "无法无天": COMMON.format(
        perform="kuihua-mogong/tian",
        level=220,
        maxed="我不是已经传了你这招吗？怎么又来问我！",
        improve='"force", "kuihua-mogong", "martial-cognize"',
        private="{HIR}{nl}东方不败默运葵花魔功，身形变得奇快无比，接连从不同的方位向虚空攻出数招！{NOR}{nl}",
        say="看好了！{nl}这招以快取胜，以快制敌。{nl}你下去一定要勤加练习。",
        learned="你学会了「无法无天」。",
    ),
    "无双无对": COMMON.format(
        perform="kuihua-mogong/ws",
        level=400,
        maxed="我不是已经传了你这招吗？怎么又来问我！",
        improve='"force", "kuihua-mogong", "martial-cognize"',
        private="{HIR}{nl}东方不败尖啸一声，猛然进步欺前，竟然转眼间耍了九十九招，速度之快，着实令人佩服！{NOR}{nl}",
        say="看清楚了？！{nl}这招精要在于连贯以及狠，最重要的就是杀人于无形之中！{nl}我教给你的是前半招，后半招需要你自己去体悟。{nl}你下去一定要勤加练习。",
        learned="你学会了「无双无对」之「无双」式！",
    ),
}

KUIHUA = """      kind = "dongfang_kuihua"
      hostile_gender = "无性"
      gender_bypass_skill = "guimai"
      hostile_emote = "哼了一声"
      already_emote = "摇了摇头"
      start_emotes = ["nod", "heihei"]
      npc_say = "好吧，我就传你葵花魔功，你可小心了！"
      private_msg_intro = "{HIG}{nl}东方不败猛然尖啸一声，声音激荡刺耳，令人心驰神摇。你觉得胸口一震，一口鲜血喷出。{NOR}{nl}{HIC}然而你却无法捕捉到东方不败的动向！{NOR}{nl}"
      deny_practice = "下去好好练习，别来烦我！"
      deny_low_skill = "滚开！就凭你也配问这个？！"
"""

# 问询键 -> (原始占位行, 新配置块)
REPLACEMENTS: dict[str, tuple[str, str]] = {
    "葵花魔功": (
        '    { key = "葵花魔功" value = " inquire about kuihua (unimplemented)" }\n',
        '    { key = "葵花魔功" value = {\n' + KUIHUA + '    }\n    }\n',
    ),
    **{
        key: (
            f'    {{ key = "{key}" value = " inquire about skill{n} (unimplemented)" }},\n',
            f'    {{ key = "{key}" value = {{\n' + value + '    }\n    },\n',
        )
        for (key, value), n in zip(
            GRANTS.items(), [1, 2, 3, 4, 5]
        )
    },
}


def main() -> None:
    text = TARGET.read_text(encoding="utf-8")
    changed = 0

    for key, (old, new) in REPLACEMENTS.items():
        if old in text:
            text = text.replace(old, new, 1)
            changed += 1
        elif new in text:
            print(f"skip (already backfilled): {key}")
        else:
            raise SystemExit(f"placeholder not found for inquiry: {key}")

    with TARGET.open("w", encoding="utf-8", newline="\n") as handle:
        handle.write(text)

    print(f"backfilled {changed} inquiries in {TARGET.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
