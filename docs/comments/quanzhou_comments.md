# quanzhou_comments.md — .comments.txt 迁移记录（Zone: quanzhou）

源文件：`data/world/quanzhou.comments.txt`（422 行，22 个块）
迁移目标：全部验证 → 迁移至本文档 → 清空 `.comments.txt`

---

## 1. chiqian.c — do_enter / tpenghu（兵舟往返澎湖）

**LPC 源**：`C:/files/git/mud/d/quanzhou/chiqian.c::do_enter`, `::tpenghu`

**原注释**：
```
# if (! objectp(ob) || find_object(__DIR__"dahai") != environment(ob))  →
# ==== CONDITIONAL BRANCHES (tpenghu) ====
# if (arg !="zhou")  →  tell_object(this_player() , '你要 enter 哪儿？\\n');
# ==== CONDITIONAL BRANCHES (do_enter) ====
# UNHANDLED FUNCTION: do_enter / tpenghu
```

**ex 实现（本次补齐）**：`lib/kantele/world/room_actions/quanzhou/enter.ex` + `room_action_handlers.ex` 注册 `"quanzhou:chiqian" => %{"do_enter" => ...}`：
- `enter zhou` → 两句水兵升帆广播 → 经 `quanzhou:dahai` → 渲染「你在海上航行了很久很久.......」→ 到 `quanzhou:penghu` 并播报「兵舟终于抵达了海峡中一个大岛。你走下船来。」
- 参数不符 → 「你要 enter 哪儿？」

**差异**：LPC 的 `call_out("tpenghu", 10)` 10 秒航程与「途中离开 dahai 则取消抵达」合为同步两段瞬移；玩家可见文案与最终落点一致。

---

## 2. haigang.c — do_enter / tpenghu（海船往返澎湖）

**LPC 源**：`C:/files/git/mud/d/quanzhou/haigang.c::do_enter`, `::tpenghu`

**原注释**：同第 1 块（`arg != "chuan"` → 「你要去哪儿？」）。

**ex 实现（本次补齐）**：同一 `Quanzhou.Enter` 模块：`enter chuan` → 船夫升帆两句广播 → 经 `dahai` → 航海文案 → 到 `penghu` 并播报「大船终于抵达了大海中一个大岛屿。你走下船来。」

**差异**：同第 1 块（10 秒延迟同步化）。

---

## 3. penghu.c — do_enter / tdalu / ttaiwan

**LPC 源**：`C:/files/git/mud/d/quanzhou/penghu.c::do_enter`, `::tdalu`, `::ttaiwan`

**原注释**：
```
# COMPLEX IF: if (arg !="chuan" && arg !="zhou") { ... } if (arg == "chuan") { ... } else { ... }
# ==== COMPLEX CONDITIONALS ====
# if (! objectp(ob) || find_object(__DIR__"dahai") != environment(ob))  →
# ==== CONDITIONAL BRANCHES (ttaiwan) / (tdalu) ====
```

**ex 实现（本次补齐）**：`Quanzhou.Enter` 按 `arg` 分两支：
- `enter chuan` → 船夫西方顺风 → 到 `quanzhou:haigang`，播报「大船终于抵达了中原的一个繁华城市。你走下船来。」
- `enter zhou` → 水兵东方逆风 → 到 `quanzhou:chiqian`，播报「战舟终于抵达了台湾的一个破败城市。你走下船来。」
- 其余 → 「你要去哪儿？」

**差异**：同第 1 块（10 秒延迟同步化）。

---

## 4. xijie.c — valid_leave（男客禁入杂货铺）

**LPC 源**：`C:/files/git/mud/d/quanzhou/xijie.c::valid_leave`

**原注释**：
```
# if (dir == "west" && ((string)me->query("gender") =="男性") && !wizardp(me))  →
# ==== CONDITIONAL BRANCHES (valid_leave) ====
```

**ex 实现（本次补齐）**：新建 `lib/kantele/world/trap/quanzhou_xijie_guard.ex`（读 `meta.env.gender` + `Kantele.Admin.Access.wizardp/1`），注册到 `trap.ex`，UCL condition 由不可求值的内联表达式改为 `"quanzhou_xijie_guard(me, dir)"`；提示文案「你个大老爷们儿去那干嘛！！」原样保留。

**差异**：无。

---

## 5. yanyu2.c — look_bian（西洲曲长匾）

**LPC 源**：`C:/files/git/mud/d/quanzhou/yanyu2.c::look_bian`

**原注释**：`# UNHANDLED FUNCTION: look_bian`

**ex 实现**：`data/world/quanzhou.ucl` `rooms.yanyu2.item_desc.bian` 已展开 `look_bian()` 的整首《西洲曲》文本（转换器把换行归并为空格），`ziji` 描述亦已保留。

**差异**：原文 15 行框线排版被 UCL 转换为单行空格分隔；文字内容完整无缺。

---

## 6. npc/chen.c — inherit F_DEALER / init / greeting

**LPC 源**：`C:/files/git/mud/d/quanzhou/npc/chen.c`

**原注释**：`# inherit F_DEALER;` + `greeting` 作用域 + `init` + `SWITCH POOL`（两句陈阿婆问候）。

**ex 实现**：`characters.chen` 已含 `goods`（5 件杂货）、`inquiries`（林震南/name/here）、`init.add_actions = ["list", "buy"]`、`greetings` 两句原文。

**差异**：LPC `switch(random(2))` 与 ex 静态问候池随机择一等价。

---

## 7. npc/chuanfu.c — unconcious（昏迷即死）

**LPC 源**：`C:/files/git/mud/d/quanzhou/npc/chuanfu.c::unconcious` (`::die()`)

**原注释**：`# UNHANDLED FUNCTION: unconcious`

**ex 实现（本次补齐）**：`characters.chuanfu` 增 `unconcious = "die"`，由 `Kantele.Feature.Damage.unconcious_override/1` 直接转死亡，与 `#977` 同类 NPC 一致。

**差异**：无。

---

## 8. npc/girl.c — init / greeting

**LPC 源**：`C:/files/git/mud/d/quanzhou/npc/girl.c::init`, `::greeting`

**原注释**：`# if ( interactive(ob=this_player()) && !is_fighting() )  →`

**ex 实现**：`characters.girl` 已含 `init = { greet_delay = 1 }` 与 `greetings`（「小女孩天真地笑着说：去桃花岛呀，要从嘉兴出海的。」）。

**差异**：无。

---

## 9. npc/hongmao.c — init / greeting（开枪条件分支）

**LPC 源**：`C:/files/git/mud/d/quanzhou/npc/hongmao.c::init`, `::greeting`

**原注释**：
```
# if (! objectp(ob) || environment(ob) != environment())  →
# else  →
# if (stringp(startroom = query("startroom")) && find_object(startroom) == environment())  →  say('红毛鬼抬手就是一枪...'); tell_object(ob, '你躲避不及，只觉得伤口一痛。\\n' NOR);
# ==== CONDITIONAL BRANCHES (greeting) ====
```

**ex 实现（本次补齐）**：`lib/kantele/world/npc_greeting.ex` 新增 `QuanzhouHongmao` 并按 `"quanzhou:hongmao"` 注册：若 NPC `startroom` 与其当前房间一致，则广播开枪文案并下发 `{:text, "你躲避不及，只觉得伤口一痛。\n"}` + `{:wound, :qi, 90}`；否则「红毛鬼瞪着你，看了半天。」。UCL 静态 `greetings` 收敛为默认分支。

**差异**：LPC 原文件未给红毛鬼 `set("startroom")`，默认恒走「瞪着看」分支；若日后 UCL 补 `startroom`，条件分支自动生效。

---

## 10–11. npc/liu.c / npc/wokou.c — init / greeting

**LPC 源**：`C:/files/git/mud/d/quanzhou/npc/{liu,wokou}.c::init`, `::greeting`

**原注释**：`if ( environment(ob) != environment() )` 与 `init()` 中的 `call_out("greeting", 1)`。

**ex 实现**：`characters.liu`、`characters.wokou` 均已含 `init = { greet_delay = 1 }` 与各自原文 `greetings`。

**差异**：无。

---

## 12. npc/xiaoer.c — inherit F_DEALER / greeting

**LPC 源**：`C:/files/git/mud/d/quanzhou/npc/xiaoer.c`

**原注释**：`# inherit F_DEALER;` + `SWITCH POOL`（两句含 `{respect}` 的店小二问候）。

**ex 实现**：`characters.xiaoer` 已含 `goods`（5 件）、`init.add_actions = ["buy", "list"]`、`greetings` 两句原文。

**差异**：无。

---

## 13–21. npc/obj/*.c 与 obj/*.c — 10 件物品 create / clonep（含 tiexiang.setup/do_climb）

**LPC 源**：`npc/obj/*.c`（`cloth`、`fuchen`、`huoqiang`、`tiexiang`、`wodao`、`xiuhua`、`yadan`、`zongzi`）、`obj/*.c`（`flower_shoe`、`pink_cloth`）

**原注释**：除 `tiexiang` 外均为 `if (clonep()) set_default_object(__FILE__); else { ...静态属性... }`；`tiexiang` 额外含 `setup`（初始化 `name`/`weight`/`value` 等静态属性）与 `do_climb`（`climb <box>` → 设 `marks/跳1` 并广播「爬上箱子」）。

**ex 实现**：`quanzhou.ucl` 已定义全部 10 件物品（含 `items.tiexiang` 及其 `init.add_actions = ["climb"]`）。`setup` 由 UCL 静态项直接承载，无独立 EX 模块。

**差异**：`tiexiang` 在 LPC 中未被任何房间 `set("objects")` 放置（死物品），其 `do_climb` 亦未注册到 `ItemActionHandlers`，属不可达逻辑，记录为已知差异；其余 9 件 `set_default_object` 由 UCL 静态定义承载，无缺口。

---

## 验收

| 检查项 | 状态 |
|--------|------|
| `mix compile` | exit 0 ✅ |
| `python scripts/validate_ucl.py data/world/quanzhou.ucl` | 通过 ✅ |
| 77 个 UCL Elias 全解析 / `Loader.load()` | `TOTAL=77 BAD=0`、`LOAD_OK rooms=4410 zones=77 items=2187 chars=3438` ✅ |
| 定向测试（含新增 `test/kantele/world/quanzhou_comments_test.exs` 4 项） | 164 tests, 0 failures ✅ |
| `quanzhou.comments.txt` 清空 | 已执行 ✅ |

## 已实现的缺口（本次补齐）

| # | LPC 源 | 缺口 | 实现位置 |
|---|--------|------|----------|
| 1/2/3 | `chiqian.c` / `haigang.c` / `penghu.c::do_enter` | `enter chuan\|zhou` 登船航程 | `lib/kantele/world/room_actions/quanzhou/enter.ex` + `room_action_handlers.ex` |
| 4 | `xijie.c::valid_leave` | 男客禁入杂货铺守卫 | `lib/kantele/world/trap/quanzhou_xijie_guard.ex` + `trap.ex` + UCL condition 改造 |
| 7 | `npc/chuanfu.c::unconcious` | 昏迷即死 | `quanzhou.ucl` `characters.chuanfu.unconcious = "die"` |
| 9 | `npc/hongmao.c::greeting` | startroom 条件开枪分支 | `lib/kantele/world/npc_greeting.ex` `QuanzhouHongmao` + UCL `greetings` 收敛 |

## 剩余已知差异（不影响主线，记录待后续）

| # | LPC 源 | 差异 | 说明 |
|---|--------|------|------|
| 1/2/3 | `chiqian` / `haigang` / `penghu` | `call_out` 10 秒航程同步化 | 不保留 `dahai` 中途可交互窗口，文案与终点一致 |
| 5 | `yanyu2.c::look_bian` | 框线排版压成单行空格 | UCL 转换归并换行，《西洲曲》全文保留 |
| 13–21 | `npc/obj/tiexiang.c::do_climb` | 死物品私有动词未注册 | LPC 中无房间放置铁箱，逻辑不可达 |
