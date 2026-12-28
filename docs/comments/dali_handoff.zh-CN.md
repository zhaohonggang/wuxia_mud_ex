# 交接文档：#58 `dali.comments.txt` 未完成工作（新 session 接续入口）

> 生成时间：2026-12-27。老板要求「把剩下的工作写一个 md 文档，我要新开一个 session 继续做」。
> 新 session 直接把本文件作为上下文起点，按「四、剩余步骤」逐项执行即可。

## 一、项目铁律与当前状态（必读）

- 项目宪章见 `AGENTS.md` §0：LPC 原版 `C:\files\git\mud` → Elixir/Kantele 完整移植，**零信息丢失**，禁止简化。
- 写任何 `.ex` / `.ucl` 前先读 `docs/Elixir语法参考.zh-CN.md`、`docs/UCL语法参考.zh-CN.md`。
- **不自行跑全量回归**（§0.4）；定向测试必跑；本该全量回归的批次登记到 `docs/待全量回归清单.zh-CN.md`。
- 老板 2026-12-27 明确：**「提交前不需要通过所有的测试」**——即不因全量回归未跑而卡住提交，但定向测试仍应跑。
- **commit/push 需明确授权**；提交须带 `character_metadata_backup.sql`，排除根目录 scratch 文件（`test_comma*.exs`、`tmp_*.exs` 等）。
- Docker 工具链（Elixir 1.13.4 / OTP 25）：

```bash
cd /c/files/git/wuxia_mud_ex
python scripts/validate_ucl.py data/world/<file>.ucl
docker compose -f docker-compose.dev.yml run --rm -e MIX_ENV=test \
  -e TEST_DATABASE_URL=postgresql://postgres:postgres@db:5432/ex_venture_test \
  -e ERL_CRASH_DUMP_BYTES=0 -e DATABASE_URL= app sh -c \
  'unset DATABASE_URL; mix compile && mix test test/kantele/world/<target>_test.exs'
```

- 当前 git 状态：
  - 已本地提交 **`89133f3f`**（#55 `luoyang` + #56 `hangzhou` + #57 `quanzhen`，57 files，**未 push**）。
  - 工作区另有 #58 `dali` 的未提交改动（见下）。
  - `.comments.txt` 已完成 57 个；下一为 #58 `dali.comments.txt`（1399 行 / 58 块）。

## 二、#58 审计结论（`data/world/dali.comments.txt`）

58 个 LPC 源文件块（房间 5、NPC 17、NPC 携带物 33、房间物品 3）。逐块结论：

### 已由既有实现覆盖（无需改动）
- `kedian.c valid_leave`：UCL `rooms.kedian.valid_leave` 两条房租门禁逐字对齐。
- `wangfugate.c valid_leave`：UCL `rooms.wangfugate.behavior = "guarded_exit"` + `guard_npc = "chu wanli"` + `guard_directions = ["in"]` 已覆盖。
- `huo.c ask_for_gongzi`：`Kantele.NPC.Huo` 已完整实现（title 门 + `dlpaytimes` + 发 `clone_lib:gold`）。
- `jiading.c ask_me`：`Kantele.NPC.MeInquiries` 的 `{"家丁", "指点武功"}` 分支已实现。
- `xiaoer.c` / `xiaoer2.c` greeting：UCL `greetings` 静态池已覆盖。
- 其余 33 个 `npc/obj/*` + `obj/{chahua11,chahua12,chahua13,fuchen,xueli}.c` + 5 个 `F_VENDOR` 商贩：仅 `create()` 的 `clonep()` 蓝图/副本属性，UCL 已覆盖。

### 本 session 已实现的 #58 改动（全部已落地，UCL ✅、compile EXIT 0）

| 文件 | 改动 |
|---|---|
| `lib/kantele/world/room_leave_handlers.ex` | 新增 `"dali:kedian2"`（`out` 清 `rent_paid`）；新增 `"dali:heshang"`（`heshang_dex: true`）与 `apply_heshang_dex/1`：`Stats.dex < 25` 时私发「你往藤桥下看了一眼，忽然怕了。\n」+ `Break.unconcious()`，仍放行移动 |
| `lib/kantele/world/room.ex` | 将 `dynamic_long/3` 公开，新增 `dali:lushui` 分支与 `lushui_long/2`、`fighting?/1`、`fighting?/2`：黄裳（`huang shang`）在场时按是否开战追加原版描述（`LPC d/dali/lushui.c::long()`） |
| `lib/kantele/character/commands/look2_command.ex` | `room_description/2` 非青草坪分支改调 `Kantele.World.Room.dynamic_long/3`，让 look2 文字版与 LookView 共用泸水动态长描述 |
| `lib/kantele/npc/dali_bing.ex`（新增） | `d/dali/npc/bing.c::accept_fight`：广播「大爷我正想找人杀呐，今天算你倒霉。\n」后 `:allow` |
| `lib/kantele/npc/dali_duan_family.ex`（新增） | `d/dali/npc/{duanwuwei,guanjia,jiading}.c` `accept_fight`/`checking`/`upgrade_title`：段无畏/管家 `kurong-changong >= 30`、家丁 `fight_ok`；`CallOut.schedule` 1 拍/2 拍检查，qi 比例播报、`have_fight1 = 1` 或升头衔「大理镇南王府家臣」 |
| `lib/kantele/character/events/meta_patch_event.ex`（新增） | `"character/meta_patch"` 事件：NPC 宿主进程跨进程改玩家 `meta.temp` / `meta.title` 并 `Records.save` |
| `lib/kantele/character/events.ex` | 注册 `MetaPatchEvent` 到 `event("character/meta_patch", :call)` |
| `lib/kantele/npc/engage_rule.ex` | `dynamic_decide` 加 `"Kantele.NPC.DaliBing"`、`"Kantele.NPC.DaliDuanFamily"` |
| `lib/kantele/world/npc_init/quanzhen.ex` | `@killer_ids` 补 `"dali:bing"`、`"dali:jiang"`、`"dali:laojisi"`（五处 LPC killer init 文本完全一致） |
| `lib/kantele/world/npc_init.ex` | `init/3` 加 `dali_init?/2` 分支，复用 `NpcInit.Quanzhen.init/3` |
| `lib/kantele/world/dali_xiaoer_accept.ex`（新增） | `d/dali/npc/xiaoer.c::accept_object`：委托 `HangzhouXiaoerAccept.handle/5`（LPC 代码完全一致，>=500 钱置 `rent_paid`） |
| `lib/kantele/world/loader.ex` | `parse_accept_rules/1` 白名单加 `"dali_xiaoer"` |
| `lib/kantele/character/events/give_event.ex` | 4 处加入 `{:dali_xiaoer}` 分发 / accumulator / `rule_hit` |
| `data/world/dali.ucl` | `bing` 合并 6 条重复 `engage` 并加 `handler = "Kantele.NPC.DaliBing"`；`duanwuwei`/`guanjia`/`jiading` engage 加 `handler = "Kantele.NPC.DaliDuanFamily"`；`xiaoer` accept 改 `kind = "dali_xiaoer" min = 500` |

校验状态（中断前刚跑完）：
- `python scripts/validate_ucl.py data/world/dali.ucl` → ✅ All checks passed
- Docker `mix compile` → EXIT 0（无本批新增警告）

## 三、本 session 踩过的坑（避免重复）

1. `lib/kantele/world/room.ex` 中 `dynamic_long/3` 位于 `defmodule Kantele.World.Room.LookEvent` 内，**该子模块没有 `alias Kantele.Character.Combat`**，写 `%Combat{enemies: ...}` 会报 `Combat.__struct__/0 is undefined`；必须写全名 `%Kantele.Character.Combat{}`（已修）。
2. `dali:bing` 与 `quanzhen:bing` 一样，转换器在同块留下 6 条重复 `engage = { fight = { accept = true } }`，Elias 合并成数组，`parse_engage/1` 只处理 map 会整块丢弃；已合并为单条。
3. 模块命名大小写不一致：`Kantele.Npc.EngageRule`（小写 `Npc`）与 `Kantele.NPC.DaliBing` / `Kantele.NPC.DaliDuanFamily`（大写 `NPC`）。
4. `{:deny, ""}` 是「静默拒收」的合法返回（`room.ex:5418` 会跳过空文案渲染），对应 LPC `accept_fight` 直接 `return 0` 无提示。
5. NPC 侧 `CallOut` 回调不能直接改玩家内存，使用 `character/meta_patch` 事件投递到玩家 `pid`。

## 四、剩余步骤（按序执行）

1. **格式化**：Docker 内 `mix format` 覆盖本批所有改动/新增 `.ex`（至少 `room.ex`、`room_leave_handlers.ex`、`look2_command.ex`、`engage_rule.ex`、`events.ex`、`give_event.ex`、`loader.ex`、`npc_init.ex`、`npc_init/quanzhen.ex`、`dali_bing.ex`、`dali_duan_family.ex`、`meta_patch_event.ex`、`dali_xiaoer_accept.ex`），再 `mix format --check-formatted`。
2. **写定向回归测试** `test/kantele/world/dali_comments_test.exs`（参考 `test/kantele/world/quanzhen_comments_test.exs` 的 `FakeRoom` GenServer 模式），覆盖：
   - `Loader.load()` 中 `dali:bing` / `duanwuwei` / `guanjia` / `jiading` 的 engage.handler、`dali:xiaoer` 的 `dali_xiaoer` accept、`dali:lushui` 的 `ultra_huang` 在场；
   - `RoomLeaveHandlers.run/3`：`dali:kedian2` `"out"` 清 `rent_paid`；`dali:heshang` `dex < 25` 私发文案 + `unconcious`（`dex >= 25` 无副作用）；
   - `Kantele.World.Room.dynamic_long/3`：`dali:lushui` 黄裳不在 / 在且未战斗 / 在且战斗（含对玩家战斗文案）三分支，并验证 `look2_command` 共用；
   - `EngageRule.decide/5`：`DaliBing` 广播文案、`DaliDuanFamily` 的 `kurong-changong < 30` 与 `fight_ok` 两道静默拒绝；
   - `DaliDuanFamily.checking/2`：NPC 战斗中 2 拍重调、玩家不在同房停止、NPC qi ≤ 50% 两支奖励（家丁升头衔 + `upgrade_title` 清除旧称）、玩家 qi < 50% 播报；
   - `MetaPatchEvent.call/2`：temp 增删与 title 更新；
   - `DaliXiaoerAccept.handle/5` 与 `GiveEvent` 的 `grant_items`/`temp_set` 闭环（>=500 置 `rent_paid`，<500/非钱币拒收）。
3. **跑定向测试**：

```bash
cd /c/files/git/wuxia_mud_ex
docker compose -f docker-compose.dev.yml run --rm -e MIX_ENV=test \
  -e TEST_DATABASE_URL=postgresql://postgres:postgres@db:5432/ex_venture_test \
  -e ERL_CRASH_DUMP_BYTES=0 -e DATABASE_URL= app sh -c \
  'unset DATABASE_URL; mix test test/kantele/world/dali_comments_test.exs test/kantele/world/room_action_handlers_test.exs'
```

   修到全绿（注意 `room_action_handlers_test.exs` 的 `registered_rooms()` 精确清单若未新增房间则无需改）。

4. **写 `docs/comments/dali_comments.md`**（照 `docs/comments/quanzhen_comments.md` 格式：58 块分类、实现细节、已知差异、验证结果、变更文件清单）。
5. **清空 `data/world/dali.comments.txt`**（0 字节）。
6. **更新记录文档**：
   - `docs/comments/comments_cleanup_plan.zh-CN.md`：把「下一：`dali.comments.txt`（第 58 个）」改为已完成条目 + 下一 #59 `kaifeng.comments.txt`；
   - `docs/待全量回归清单.zh-CN.md`：登记 #58 批次（未自行跑全量）；
   - `.workbuddy-ai/memory/2026-12-27.md`（追加）与 `.workbuddy-ai/memory/MEMORY.md`（进度更新 + 本批坑）。
7. **提交/推送**：等待老板明确授权；已本地提交但未推送的 `89133f3f` 与本批可一并推送。
8. **后续区域**（按 `.comments.txt` 体积升序）：`kaifeng` → `jingzhou` → `hengyang` → `mingjiao` → `xiakedao` → `tulong` → `huashan` → `wudu` 等，继续 `.comments.txt` 清理流程。
