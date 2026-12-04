"""Task #1634/B2: replace Hu-family unimplemented inquiry placeholders.

Implements:
  - hu_huyizhi `百胜刀法` -> kind="family_reply" (LPC ask_me family branch)
  - hu_hufei `冷月宝刀` / `闯王军刀` / `胡家刀谱` -> give_item singletons
    with the same gate order and owner-traversal text as LPC hufei.c.
"""

from __future__ import annotations

from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TARGET = ROOT / "data/world/clone_lib.ucl"

REPLACEMENTS: dict[str, str] = {
    '{ key = "百胜刀法" value = " inquire about me (unimplemented)" },': """\
    { key = "百胜刀法" value = {
      kind = "family_reply"
      family = "关外胡家"
      msg_match = "干嘛？你师父没教你么？"
      msg_other = "这是在下擅长的本事，你要不要较量较量？"
    } },""",
    '{ key = "冷月宝刀" value = " inquire about baodao (unimplemented)" },': """\
    # LPC kungfu/class/hu/hufei.c:816-871 ask_baodao（单件 + 持有者遍历）
    { key = "冷月宝刀" value = {
      kind = "give_item"
      item = "clone_lib:lengyuedao"
      match = "lengyuedao"
      singleton = true
      owner_check = true
      plain_denies = true
      family = "关外胡家"
      vision_name = "胡斐"
      family_deny = "你是哪里来的？跑来跟我罗嗦什么！"
      master_id = true
      master_before_gates = true
      master_deny = "你又不是我的弟子，跟我罗嗦些什么？"
      min_shen = 10000
      min_shen_deny = "你不是我侠义中人，这宝刀我不能给你。"
      min_skill_levels = { hujia_daofa = 150 }
      min_skill_deny = "你还是先在我这里把胡家刀法练好再说吧。"
      owner_item_label = "冷月宝刀"
      owner_self_deny = "奶奶的，你这个浑人！俺的宝刀不是交给你了吗？"
      owner_lost_deny = "…嗯…冷月宝刀现在不在我手里。"
      owner_sect_deny = "冷月宝刀现在暂时是你兄弟{name}在用，你要用就去找他吧。"
      owner_outsider_deny = "俺的冷月宝刀现在落在了{name}手中，你去把它找回来吧！"
      npc_say_intro = "{CYN}{npc}大笑数声，道：好，我这柄宝刀你就拿去用吧。{nl}{NOR}"
      give_vision = "{CYN}{npc}拿出「冷月宝刀」给{name}。{nl}{NOR}"
      silent_success = true
    } },""",
    '{ key = "闯王军刀" value = " inquire about jundao (unimplemented)" },': """\
    # LPC kungfu/class/hu/hufei.c:873-928 ask_jundao（单件 + 持有者遍历）
    { key = "闯王军刀" value = {
      kind = "give_item"
      item = "clone_lib:jundao"
      match = "jundao"
      singleton = true
      owner_check = true
      plain_denies = true
      family = "关外胡家"
      vision_name = "胡斐"
      family_deny = "你是哪里来的？跑来跟我罗嗦什么！"
      master_id = true
      master_before_gates = true
      master_deny = "你又不是我的弟子，跟我罗嗦些什么？"
      min_shen = 10000
      min_shen_deny = "你不是我侠义中人，这军刀我不能给你。"
      min_skill_levels = { blade = 120 }
      min_skill_deny = "你连刀都不会使，怎么配用闯王军刀？"
      owner_item_label = "闯王军刀"
      owner_self_deny = "俺的那柄闯王军刀不就是你拿着在用吗？"
      owner_lost_deny = "…嗯…闯王军刀现在不在我手里。"
      owner_sect_deny = "闯王军刀现在暂时是你兄弟{name}在用，你要用就去找他吧。"
      owner_outsider_deny = "俺的闯王军刀现在落在了{name}手中，你去把它找回来吧！"
      npc_say_intro = "{CYN}{npc}点了点头，沉声道：你小子有出息，闯王军刀你就拿去用吧。{nl}{NOR}"
      give_vision = "{CYN}{npc}拿出「闯王军刀」给{name}。{nl}{NOR}"
      silent_success = true
    } },""",
    '{ key = "胡家刀谱" value = " inquire about daopu (unimplemented)" },': """\
    # LPC kungfu/class/hu/hufei.c:985-1038 ask_daopu（单件 + 持有者遍历）
    { key = "胡家刀谱" value = {
      kind = "give_item"
      item = "clone_lib:blade_book"
      match = "blade_book"
      singleton = true
      owner_check = true
      plain_denies = true
      family = "关外胡家"
      vision_name = "胡斐"
      family_deny = "你是哪里来的？跑来跟我罗嗦什么！"
      master_id = true
      master_before_gates = true
      master_deny = "你又不是我的弟子，跟我罗嗦些什么？"
      min_shen = 15000
      min_shen_deny = "你不是我侠义中人，这刀谱我不能给你。"
      min_combat_exp = 50000
      min_exp_deny = "你现在经验太浅，这本刀谱对你来说过于深奥了。"
      max_skill_levels = { blade = 179 }
      max_skill_deny = "你刀法的造诣已称得上是登峰造极了，刀谱还是留给后辈们读吧。"
      owner_item_label = "胡家刀谱"
      owner_self_deny = "我胡家的家刀谱经不就是你拿着在看吗？"
      owner_lost_deny = "…嗯…胡家刀谱现在不在我手里。"
      owner_sect_deny = "胡家刀谱现在暂时被你兄弟{name}取去看了，你要看就去找他吧。"
      owner_outsider_deny = "我们胡家的家传刀谱现在落在了{name}手中，你去把它夺回来吧！"
      npc_say_intro = "{CYN}{npc}点头道：这本胡家刀谱你就拿去看吧，有不懂之处可以来问我。{nl}{NOR}"
      give_vision = "{CYN}{npc}拿出「胡家刀谱」给{name}。{nl}{NOR}"
      silent_success = true
    } },""",
}


def main() -> None:
    text = TARGET.read_text(encoding="utf-8")
    changed = 0
    for old, new in REPLACEMENTS.items():
        count = text.count(old)
        if count == 0:
            print(f"already replaced: {old[:40]}")
            continue
        if count != 1:
            raise RuntimeError(f"expected exactly one placeholder, found {count}: {old}")
        text = text.replace(old, new)
        changed += 1
        print(f"replaced: {old[:40]}")

    with TARGET.open("w", encoding="utf-8", newline="\n") as handle:
        handle.write(text)
    print(f"wrote {TARGET.as_posix()} ({changed} replacements)")


if __name__ == "__main__":
    main()
