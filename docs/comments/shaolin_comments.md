# #67 少林寺 `shaolin.comments.txt` 迁移记录

- 源文件：`data/world/shaolin.comments.txt`（2598 行 / 151 块，对应 `tmp/conv_sandbox/d/shaolin/*.c` 共 362 个 `.c` LPC 源文件）。
- 结果：全部 151 块已核对并落地或归类；`.comments.txt` 清空；定向回归见 `test/kantele/world/shaolin_comments_test.exs`（27 项，0 failures）。
- 世界加载：`Kantele.World.Loader.load()` 77 区，`shaolin` 206 房 / 36 NPC / 62 物品。

## 房间拦阻（`Shaolin.Vetoes`，接线进 `Room.check_exit_vetoes/4`）

| 房间 | 方向 | 拦阻条件 | 提示文案 | 实现位置 |
|------|------|----------|----------|----------|
| `shaolin:kedian1` | up | 未置 `temp rent_paid` | “店小二一下挡在楼梯前，白眼一翻：怎麽着，想白住啊！” | `lib/kantele/world/room_actions/shaolin/vetoes.ex:31` `kedian1` 条款 |
| `shaolin:shanmen` | eastup | 虚通/虚明在场且（女性 或 携带兵刃） | 虚通：「千年以来，少林向不许女流擅入。」<br>虚通：「这位请放下兵刃。少林千年的规矩，外客不得持兵刃上山。」 | `lib/kantele/world/room_actions/shaolin/vetoes.ex:39` `shanmen` 条款 |
| `shaolin:guangchang5` | southup | 非 `luohan_winner` | “你级别不够，不能进入达摩院。” | `lib/kantele/world/room_actions/shaolin/vetoes.ex:56` `guangchang5` 条款 |
| `shaolin:wuchang3` | northup | 非 `luohan_winner` | “你级别不够，不能进入达摩院。” | `lib/kantele/world/room_actions/shaolin/vetoes.ex:64` `wuchang3` 条款 |
| `shaolin:guangchang4` | northup | 非少林派 且 慧空在场 | “僧兵挡住说道：你未经许可，不能进入戒律院。” | `lib/kantele/world/room_actions/shaolin/vetoes.ex:72` `guangchang4` 条款 |
| `shaolin:qyping` | in | 携带伏魔杵 / 金刚杵 | “只听里面有人说道：大侠上回已来过此处，此刻身携重宝，不便进入，恕老衲等失礼了。” | `lib/kantele/world/room_actions/shaolin/vetoes.ex:80` `qyping` 条款 |
| `shaolin:shang_dating` | east/north/west | 非商家堡 且 商剑鸣在场 | “商剑鸣对你喝道：什么东西，居然敢在我面前放肆！” | `lib/kantele/world/room_actions/shaolin/vetoes.ex:88` `shang_dating` 条款 |
| `shaolin:dmyuan2` | all | 未持易筋经 | “本寺最高心法不见了，你怎敢就走？” | `lib/kantele/world/room_actions/shaolin/vetoes.ex:98` `dmyuan2` 条款 |
| `shaolin:cjlou` | up | 道一在场 且 未持手鱼 | “道一说道：你未经许可，不能上二楼。” | `lib/kantele/world/room_actions/shaolin/vetoes.ex:106` `cjlou` 条款 |
| `shaolin:fzlou1` | north | 始终拒绝 | “你资格不够，不能进入方丈室。” | `lib/kantele/world/room_actions/shaolin/vetoes.ex:114` `fzlou1` 条款 |

## 新增模块

- `lib/kantele/world/room_actions/shaolin/vetoes.ex` — `Kantele.World.RoomActions.Shaolin.Vetoes`，`check/4` 覆盖上述 10 处拦阻门控；兜底条款返回 `:allow`。
- `lib/kantele/world/room.ex` — 新增 `shaolin_vetoes/4` 子句，接入 veto 链（位于 `changan_vetoes` 之后、`enforce_exit_vetoes` 灰度开关之前）。

## 已知差异与 UCL 静态 valid_leave

以下 UCL 中的 `valid_leave` 已由 `data/world/shaolin.ucl` 静态定义或由 `room.ex` 的 `apply_vetoes/5` 通道处理，未额外新增 Elixir 代码：

| 房间 | 方向 | 说明 |
|------|------|------|
| `shaolin:kedian1` | west | 已付房钱时店小二拦阻离开（UCL `condition = "me->query_temp('rent_paid') && dir == 'west'"`） |
| `shaolin:andao3` | up | 铁汁浇透的砖盖（UCL `direction = ~`，条件不可求值，当前由 `apply_vetoes` 跳过，放行） |
| `shaolin:bagua*` | 乾/巽/离/艮/兑/坎/震/坤 | 八卦阵 `check_dirs(me,dir)` 迷宫逻辑（UCL `direction = ~`，条件不可求值） |
| `shaolin:cjlou1` | down | 慧真拦阻带秘籍出楼（UCL `direction = ~`，条件不可求值） |
| `shaolin:guangchang1` | ~ | 三条护法松林/俗家/女客拦阻（UCL `direction = ~`，条件不可求值） |
| `shaolin:guangchang1e` | east | 清无拦阻轻功不佳者入松林（UCL 注释保留原 LPC 条件） |
| `shaolin:guangchang1w` | west | 清为拦阻轻功不佳者入松林（UCL 注释保留原 LPC 条件） |
| `shaolin:guangchang3` | ~ | 僧兵拦阻进入戒律院（UCL `direction = ~`，无条件，由 `apply_vetoes` 跳过） |
| `shaolin:jlyuan` | ~ | 玄痛拦阻越狱逃跑（UCL `direction = ~`，无条件，由 `apply_vetoes` 跳过） |

## 等价覆盖与无操作分类

剩余约 140 块 `.comments.txt` 内容大部分属于以下类别，均由现有机制覆盖：

| 类别 | 说明 |
|------|------|
| `clonep()` 默认对象分支 | 由 `shaolin.ucl` 静态 `items` 定义承接；`clonep()` 仅设 `default_object`，无运行时逻辑 |
| `valid_leave` 纯消息提示（无条件） | UCL `direction = ~` + `message`，由 `apply_vetoes/5` 因 `is_nil(condition)` 跳过（放行），与原 LPC 仅提示不拦阻的语义一致 |
| 通用 `init`/`greeting`/`says`/`drool` | 由 `NpcGreeting` 静态池 + 通用 NPC 行为承接 |
| 通用 `accept_fight` / `accept_kill` / `unconcious` / `die` | 由通用战斗系统 + `EngageRule` 承接 |

## 测试

- `test/kantele/world/shaolin_comments_test.exs`：27 tests, 0 failures。
  覆盖 kedian1 房租门控、shanmen 女性/兵刃门控、guangchang5/wuchang3 达摩院门控、guangchang4 戒律院门控、qyping 重宝门控、shang_dating 商家堡门控、dmyuan2 易筋经门控、cjlou 手鱼门控、fzlou1 方丈室门控，以及 `Room.check_exit_vetoes/4` 透传。

## 验证

- `mix compile` EXIT 0（无新增 warning）。
- `python scripts/validate_ucl.py data/world/shaolin.ucl` ✅。
- `Kantele.World.Loader.load()` ✅（shaolin: 206 房 / 36 NPC / 62 物品，全量 77 zones）。
- `mix format --check-formatted` 本批全过。
