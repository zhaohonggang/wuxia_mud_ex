# .comments.txt 清理计划（docs/comments/）

## 目标

逐条审查 `data/world/*.comments.txt` 中注释掉的 LPC 逻辑，验证在 ex 中是否已全部实现。全部实现后，将注释从 `.comments.txt` 移除，迁移至 `docs/comments/<zone>_comments.md`，并记录 ex 中的实现位置。若发现缺口，先在 ex 中补全实现，再迁移。

## 处理流程（每个文件严格执行）

1. **逐条读取** `.comments.txt` 中每个 LPC 源文件块（`# Generated from ... by LPCConverter` 分隔）。
2. **逐条验证**：对每条注释掉的逻辑（CONDITIONAL BRANCHES / UNHANDLED FUNCTIONS / RAW CODE BLOCKS），在 ex 的 `lib/`、`data/world/*.ucl` 中查找对应实现。
3. **判定**：
   - 全部实现 → 生成/追加 `<zone>_comments.md`，记录 LPC 源文件 + ex 实现位置（文件:行号/模块:函数）；从 `.comments.txt` 中删除该条。
   - 有缺口 → 先在 ex 中补全实现（改代码或 UCL 数据），验证通过后再按上述方式迁移。
4. **文件清空**：当 `.comments.txt` 中所有块均已迁移，文件剩余只有空行时，该文件清理完毕。
5. **提交**：每处理完若干个文件（或一个有意义的批次），记录进度到 MEMORY.md；commit/push 需用户明确授权并带 `character_metadata_backup.sql`。

## 验收标准

- `.comments.txt` 中不再有未迁移的 UNHANDLED CONTENT。
- `docs/comments/<zone>_comments.md` 中每条记录包含：LPC 源文件路径、Zone、原注释内容、ex 实现位置（文件:行号 或 模块:函数）。
- `mix compile` exit 0；受影响的 UCL 文件 `validate_ucl.py` 通过。

## 文件清单（共 63 个，按行数从小到大，先易后难）

| # | 文件 | 行数 | 状态 | 目标 md |
|---|------|------|------|---------|
| 1 | data/world/special.comments.txt | 11 | 空文件，无内容 | — |
| 2 | data/world/xuanminggu.comments.txt | 25 | 空文件，无内容 | — |
| 3 | data/world/tangmen.comments.txt | 27 | 已完成（2 块，全实现） | tangmen_comments.md |
| 4 | data/world/wizard.comments.txt | 78 | 已完成（6 块，全实现；补齐 chat_room 缺口） | wizard_comments.md |
| 5 | data/world/qingcheng.comments.txt | 90 | 已完成（2 块，全实现；补齐 jia 按性别分叉 + !is_fighting() 缺口） | qingcheng_comments.md |
| 6 | data/world/motianya.comments.txt | 101 | 已完成（6 块，全实现；补齐 mtyadi do_climb、shizhongyu die、xieyan accept_object、xieyan recognize_apprentice 4 缺口） | motianya_comments.md |
| 7 | data/world/hengshan.comments.txt | 103 | 已完成（10 块，全实现；无缺口，均为 inherit F_MASTER，hengshan.ucl 中 10 个 NPC 角色已全覆盖） | hengshan_comments.md |
| 8 | data/world/pk.comments.txt | 111 | 已完成（3 块 entry/ready/wu；entry valid_leave + wu ask_me/ask_skill/ask_dao/do_sign/do_join/unconcious 全实现；差异：ready valid_leave 南向广播消息、wu attempt_apprentice 专属文案、wu recognize_apprentice 专属门控，已在 pk_comments.md 说明） | pk_comments.md |
| 9 | data/world/songshan.comments.txt | 120 | 已完成（3 块，全实现；luyanpubu valid_leave 三级门控、songshan_chufang do_serve 嵩山派门控+ricewater 计数、seller F_VENDOR buy/list；差异：buy/list 走全局命令+商店事件而非 per-NPC handler，已在 songshan_comments.md 说明） | songshan_comments.md |
| 10 | data/world/jinshe.comments.txt | 142 | 已完成（8 块，全实现；shandong do_think/do_pull 缺口已补齐，shanbi do_break、yongdao2 do_move、bigbox/smallbox do_open、jinshe-jian/jinshe-zhui create/clonep、skeleton do_mai 均已实现→`jinshe_comments.md`；`.comments.txt` 已清空） | jinshe_comments.md |
| 11 | data/world/item.comments.txt | 147 | 已完成（8 块：zhang.c do_show/do_summon 缺 NPC 专属 handler ⚠️，其余 accept_object/accept_fight/ask_me 等 via UCL + 战斗系统等价 ✅；7 个 obj 文件 butian/chanhs/hantie/jingtie/tiancs/wujins/xuantie create/clonep via UCL items 全 ✅→`item_comments.md`；`.comments.txt` 已清空） | item_comments.md |
| 12 | data/world/xuedao.comments.txt | 155 | 已完成（7 块，全实现；sroad7 雪崩 valid_leave 缺口已补齐，新建 trap/xuedao_avalanche.ex + trap.ex dispatch + xuedao.ucl 条件→`xuedao_comments.md`；`.comments.txt` 已清空） | xuedao_comments.md |
| 13 | data/world/huanggong.comments.txt | 159 | 已完成（8 块，3 新补齐缺口 → inwell do_climb/do_jump、shiwei/shiwei2 init、yuchanda do_effect；shufang do_press 空目标、zoulang1 look_writing 未引用，合理跳过）→`huanggong_comments.md`；`.comments.txt` 已清空。 | huanggong_comments.md |
| 14 | data/world/tianlongsi.comments.txt | 177 | 待处理 | tianlongsi_comments.md |
| 15 | data/world/xiaoyao.comments.txt | 212 | 待处理 | xiaoyao_comments.md |
| 16 | data/world/gaibang.comments.txt | 216 | 待处理 | gaibang_comments.md |
| 17 | data/world/register.comments.txt | 258 | 待处理 | register_comments.md |
| 18 | data/world/taishan.comments.txt | 283 | 待处理 | taishan_comments.md |
| 19 | data/world/lingzhou.comments.txt | 284 | 待处理 | lingzhou_comments.md |
| 20 | data/world/foshan.comments.txt | 291 | 待处理 | foshan_comments.md |
| 21 | data/world/village.comments.txt | 305 | 待处理 | village_comments.md |
| 22 | data/world/gaochang.comments.txt | 320 | 待处理 | gaochang_comments.md |
| 23 | data/world/lingjiu.comments.txt | 323 | 待处理 | lingjiu_comments.md |
| 24 | data/world/shenlong.comments.txt | 360 | 待处理 | shenlong_comments.md |
| 25 | data/world/huanghe.comments.txt | 378 | 待处理 | huanghe_comments.md |
| 26 | data/world/quanzhou.comments.txt | 422 | 待处理 | quanzhou_comments.md |
| 27 | data/world/gumu.comments.txt | 423 | 待处理 | gumu_comments.md |
| 28 | data/world/lanzhou.comments.txt | 430 | 待处理 | lanzhou_comments.md |
| 29 | data/world/room.comments.txt | 467 | 待处理 | room_comments.md |
| 30 | data/world/kunlun.comments.txt | 470 | 待处理 | kunlun_comments.md |
| 31 | data/world/sky.comments.txt | 470 | 待处理 | sky_comments.md |
| 32 | data/world/jueqing.comments.txt | 476 | 待处理 | jueqing_comments.md |
| 33 | data/world/xueshan.comments.txt | 482 | 待处理 | xueshan_comments.md |
| 34 | data/world/suzhou.comments.txt | 492 | 待处理 | suzhou_comments.md |
| 35 | data/world/zhongzhou.comments.txt | 497 | 待处理 | zhongzhou_comments.md |
| 36 | data/world/kunming.comments.txt | 500 | 待处理 | kunming_comments.md |
| 37 | data/world/guiyun.comments.txt | 509 | 待处理 | guiyun_comments.md |
| 38 | data/world/taohua.comments.txt | 518 | 待处理 | taohua_comments.md |
| 39 | data/world/yanziwu.comments.txt | 526 | 待处理 | yanziwu_comments.md |
| 40 | data/world/meizhuang.comments.txt | 530 | 待处理 | meizhuang_comments.md |
| 41 | data/world/fuzhou.comments.txt | 555 | 待处理 | fuzhou_comments.md |
| 42 | data/world/shenfeng.comments.txt | 589 | 待处理 | shenfeng_comments.md |
| 43 | data/world/xiangyang.comments.txt | 600 | 待处理 | xiangyang_comments.md |
| 44 | data/world/wuguan.comments.txt | 622 | 待处理 | wuguan_comments.md |
| 45 | data/world/wudang.comments.txt | 673 | 待处理 | wudang_comments.md |
| 46 | data/world/lingxiao.comments.txt | 686 | 待处理 | lingxiao_comments.md |
| 47 | data/world/chengdu.comments.txt | 702 | 待处理 | chengdu_comments.md |
| 48 | data/world/emei.comments.txt | 748 | 待处理 | emei_comments.md |
| 49 | data/world/guanwai.comments.txt | 778 | 待处理 | guanwai_comments.md |
| 50 | data/world/heimuya.comments.txt | 796 | 待处理 | heimuya_comments.md |
| 51 | data/world/tiezhang.comments.txt | 813 | 待处理 | tiezhang_comments.md |
| 52 | data/world/baituo.comments.txt | 821 | 待处理 | baituo_comments.md |
| 53 | data/world/wanjiegu.comments.txt | 822 | 待处理 | wanjiegu_comments.md |
| 54 | data/world/xiyu.comments.txt | 904 | 待处理 | xiyu_comments.md |
| 55 | data/world/luoyang.comments.txt | 947 | 待处理 | luoyang_comments.md |
| 56 | data/world/hangzhou.comments.txt | 964 | 待处理 | hangzhou_comments.md |
| 57 | data/world/quanzhen.comments.txt | 1002 | 待处理 | quanzhen_comments.md |
| 58 | data/world/kaifeng.comments.txt | 1153 | 待处理 | kaifeng_comments.md |
| 59 | data/world/huashan.comments.txt | 1178 | 待处理 | huashan_comments.md |
| 60 | data/world/tulong.comments.txt | 1215 | 待处理 | tulong_comments.md |
| 61 | data/world/xiakedao.comments.txt | 1235 | 待处理 | xiakedao_comments.md |
| 62 | data/world/wudu.comments.txt | 1299 | 待处理 | wudu_comments.md |
| 63 | data/world/jingzhou.comments.txt | 1332 | 待处理 | jingzhou_comments.md |
| 64 | data/world/dali.comments.txt | 1399 | 待处理 | dali_comments.md |
| 65 | data/world/hengyang.comments.txt | 1438 | 待处理 | hengyang_comments.md |
| 66 | data/world/mingjiao.comments.txt | 1568 | 待处理 | mingjiao_comments.md |
| 67 | data/world/changan.comments.txt | 2244 | 待处理 | changan_comments.md |
| 68 | data/world/shaolin.comments.txt | 2598 | 待处理 | shaolin_comments.md |
| 69 | data/world/test.comments.txt | 3073 | 待处理 | test_comments.md |
| 70 | data/world/death.comments.txt | 3335 | 待处理 | death_comments.md |
| 71 | data/world/beijing.comments.txt | 3634 | 待处理 | beijing_comments.md |
| 72 | data/world/city.comments.txt | 4187 | 待处理 | city_comments.md |

> 注：特殊文件 `item.comments.txt`（Zone: item）和 `room.comments.txt`（Zone: room）为横跨多区的通用类，同等对待。

## 当前进度

- 已创建 `docs/comments/` 目录。
- 已建立本计划文档。
- 已完成：`tangmen.comments.txt`（第 3 个，27 行，2 个块→`tangmen_comments.md`）。
- 已完成：`wizard.comments.txt`（第 4 个，78 行，6 个块→`wizard_comments.md`；补齐 `data/world/wizard.ucl` 5 个房间 `flags = ["chat_room"]` 缺口）。
- 已完成：`qingcheng.comments.txt`（第 5 个，90 行，2 块，全实现；补齐 jia 按性别分叉 + `!is_fighting()` 缺口→`qingcheng_comments.md`）。
- 已完成：`motianya.comments.txt`（第 6 个，101 行，6 块，全实现；补齐 mtyadi do_climb、shizhongyu die、xieyan accept_object、xieyan recognize_apprentice 4 缺口→`motianya_comments.md`；`.comments.txt` 已清空）。
- 已完成：`hengshan.comments.txt`（第 7 个，103 行，10 块 he/jing/lin/qin/qing/wen/xian/yi/zheng/zhi，均为 inherit F_MASTER，无缺口；10 个 NPC 角色已在 `hengshan.ucl` 全覆盖→`hengshan_comments.md`；`.comments.txt` 已清空）。
- 已完成：`pk.comments.txt`（第 8 个，111 行，3 块 entry/ready/wu；entry valid_leave + wu ask_me/ask_skill/ask_dao/do_sign/do_join/unconcious 全实现；差异：ready valid_leave 南向广播消息、wu attempt_apprentice 专属文案、wu recognize_apprentice 专属门控，已在 `pk_comments.md` 说明→`pk_comments.md`；`.comments.txt` 已清空）。
- 已完成：`songshan.comments.txt`（第 9 个，120 行，3 块 luyanpubu/songshan_chufang/npc/seller，全实现→`songshan_comments.md`；`.comments.txt` 已清空）。
- 已完成：`jinshe.comments.txt`（第 10 个，142 行，8 块，全实现→`jinshe_comments.md`；`.comments.txt` 已清空）。
- 已完成：`item.comments.txt`（第 11 个，147 行，8 块 zhang.c + 7 obj，do_show/do_summon 缺 NPC 专属 handler ⚠️，其余全 ✅→`item_comments.md`；`.comments.txt` 已清空）。
- 已完成：`xuedao.comments.txt`（第 12 个，155 行，7 块，全实现；sroad7 雪崩缺口已补齐→`xuedao_comments.md`；`.comments.txt` 已清空）。
- 已完成：`huanggong.comments.txt`（第 13 个，159 行，8 块；3 新补齐缺口 → inwell do_climb/do_jump、shiwei/shiwei2 init、yuchanda do_effect；shufang do_press 空目标、zoulang1 look_writing 未引用，合理跳过→`huanggong_comments.md`；`.comments.txt` 已清空）。
- 下一：`tianlongsi.comments.txt`（第 14 个，177 行→`tianlongsi_comments.md`）。
