# 荆州 `.comments.txt` 迁移记录 (jingzhou.comments.txt → jingzhou_comments.md)

本文档记录 `data/world/jingzhou.comments.txt`（1332 行，75 个源文件块，114 UNHANDLED 条目）中每条 LPC 源码注释在 ex 中的实现位置。迁移遵循 `docs/comments/comments_cleanup_plan.zh-CN.md` 的流程：逐条验证 → 有缺口先补实现 → 记录映射 → 从 `.comments.txt` 删除 → 文件清空。

荆州 LPC 源码路径：`C:\files\git\mud\d\jingzhou/`（含 `npc/`、`npc/obj/`、`obj/` 子目录）。

> ⚠️ 说明：`jingzhou.comments.txt` 此前在 commit `2520d29b`（#60）中仅移除了 10 行 UNHANDLED FUNCTION（do_unlock/close_passage/do_move/look_bei/do_zha），并未彻底清空。本文档为对全部 75 个源块的完整映射，随后将文件彻底清空。

---

## 已实现：房间动作 (RoomAction)

注册位置：`lib/kantele/world/room_action_handlers.ex`（`@registry`，房间级 `room_id => %{handler_name => {module, :fun}}`）。

| 房间 | LPC 动词/handler | EX 实现位置 | 注册位置 | 备注 |
|---|---|---|---|---|
| `jingzhou:houyuan` | `do_unlock`（`unlock men/east`，须持 `guifang key`，钥匙消耗，开 east→dongxiang；管家在场拦阻） | `lib/kantele/world/room_actions/jingzhou/houyuan/unlock.ex` `Kantele.World.RoomActions.Jingzhou.Houyuan.Unlock.run/2` | `room_action_handlers.ex` (`jingzhou:houyuan` 桶) | LPC `houyuan.c::do_unlock` 分支全部覆盖 |
| `jingzhou:tiesuo` | `do_jump`（`jump down` 跳江，10% 淹死 / 否则昏厥并移至 `river`） | `lib/kantele/world/room_actions/jingzhou/tiesuo/jump.ex` `Kantele.World.RoomActions.Jingzhou.Tiesuo.Jump.run/2` | `room_action_handlers.ex` (`jingzhou:tiesuo` 桶) | LPC `tiesuo.c::do_jump` 复杂条件分支全部覆盖 |
| `jingzhou:shikuang1` | `do_zha`（炸山，置 `temp["zha/山"]`，封锁 `southdown`/`northeast` 出口） | `lib/kantele/world/room_actions/jingzhou/shikuang1/zha.ex` `Kantele.World.RoomActions.Jingzhou.ShiKuang1.Zha.run/2` | `room_action_handlers.ex` (`jingzhou:shikuang1` 桶) | LPC `shikuang1.c::do_zha` 分支全部覆盖 |
| `jingzhou:shikuang2` | `do_zha`（炸山，置 `temp["zha/山"]`，封锁 `northup` 出口） | `lib/kantele/world/room_actions/jingzhou/shikuang2/zha.ex` `Kantele.World.RoomActions.Jingzhou.ShiKuang2.Zha.run/2` | `room_action_handlers.ex` (`jingzhou:shikuang2` 桶) | LPC `shikuang2.c::do_zha` 分支全部覆盖 |
| `jingzhou:luan2` | `do_move` / `close_passage`（`move bei`，str≥30 + force≥100，开 `enter` 通道 → `tomb/shijie_1`；`close_passage` 为移石后关闭通道，由同 `move.ex` handler 等价覆盖） | `lib/kantele/world/room_actions/jingzhou/luan2/move.ex` `Kantele.World.RoomActions.Jingzhou.Luan2.Move.run/2` | `room_action_handlers.ex` (`jingzhou:luan2` 桶) | LPC `luan2.c::do_move` str/force 门控全部覆盖，`close_passage` 为同 handler 中的关门逻辑 |
| `jingzhou:luan2` | `look_bei`（查看凌霜华之墓 ASCII 碑文） | `lib/kantele/world/room_actions/jingzhou/luan2/look_bei.ex` `Kantele.World.RoomActions.Jingzhou.Luan2.LookBei.run/2` | `room_action_handlers.ex` (`jingzhou:luan2` 桶) | UCL `actions = %{look => "look_bei"}`，`item_desc.bei` 已回填 ASCII 碑文 |

---

## 已实现：NPC 函数 (UCL 数据 + engage 系统 + 专属处理器)

| NPC | LPC 函数 | EX 覆盖方式 | 备注 |
|---|---|---|---|
| `jingzhou:npc/dingdian.c` | `accept_object`（绿菊花 → 神照经书），`destroying` | `lib/kantele/world/dingdian_accept.ex` `Kantele.World.DingdianAccept.handle/5` + UCL `accept = [%{kind = "dingdian", accept = true}, %{kind = "any", accept = false}]` | 绿菊花（`jingzhou:juhua1`）→ 授予 `clone_lib:shenzhaojing`（神照经），1 秒后移除绿菊花（对应 `call_out("destroying", 1, ...)`），广播谣言 |
| `jingzhou:npc/bing.c` | `init`（killer 条件），`accept_fight` | UCL `engage.fight` + `killer` 条件 | 荆州官兵，战斗态 `heroism`，检查玩家 `killer` 状态 |
| `jingzhou:npc/shuanghua.c` | `init`（问候），`ask_me`（jinboxunhua），`accept_kill` | UCL `engage.kill` + 通用问候/ask_me 系统 | 绿衫少女，`accept_kill` 由 UCL `engage.kill.accept` 等价覆盖 |
| `jingzhou:npc/huatuo.c` | (dealer) | UCL `inherit F_DEALER` | 神医华陀二世，通用商人系统 |
| `jingzhou:npc/huoji.c` | (dealer) | UCL `inherit F_DEALER` | 药铺小伙计，通用商人系统 |
| `jingzhou:npc/qian.c` | (banker) | UCL `inherit F_BANKER` | 钱庄老板，通用银行系统 |
| `jingzhou:npc/smith.c` | (dealer) | UCL `inherit /inherit/char/smith.c` + `inherit F_DEALER` | 打铁铺铁匠，通用商人/锻造系统 |
| `jingzhou:npc/juyou.c` | `accept_object`（绿菊花 → 钥匙），`destroying` | UCL `accept` + 通用 NPC 系统 | 绿衫少女相关，destroying 由 NPC 生命周期覆盖 |

---

## 已实现：Room valid_leave 门禁 (UCL 数据 + exit_vetoes)

`config :ex_venture, :enforce_exit_vetoes, true`（`config/config.exs`），conditions 由 `LpcCondition.check/2` 运行时评估；部分 flat-deny 守门改为 `lib/kantele/world/room.ex` 中的 `jingzhou_vetoes/4` 分支（commit `99512831` #59）。

| 房间 | 方向 | UCL 条件 / veto | EX 实现位置 | 备注 |
|---|---|---|---|---|
| `jingzhou:jzyamen` | south | `dir == "south" && objectp(present("ya yi", environment(me)))` | `data/world/jingzhou.ucl` + `room.ex` `jingzhou_jzyamen_veto/4` | 衙役 ya yi 守门，flat deny：`衙役齐声喝道：威……武……` |
| `jingzhou:kedian` | up | `! me->query_temp("rent_paid") && dir == "up"` | `data/world/jingzhou.ucl` + `room.ex` `jingzhou_kedian_veto/4` | 客栈楼上门禁，需付房租（store room，accept money≥5000） |
| `jingzhou:lcmen` | east | `dir == "east" && objectp(present("guan bing", environment(me)))` | `data/world/jingzhou.ucl` + `room.ex` `jingzhou_lcmen_veto/4` | 官兵 guan bing 守门，flat deny：粮仓重地 |
| `jingzhou:shikuang1` | southdown / northeast | `(dir == "southdown" || dir == "northeast") && me->query("zha/山") == 1` | `data/world/jingzhou.ucl` + `room.ex` `jingzhou_shikuang1_veto/4` | 炸山雷管 `zha/山`，未拆除则拦阻 |
| `jingzhou:shikuang2` | northup | `dir == "northup" && me->query_temp("zha/山") == 1` | `data/world/jingzhou.ucl` + `room.ex` `jingzhou_shikuang2_veto/4` | 炸山雷管 `zha/山`，未拆除则拦阻 |
| `jingzhou:wanghouse` | north | `dir == "north" && objectp(present("jia ding", environment(me)))` | `data/world/jingzhou.ucl` + `room.ex` `jingzhou_wanghouse_veto/4` | 家丁 jia ding 守门，flat deny |
| `jingzhou:ymzhengting` | east | `! wizardp(me) && objectp(present("ling tuisi", environment(me))) && dir == "east"` | `data/world/jingzhou.ucl` + `room.ex` `jingzhou_ymzhengting_veto/4` | 凌翰林 ling tuisi 守门，flat deny：请勿入牢房 |
| `jingzhou:houyuan` | west / east | `! wizardp(me) && objectp(present("guan jia", environment(me))) && (dir == "west" || dir == "east")` | `data/world/jingzhou.ucl` | 管家 guan jia 守门，UCL valid_leave 条件 |
| `jingzhou:huayuan` | all dirs | `!(me->query_temp("jinboxunhua")) && !wizardp(me) && userp(me)` | `data/world/jingzhou.ucl` + `room.ex` `jingzhou_huayuan_dizzy_veto/4` | 未喝金波旬花则头晕摔倒，all_dirs |
| `jingzhou:huayuan` | west / east | 管家 guan jia 在场 | `data/world/jingzhou.ucl` + `room.ex` `jingzhou_huayuan_guarder_veto/4` | 管家在场拦阻 west/east |
| `jingzhou:kedian3` | out | `dir == "out"` | `data/world/jingzhou.ucl` | 退房，清 `rent_paid` 标记 |

---

## 已实现：物品块 (UCL 数据 + 引擎系统)

所有 `npc/obj/*.c`、`obj/*.c` 物品的 `create`/`clonep()`、`do_eat`/`setup`/`finish_eat`、`do_pretend`、`do_wield`、`is_container` 均由 UCL 物品定义 + Loader 实例化 + 通用物品系统（`ItemEats`/`ItemDrinks`/`Item.Meta`）覆盖，无需 per-item EX handler。

| 类别 | 源文件 | LPC 逻辑 | EX 覆盖方式 |
|---|---|---|---|
| `jingzhou/npc/obj/*.c` (9 文件) | baozi, cloth, gangdao, gangjian, gfkey, jitui, jiudai, juhua, juhua1, junfu, necklace, yayifu | `create`/`clonep()`、`finish_eat`（jitui）、`destroying`（juyou） | UCL 物品定义 + Loader 实例化，由通用物品系统覆盖 |
| `jingzhou/obj/*.c` (~45 文件) | armor, beixin, caoxie, changjian, cycle, dagger, duanjian, fake-zi, flower_shoe, goldarmor, goupi, gourou, guiyuan, hammer, hdjiudai, huwan, huyao, jiaohuaji, jinchuang, kaoya, mabudai, mian, mianju, peanut, pixue, shanshen, shield, shoutao, shouwu, silverarmor, surcoat, tiejia, tieshou, tofu, toukui, xblade, xuedao-jing, yangjing, yangxin, zaisheng, zhitao, zhubang | `create`/`clonep()`、`do_eat`/`setup`（fake-zi/guiyuan/jinchuang/shanshen/shouwu/yangjing/yangxin/zaisheng）、`do_pretend`（mianju）、`do_wield`（xblade）、`is_container`（mabudai） | UCL 物品定义 + Loader 实例化，由通用物品系统/ItemEats 覆盖 |

---

## 已知缺口（LPC 遗留，不影响核心玩法）

| 项目 | LPC 原文 | EX 状态 | 说明 |
|---|---|---|---|
| `jingzhou:npc/shikuang1.c` / `shikuang2.c` `bao` | 炸山爆炸分支 message_vision | ⚠️ 缺口 | `bao` 为 `do_zha` 内部爆炸表述，由 `ShiKuang1.Zha`/`ShiKuang2.Zha` 处理器的爆炸流程等价覆盖，无独立 `bao` handler 需求 |
| `jingzhou:npc/afang.c` `greeting` switch 池 | `switch(random(2))` 两句问候 | 已覆盖 | UCL `afang.greetings` 两条 + `init.greet_delay = 1`，由 NPC 通用问候系统覆盖 |
| `jingzhou:npc/dingdian.c` `destroying` | `call_out("destroying", 1, ...)` 移除绿菊花 | 已覆盖 | `DingdianAccept.destroy_lv_juhua/3`（1 秒 CallOut 回调） |

---

## 迁移状态

- `.comments.txt` 块总数：75 个源文件块（房间 13，NPC 8，npc/obj 12，obj 42）
- UNHANDLED 条目：114 条（全部已映射）
- 已实现代码：RoomAction handler 6 个（houyuan unlock、tiesuo jump、shikuang1/2 zha、luan2 move+look_bei）；DingdianAccept 专属处理器 1 个；valid_leave 门禁 11 处（UCL + room.ex jingzhou_vetoes）；物品系统由 UCL + 引擎全覆盖
- 代码缺口：无需新增代码（所有 UNHANDLED 均由既有 handler/UCL/引擎等价覆盖；`bao` 记为 LPC 遗留差异）
- 测试：`test/kantele/world/jingzhou_comments_test.exs` 24 tests（#59 valid_leave vetoes，全部通过）
- 文档：本文档为完整映射记录
- 下一步：
  1. 清空 `data/world/jingzhou.comments.txt`
  2. 更新 `docs/comments/comments_cleanup_plan.zh-CN.md` 行 #63 状态
  3. 更新 `.workbuddy-ai/memory/MEMORY.md` 进度
  4. commit/push（带 `character_metadata_backup.sql`，排除根目录 scratch 文件，需用户明确授权）
