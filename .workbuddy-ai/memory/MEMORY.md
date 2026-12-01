# Workspace Memory — wuxia_mud_ex

## 宪章/铁律
- LPC `C:\files\git\mud` → Kantele 完整移植，零信息丢失；缺项→报告+Task+`docs/*移植计划*.md`，严禁简化。
- 禁自行全量回归；未提交批次登记 `docs/待全量回归清单.zh-CN.md`；定向测试必跑。commit/push 必须明确授权，且带 `character_metadata_backup.sql`。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过。UTF-8。

## 环境
`PATH=/c/Users/honggang/tools/erl-25.3.2.6/bin:/c/Users/honggang/tools/elixir-1.13.4-otp25/bin:$PATH`；`MIX_HOME=/c/Users/honggang/tools/mix-1.13`；`MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13`；`ERL_LIBS=$MIX_BUILD_PATH/lib`；`MIX_ENV=test`；`ERL_CRASH_DUMP_BYTES=0`。

## 剧情守护进程（S-01~S-05，Task #1360~#1364）

### 已落地
- **S-01（#147）**：`Gift.pick_drop_target/1`（四类排除 + `attributes["ip"]` 分组）+ `drop_to_target/3`（落物品+sys 播报）+`drop_to_random_room/3` 改走该路径；`Room.snapshot/1` attrs 补 `"chat_room"`。
- **S-02（#145）**：复用 `character/effects` 通道（EffectEvent→TrapEvent）。TrapEvent 新增 `{:set_mark}`、`{:set_vitals}`、`{:add,:str|:dex|:con|:int}`。新增 `Story.PlayerEffect.dispatch/3`。
- **S-03 前置（#146）**：`:marks` 加入 `Meta.trim` 保留清单。trim 返回 `Kalevala.Meta.Trimmed`，读 marks 用 `Map.get(trimmed.marks, key)`。
- **S-04 sanfenjian（#146）**：逐字移植，5 门选人 + set_skill/mark/私发/rumor，删误加 gift/str2。**#1017 可达**。
- **S-03/S-04 8 模块（bizhen/guigu/huanyin/mengzi/feng/water/sun/lighting）**：选人过滤 + 效果落位全部完成，删 5 处误加赠礼（huanyin book/guigu、feng gift/dex2、water gift/int2、sun gift/str2、lighting gift/con2）。8 个测试文件 65 用例全过，`mix compile` 无新警告。

### S-03 选人条件（LPC select_character）
- bizhen：`combat_exp>=400000` ∧ `!story/bizhen`
- guigu：`literate>50` ∧ `!story/guigu`
- huanyin：`huanyin-zhi<1` ∧ 有门派 ∧ `!=明教` ∧ `combat_exp>=400000` ∧ `!story/huanyin`
- mengzi：`literate<1` ∧ `!story/mengzi`
- feng/water/sun/lighting：`room_id` 存在 ∧ `outdoors` ∧ `!story/<x>`（ex 无 outdoors/doing，近似为有房间+未持标记）

### S-04 效果（LPC give_gift/random_gift）
- bizhen：drop misc/xuantie-ling（已有）+ set_mark story/bizhen + 私发「你得到了玄铁令。」+ rumor「听说玄铁令落在了X的手里。」
- guigu：drop book/guigu（已有）+ rumor「听说X捡到了奇书《鬼谷神算》。」
- huanyin：删 book/guigu → set_skill huanyin-zhi 10（若<10）+ set_mark story/huanyin + 私发「你从成昆那里学习到了幻阴指法。」+ rumor
- mengzi：drop book/mengzi（已有，仅选人筛选属 S-03）
- feng/sun/lighting：三分支 `gift/x 已持 或 !random(kar)`→内层 `qi<1000 或 !random(kar)`→昏倒(set_vitals qi=10/max_qi=10/jing=1/max_jing=1+{:faint})，否则「有惊无险」；外层 else→属性+1（dex/str/con）+ gift/x+1
- water：`gift/water 或 random(5)`→满血满精（6 项：jing/max_jing、jingli/max_jingli、qi/max_qi、neili/max_neili、food=str*10+100、water=str*10+100）；else→int+1+gift/water+1
- kar 默认 0 → `!random(0)` 需按 true 处理（random 来源可注入以利测试）

### 测试债
- `inquiry_sect_masters_test.exs`、`honghua_teaching_test.exs`：32 位 BEAM eheap_alloc 中止（全部用例打印后收尾崩）。单跑必过。环境债，非逻辑缺陷。回归时按文件拆分执行。
- 未格式化基线文件只做增量插入，不整文件 format。

## 状态/下一指针
- UG-05 真缺口 36（含 #144 #1017）。#145~#150 已登记回归清单，等待全量回归授权。
- **S-05 `challenge.c` 跨核对已完成（Task #1364）** → 8 缺口 G-1~G-8，见 `docs/S-05_challenge_cross_check_report.zh-CN.md`；**Task #1371（挑战缺口移植）已完成**：G-2/G-3（Challenger.accept/2 find_respond+cannot_accept），G-1（master_opinion 4 步骤），G-4（continue_story 等效），G-6（rumor 频道），G-5（fighting taunt），G-7（固定房 liuxi:guangchang），G-8（nation 字段）。12 测试用例全过。
- 单一入口 `docs/移植缺口统一执行计划.zh-CN.md`（UG-01→UG-12）。
- **Task #1297（字符作为可转让实体，give pipeline 扩展）已完成**：`give_command.ex`（`find_follower/2` + `do_give_character/3`，发 `room/give_character`）、`room.ex`（`GiveCharacterRequestEvent` 模块、`event("room/give_character", :call)`）、`give_event.ex`（`receive_character/2`：`follow/set-leader`+`follow/register`+`give_character/result`；`result_character/2`：从 giver `meta.followers` 移除）、`events.ex`（`scope(Kantele.Character)` GiveEvent + `NonPlayerEvents` GiveEvent 注册 `characters/give_character`/`give_character/result`）。`mix compile` 通过；`give_command_test`+`follow_command_test` 22/0；`room_test` 4/0。等待用户授权全量回归与 commit（需 `character_metadata_backup.sql`）。
- **代码已 commit 9e8cbd79 并推送至 kalevala 分支**（含 Task #1297 及 S-03/S-04 预留未提交改动）。全量回归仍需用户明确授权。
