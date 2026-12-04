#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Compare LPC F_MASTER NPCs against documented masters in §2 + §1.5 of the guide."""
import json
from collections import defaultdict

D = json.load(open("tools/fmaster_data.json", encoding="utf-8"))
npcs = D["npcs"]

def g(r, k):
    v = r.get(k)
    return v if v is not None else "—"

# Documented masters: LPC family -> full personal names (§2 + §1.5 merged).
# NOTE: each family key appears ONCE. Entries marked [§1.5] are zero-threshold
# entry teachers also collected in §1.5 of the guide; they remain "documented".
# Family names use LPC create_family strings exactly where known.
DOCUMENTED = {
    "武当派": ["俞莲舟", "张三丰"],
    "全真教": ["刘处玄", "陈志益", "程瑶迦", "崔志方", "房志起", "张志光", "赵志敬", "申志凡", "王志坦"],  # 后8位 [§1.5]
    "日月神教": ["桑三娘"],
    "商家堡": ["商剑鸣"],
    "五毒教": ["何红药"],
    "血刀门": ["宝象", "胜谛", "血刀老祖", "善勇"],  # 善勇 [§1.5]
    "中原苗家": ["苗人凤"],
    "红花会": ["陈家洛"],
    "峨嵋派": ["灭绝师太", "贝锦仪", "丁敏君", "方碧琳", "李明霞", "赵灵珠", "苏梦清"],  # 后6位 [§1.5]
    "大轮寺": ["金轮法王", "葛伦布"],  # 葛伦布 [§1.5]
    "玄冥谷": ["百损道人"],
    "云龙门": ["陈近南"],
    "八卦门": ["戴永明", "童兆和"],  # 童兆和 [§1.5]
    "段氏皇族": ["巴天石"],
    "衡山派": ["刘正风"],
    "梅庄": ["丹青生"],
    "嵩山派": ["乐厚"],
    "唐门世家": ["唐柔"],
    "桃花岛": ["黄药师", "冯默风", "陆乘风", "曲灵风"],  # 后3位 [§1.5]
    "天龙寺": ["本参", "本观", "本相", "本因"],
    "铁掌帮": ["司徒焚"],
    "神龙教": ["洪安通"],
    "明教": ["黛绮丝"],
    "慕容世家": ["慕容龙城"],
    "欧阳世家": ["欧阳锋"],
    "丐帮": ["洪七公", "全冠清"],
    "古墓派": ["李莫愁", "小龙女"],  # 小龙女 [§1.5]
    "凌霄城": ["白万剑"],
    "少林派": ["玄慈大师", "玄悲大师", "渡厄", "清法比丘", "清为比丘", "清无比丘"],  # 清法3位 [§1.5]
    "华山派": ["岳不群"],
    "昆仑派": ["何太冲", "蒋涛", "高则成", "詹春"],  # 后3位 [§1.5]
    "灵鹫宫": ["虚竹子", "余婆婆", "端木元", "黎夫人", "左子穆", "菊剑", "兰剑", "梅剑", "竹剑", "桑土公", "卓不凡"],  # 后9位 [§1.5]
    "逍遥派": ["无崖子", "苏星河"],
    "星宿派": ["丁春秋"],
    "绝情谷": ["裘千尺", "樊一翁", "公孙止"],
    "关外胡家": ["胡斐", "胡逸之"],
}
# dedup (merge duplicate family keys, e.g. 少林派 appears in both §2 and §1.5)
doc_by_family = defaultdict(set)
for k, v in DOCUMENTED.items():
    doc_by_family[k] |= set(v)
all_doc_names = set()
for s in doc_by_family.values():
    all_doc_names |= s

# Index NPCs by family
by_family = defaultdict(list)
none_fam = []
for r in npcs:
    if r["family"]:
        by_family[r["family"]].append(r)
    else:
        none_fam.append(r)

print("=" * 92)
print("F_MASTER vs DOCUMENTED GAP REPORT  (LPC kungfu/class/  vs  新手拜师门派指南.zh-CN.md §2 + §1.5)")
print("=" * 92)
print(f"\nLPC F_MASTER NPCs total : {len(npcs)}")
print(f"Documented master names : {len(all_doc_names)} unique across {len(doc_by_family)} sect entries")
print(f"LPC families (create_family): {len(by_family)}")

# Build documented-name -> source sect for context
name_to_docsect = defaultdict(list)
for fam, names in doc_by_family.items():
    for n in names:
        name_to_docsect[n].append(fam)

print("\n" + "=" * 92)
print("UNDOCUMENTED MASTERS  (LPC F_MASTER whose full name is NOT in §2 or §1.5)")
print("=" * 92)

undoc = []
for fam in sorted(by_family.keys()):
    group = by_family[fam]
    undoc_here = [r for r in group if r["name"] not in all_doc_names]
    doc_here = [r for r in group if r["name"] in all_doc_names]
    if undoc_here:
        undoc.extend(undoc_here)
        print(f"\n[{fam}]  LPC={len(group)}  documented={len(doc_here)}  UNDOCUMENTED={len(undoc_here)}")
        for r in sorted(undoc_here, key=lambda x: x["name"] or ""):
            print(f"     {str(r['name']):12s} | {r['file']:42s} | gen={g(r,'gen')} class={g(r,'class')} req={g(r,'require_class')}")
    elif group:
        print(f"\n[{fam}]  LPC={len(group)}  documented={len(doc_here)}  UNDOCUMENTED=0  (all documented)")

# no create_family NPCs
print(f"\n[NO create_family / 无门派]  LPC={len(none_fam)}")
for r in sorted(none_fam, key=lambda x: x["name"] or ""):
    mark = "UNDOCUMENTED" if r["name"] not in all_doc_names else "documented"
    undoc.append(r) if mark == "UNDOCUMENTED" else None
    print(f"     {r['name']:12s} | {r['file']:42s} | {mark}")

print(f"\n{'=' * 92}")
print(f"TOTAL UNDOCUMENTED F_MASTER NPCs: {len(undoc)}")
print(f"TOTAL DOCUMENTED F_MASTER NPCs:   {len(npcs) - len(undoc)}")
print(f"{'=' * 92}")

# Save undoc list for the doc-writing step
json.dump([{"file": r["file"], "name": r["name"], "family": r["family"], "gen": r["gen"],
            "class": r["class"], "require_class": r["require_class"]} for r in undoc],
          open("tools/undocumented_masters.json", "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print("\nSaved undocumented list -> tools/undocumented_masters.json")
