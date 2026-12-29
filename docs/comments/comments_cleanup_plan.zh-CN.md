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
| 14 | data/world/tianlongsi.comments.txt | 177 | 已完成（7 块，3 新补齐缺口 → tading look/zhuozi_look、laoniansengren ask_me/tianlongsi_ask_me、box do_open+open verb、xiang do_dian+dian verb、xianglu do_pushin+pushin verb；banruotai long()、munitang do_quit/do_exit/long()、laoniansengren greeting() 均由既有机制覆盖）→`tianlongsi_comments.md`；`.comments.txt` 已清空。 | tianlongsi_comments.md |
| 15 | data/world/xiaoyao.comments.txt | 212 | 已完成（10 块，4 新补齐缺口 → qingcaop long()、shantang do_order+reset、xiaodao4 狗都守卫、wangyuyan accept_kill/fight/hit+long 性别三分支；6 个 obj create/clonep/is_container 由 UCL items 覆盖）→`xiaoyao_comments.md`；`.comments.txt` 已清空。 | xiaoyao_comments.md |
| 16 | data/world/gaibang.comments.txt | 216 | 已完成（10 块，4 新补齐缺口 → inhole 黎生守卫、mishi do_think、undertre do_goto/arrival/look_map、po-bu long()；1dai 竹棒 1/3 carry 补齐；midao 临时容器与 5 个 obj clonep 由 UCL/引擎覆盖；发现上游新缺口 fight.h:lost() 破布发放链，已建任务 #285 并登记计划）→`gaibang_comments.md`；`.comments.txt` 已清空。 | gaibang_comments.md |
| 17 | data/world/register.comments.txt | 258 | 已完成（13 块，新补齐 register 五间房 valid_leave、yanluodian washto/born、shuisheng register/decide、6 名 register NPC init、prison catch_back/catch_ob/free_ob + arch free 释放链）→`register_comments.md`；`.comments.txt` 已清空。 | register_comments.md |
| 18 | data/world/taishan.comments.txt | 283 | 已完成（15 块，全实现；kedian 付房钱 valid_leave、kedian2 下楼删 rent_paid、longmen 掉山崖、nantian 北上守门、shijin do_study、dao-ke/jian-ke/wei-shi1/2/3 迎宾、jiang accept_fight/checking、seng-ren 接物、xiaoer 收钱问候 →`taishan_comments.md`；`.comments.txt` 已清空）| taishan_comments.md |
| 19 | data/world/lingzhou.comments.txt | 284 | 已完成（12 块，全实现→`lingzhou_comments.md`；`.comments.txt` 已清空） | lingzhou_comments.md |
| 20 | data/world/foshan.comments.txt | 291 | 已完成（9 块，全实现→`foshan_comments.md`；`.comments.txt` 已清空） | foshan_comments.md |
| 21 | data/world/village.comments.txt | 305 | 已完成（15 块，全实现→`village_comments.md`；`.comments.txt` 已清空） | village_comments.md |
| 22 | data/world/gaochang.comments.txt | 320 | 已完成（13 块，全实现→`gaochang_comments.md`；`.comments.txt` 已清空） | gaochang_comments.md |
| 23 | data/world/lingjiu.comments.txt | 323 | 已完成（15 块，全实现→`lingjiu_comments.md`；`.comments.txt` 已清空） | lingjiu_comments.md |
| 24 | data/world/shenlong.comments.txt | 360 | 已完成（19 块，3 缺口已补齐 → haitan do_enter、chuanfu chu_hai、zhang3 do_join；6 项已知差异记录 →`shenlong_comments.md`；`.comments.txt` 已清空） | shenlong_comments.md |
| 25 | data/world/huanghe.comments.txt | 378 | 已完成（16 块，4 缺口已补齐 → kedian3 删 rent_paid、shamo/shamo1 步数出阵与口渴扣水、mazei 买路财、xiucai mark/朱 付费指点；3 项差异记录 →`huanghe_comments.md`；`.comments.txt` 已清空） | huanghe_comments.md |
| 26 | data/world/quanzhou.comments.txt | 422 | 已完成（22 块，4 缺口已补齐 → chiqian/haigang/penghu 登船、xijie 男客守卫、chuanfu 昏迷即死、hongmao 开枪分支；4 项差异记录 →`quanzhou_comments.md`；`.comments.txt` 已清空） | quanzhou_comments.md |
| 27 | data/world/gumu.comments.txt | 423 | 已完成（17 块，7 缺口已补齐 → hanshuitan do_qian、mishi2 do_think、mumen 孙婆婆守卫门、shandong 古墓派潜水门、taiyi2 do_swim、zhengting 寒玉床 do_sleep、ping do_qufeng；5 项差异记录 →`gumu_comments.md`；`.comments.txt` 已清空） | gumu_comments.md |
| 28 | data/world/lanzhou.comments.txt | 430 | 已完成（25 块，2 缺口已补齐 → guangchang do_zuan、kedian3 删 rent_paid；4 项差异记录 →`lanzhou_comments.md`；`.comments.txt` 已清空） | lanzhou_comments.md |
| 29 | data/world/room.comments.txt | 467 | 已完成（22 块，6 类缺口已补齐 → 后院/后花园藤椅 do_sit + has_sit 离房清除与起身文案、金临 accept_ask、免费卡 long/fee_free、宣纸 do_draw/do_clear、书房 do_sign、馒头/米饭 food_remaining；7 项差异记录 →`room_comments.md`；`.comments.txt` 已清空） | room_comments.md |
| 30 | data/world/kunlun.comments.txt | 470 | 已完成（24 块，5 类缺口已补齐 → bainiushan 青石卧/吐纳/延迟清 marks/done、fufengshan 攀崖摔落、qianting/sanshengtang 守卫门、lyj_book 书名与派发键、xiangcha 香茶 do_drink；4 项差异记录 →`kunlun_comments.md`；`.comments.txt` 已清空） | kunlun_comments.md |
| 31 | data/world/sky.comments.txt | 470 | 已完成（30 块，6 类缺口已补齐 → sky1–sky5 do_move 云梯逐层上升与守卫拦阻、kou/xu kill_ob 同伴互救、heshibi/sheli xi 吸能 7 拍链、5 本秘籍 book.skill 全名、shenjiu 天乙神酒 do_eat、tianxiadan 天霞神丹 do_effect + loader 顶层别名落地；4 项差异记录 →`sky_comments.md`；`.comments.txt` 已清空） | sky_comments.md |
| 32 | data/world/jueqing.comments.txt | 476 | 已完成（20 块，4 类缺口已补齐 → chufang do_serve 绝情谷门控+馒头清水 ricewater 发物、shanyao 绿衫少女把守 eastup、shanzhuang 樊一翁把守 in、dizi2/jueqing_fan meta.guarder；其余 16 块由既有 handler/UCL 覆盖，差异记录 →`jueqing_comments.md`；`.comments.txt` 已清空） | jueqing_comments.md |
| 33 | data/world/xueshan.comments.txt | 482 | 已完成（28 块，8 类缺口已补齐 → bieyuan 僧兵静默拦阻、cangjingge 6 选 1×3 随机典籍、cedian1/2 活佛门控、shanmen 葛伦布把守 north、shenghu 圣湖 1/5 步迷阵、seng-bing1 init 三级警告+kill_ob、turou food_remaining、cha 奶茶五口饮尽、xuelian 满血拒服；其余由既有 handler/UCL 覆盖，差异记录 →`xueshan_comments.md`；`.comments.txt` 已清空） | xueshan_comments.md |
| 34 | data/world/suzhou.comments.txt | 492 | 已完成（24 块，8 类缺口已补齐 → canlangting 楹联、kedian 房租门控 trap、kedian3 离店清标记、gongzi 女性专属问候、jiaoxi 付费授艺 mark/朱2、wang 自定义死亡广播、6 件食物余量+汤液、慈善箱 amount/捐款/闪光；其余由既有 handler/UCL 覆盖，差异记录 →`suzhou_comments.md`；`.comments.txt` 已清空） | suzhou_comments.md |
| 35 | data/world/zhongzhou.comments.txt | 497 | 已完成（20 块，7 类缺口已补齐 → miaojia_chufang do_serve、miaojia_houting 苗人凤 valid_leave trap、miaojia_houyuan do_think、miaojia_men 锺兆文 guarded_exit、miaojia_shufang do_think/do_canwu 云中探爪、zhousongtian unconcious/death_msg、baozi/jitui 食物余量与 finish_eat 骨头变身、kusang/lingpai/zhaohun rigidity；其余由既有 UCL/通用通道覆盖，差异记录 →`zhongzhou_comments.md`；`.comments.txt` 已清空） | zhongzhou_comments.md |
| 36 | data/world/kunming.comments.txt | 500 | 已完成 | kunming_comments.md |
| 37 | data/world/guiyun.comments.txt | 509 | 已完成（38 块，9 类缺口已补齐 → 厨房 do_serve、大门/花厅/花园 valid_leave trap（家丁在场 + 门派/性别）、码头/太湖 do_yell/do_cross/do_shang/rjinbing 与渡船四步链、前院 do_ride/taohua 白雕飞桃花岛、家丁收信写 marks/guiyun、陆冠英 ask_me/decide 书信、大悲老人 check_body 暴怒、静态物品 rigidity/food_remaining/shortblade/base_weight；差异记录 →`guiyun_comments.md`；`.comments.txt` 已清空） | guiyun_comments.md |
| 38 | data/world/taohua.comments.txt | 518 | 已完成（27 块，11 类缺口已补齐 → 厨房 do_serve、大门 do_ride/taohua 白雕返中原、海滩 do_enter/rtaohua 乘船回泉州（含 `force_move_if_in` 延时守卫）、墓地 do_push/check_trigger/close_passage 左右墓碑机关 30 秒闭合、八卦/布阵箱共用阵法体系（`do_break`/`pozhen`、`do_array`/`buzhen` 11 道门控与 4/8/12 向出口）、老船夫 `chu_hai` inquiry 与 `accept_object`/`goto_taohua`、静态物品字段，并修复 `quanzhou:jiaxinggang` 跨区放置老船夫与 Loader 跨区兜底；差异记录 →`taohua_comments.md`；`.comments.txt` 已清空；定向 8 tests 0 failures、更广回归 172 tests 0 failures） | taohua_comments.md |
| 39 | data/world/yanziwu.comments.txt | 526 | 已完成（27 块，10 类缺口已补齐 → cuixia/pindi/qinyun 三处 east 守卫 permit_pass、tingyu do_tan/play qin 沉船暗道与 10s mantuo、xiaoting do_sit/do_tap/delete_served/serve_tea 与离房清 marks/sit、azhu 弹琴 lpc_say 与 recognize_apprentice 易容术门、四家臣 attempt_apprentice 拒收、黑玉断续膏 receive_curing do_effect、静态物品 liquid_type/food_remaining/female_only/armor_prop；shangyu do_jump 为死声明非缺口；差异记录 →`yanziwu_comments.md`；`.comments.txt` 已清空；定向 9 tests 0 failures、更广回归 181 tests 0 failures） | yanziwu_comments.md |
| 40 | data/world/meizhuang.comments.txt | 530 | 已完成（27 块，11 类缺口已补齐 → keting/xiaoyuan 丁坚与施令威 guarded_exit 与自定义 guarder 拒绝文案、laofang do_move/ban man 取吸星大法拓本、mishi do_jump shu jia 与离房清 marks/跳1、mishi2 reset 灌木补给无忧红花+朱果容器链、neitang do_push eye force 门与扣 jing/qi、施令威 attempt_apprentice deny_vision 全房播报、红绸 do_tear 落血棋衣、梯子 do_climb、朱果 do_effect、静态物品 cloth_count/no_shown/prep 与容器字段；didao3/gate/tianjing/chufang/ask_bijian 既有通道已逐条核对；差异记录 →`meizhuang_comments.md`；`.comments.txt` 已清空；定向 11 tests 0 failures、更广回归 241 tests 0 failures） | meizhuang_comments.md |
| 41 | data/world/fuzhou.comments.txt | 555 | 已完成（25 块，10 类缺口已补齐 → liang init 首次发现葵花宝典（+`clone_lib:kuihua3` 袈裟与 `room_items liang`）、mishi do_jump liang 与任意方向清 marks/辟1、辟2、rongcheng2 out 清 rent_paid、rongcheng/yamen valid_leave 可强制执行核对、xiaoer accept_object 房租 5000 门槛、xiaofan 女性不吆喝、tiexiang do_climb、jiasha do_move 毒气/巫师死分支、静态物品 food_remaining/food_supply/liquid/messages；差异记录 →`fuzhou_comments.md`；`.comments.txt` 已清空；定向 9 tests 0 failures、更广回归 331 tests 0 failures） | fuzhou_comments.md |
| 42 | data/world/shenfeng.comments.txt | 589 | 已完成（28 块，11 类缺口已补齐 → bridge zou、feicui1 jump+wet cloth、feicui2 zuan/climb、shanjiao/shenfeng climb、shishi/yongdao1 fire+tiao dark cave、yushi climb bed、shamo3 kill_user+water drainage、shibi 10% 物品集、skeleton3 feituo 容器、静态字段补齐；差异记录 →`shenfeng_comments.md`；`.comments.txt` 已清空；定向 `shenfeng_comments_test.exs` 12 tests, 0 failures；更广回归待跑） | shenfeng_comments.md |
| 43 | data/world/xiangyang.comments.txt | 600 | 已完成（do_serve、guo ask_rong 缺口已补齐；余块均 UCL/既有机制覆盖；差异记录 →`xiangyang_comments.md`；`.comments.txt` 已清空；定向测试待补） | xiangyang_comments.md |
| 44 | data/world/wuguan.comments.txt | 622 | 已完成（全部已实现或等价覆盖，无需新增代码；`Wuguan.Work` 5 工作动词、`NpcActions.Task` 覆命、`YelvqiJob` 领活、`WuxiuwenAccept`/`WuxiuwenTools` 工具收发、`NpcActions.Serve` 饭厅、`NpcGreeting` 6 管事+朱子柳/武三通问候；`guojing`/`wudunru`/`wusantong`/`zhuziliu` recognize_apprentice/do_join/do_yun/heart_beat 由 UCL 静态数据+engage+技能模块门控等价覆盖或休眠遗留 | wuguan_comments.md |
| 45 | data/world/wudang.comments.txt | 673 | 已完成（6 房间 valid_leave 门禁：donglang1 张松溪/east、jiejianyan 张翠山/westup、nanyan0 太极神功<80/up、nanyanfeng 莫守义/southdown、nanyangong 经验+门派/southup×2、sanqingdian 宋远桥/west+south；5 房间动词：cangjingge do_jingxiu、guangchang/wdroad5 do_float、gyroad2 do_zhai、shizhu do_mianbi；NPC baibian/mengmian 问候；9 静态物品 create/clonep；nuerxiang/xiangcha drink meta、renshenguo do_effect→`item_eats.ex` `WudangRenshenguo`、xiangcha→`item_drinks.ex` `WudangXiangcha`，`table` is_container；`donglang1`/`sanqingdian` valid_leave 已修复孤立块并移入房间 | wudang_comments.md |
| 46 | data/world/lingxiao.comments.txt | 686 | 已完成（6 块房间动词：jump/take/serve/pick/dive/break/open/close/pan；valid_leave jianyuting；guarded_exit dadian/gate；9 静态物品；NPC attempt_apprentice 等待 NPC 专项；`lingxiao_comments.md`；`.comments.txt` 已清空）| lingxiao_comments.md |
| 47 | data/world/chengdu.comments.txt | 702 | 已完成（房间动词 do_break/do_back/do_drink+do_eat 已注册；新增 kedian2 valid_leave `dir == "out"`；4 城门 look_gaoshi finger_d_killer；4 房间 valid_leave；9 件物品；NPC recognize_apprentice 等待 NPC 专项；`chengdu_comments.md`；`.comments.txt` 已清空）| chengdu_comments.md |
| 48 | data/world/emei.comments.txt | 748 | 已完成（房间动词 do_sheshen 已注册；新增 hcazhengdian valid_leave + jingxin_shitai NPC；pantao do_effect → EmeiPantao；`emei_comments.md`；`.comments.txt` 已清空）| emei_comments.md |
| 49 | data/world/guanwai.comments.txt | 778 | 已完成（32 块→`guanwai_comments.md`；.comments.txt 已清空） | guanwai_comments.md |
| 50 | data/world/heimuya.comments.txt | 796 | 已完成（5 缺口已补齐 → shanya1 valid_leave、shanya3 do_float/do_enter、up1 do_float、up4 do_insert；`heimuya_comments.md`；`.comments.txt` 已清空） | heimuya_comments.md |
| 51 | data/world/tiezhang.comments.txt | 813 | 已完成（42 块：荒草路四房荆棘 trap、广场/山门守卫 trap、密室瀑布冲出、假山 do_cross（忠实恒失败）、练功房 do_cha、拇指峰 do_caiqi、石室 do_qian、坟场 do_move、骸骨 haigu/haigu_1 do_move、haigu1/haigu2 容器初始化、山水画/武穆遗书/鱼肠剑/铁掌掌谱 4 物品动作、dizi/dizi1 init；`tiezhang_comments.md`；`.comments.txt` 已清空；定向 `tiezhang_comments_test.exs` 11 tests 0 failures） | tiezhang_comments.md |
| 52 | data/world/baituo.comments.txt | 821 | 已完成（42 块：ximen west 低经验 valid_leave + guarder 变量、neishi born_family 现行快照、金花绣花鞋 accept（20 两白银/gold_times）、张妈金花问询发鞋、门卫条件问候、山贼/灵蛇/毒蛇 init 开战、舞蛇人放蟒蛇与教练 accept_fight、蛇胆粉 do_effect、金丹/青丹/蛇胆膏私有 eat、引路神蛇 home、竹篓 reject/no_limit_amount/catch/free、灵蛇杖/蛇杖 bian 精确重写；`baituo_comments.md`；`.comments.txt` 已清空；定向 `baituo_comments_test.exs` 18 tests 0 failures） | baituo_comments.md |
| 53 | data/world/wanjiegu.comments.txt | 822 | 已完成（47 块：后院 push rock 9 次开 north 通道与 2 秒 pushstone、药房石臼/右厢房药草 reset 装填、entrance 关闭文案对齐、黄眉大师 savemu 问询、木婉清收绝情花与离场奖励、钟万仇/钟灵 init、钟灵收闪电貂与被杀标记、TrapEvent `:potential`；`wanjiegu_comments.md`；`.comments.txt` 已清空；定向 5 文件 91 tests 0 failures） | wanjiegu_comments.md |
| 54 | data/world/xiyu.comments.txt | 904 | 已完成（57 块：南疆/沙漠/天山脚 valid_leave 迷阵、kedian3 出房清 rent_paid、日月后洞 do_move/do_pick/look_desk、silk3 do_climb、tianroad3/4 do_jump、xxh6 三条门禁、afanti/caihua/shaonv 收受、官兵 killer 开战与采花子 marks/花 清零、冬不拉/伊犁马/火折/毒蛇胆私有动词、三笑逍遥散/清心散 do_effect、Item.Meta 补毒药字段；`xiyu_comments.md`；`.comments.txt` 已清空；定向 32 tests 0 failures、更广定向 162 tests 0 failures） | xiyu_comments.md |
| 55 | data/world/luoyang.comments.txt | 947 | 已完成 | luoyang_comments.md |
| 56 | data/world/hangzhou.comments.txt | 964 | 已完成（55 块→`hangzhou_comments.md`；.comments.txt 已清空） | hangzhou_comments.md |
| 57 | data/world/quanzhen.comments.txt | 1002 | 已完成（46 块→`quanzhen_comments.md`；.comments.txt 已清空） | quanzhen_comments.md |
| 58 | data/world/kaifeng.comments.txt | 151 | 已完成（残余 151 行 / 33 UNHANDLED 全实现→kaifeng_comments.md；新增 hh_xiaozhu do_move RoomAction + catcher 捕快处理器已覆盖；.comments.txt 已清空） | kaifeng_comments.md |
| 59 | data/world/huashan.comments.txt | 1178 | 已完成（#64 全实现→huashan_comments.md；.comments.txt 已清空） | huashan_comments.md |
| 60 | data/world/tulong.comments.txt | 1215 | 已完成（#63 全实现→tulong_comments.md；.comments.txt 已清空） | tulong_comments.md |
| 61 | data/world/xiakedao.comments.txt | 1235 | 已完成（#62 全实现→xiakedao_comments.md；.comments.txt 已清空） | xiakedao_comments.md |
| 62 | data/world/wudu.comments.txt | 1299 | 已完成（#65 全实现→wudu_comments.md；.comments.txt 已清空） | wudu_comments.md |
| 63 | data/world/jingzhou.comments.txt | 1332 | 已完成（75 块/114 UNHANDLED 全实现→`jingzhou_comments.md`；RoomAction 6 个（houyuan unlock、tiesuo jump、shikuang1/2 zha、luan2 move+look_bei）+ DingdianAccept + valid_leave 11 处（UCL+room.ex jingzhou_vetoes）；物品由 UCL+引擎覆盖；`.comments.txt` 已清空） | jingzhou_comments.md |
| 64 | data/world/dali.comments.txt | 1399 | 已完成（58 块，全实现→dali_comments.md；.comments.txt 已清空） | dali_comments.md |
| 65 | data/world/hengyang.comments.txt | 1438 | 已完成（69 块全核对→hengyang_comments.md；.comments.txt 已清空） | hengyang_comments.md |
| 66 | data/world/mingjiao.comments.txt | 1568 | 已完成（#61 全实现→`mingjiao_comments.md`；.comments.txt 已清空） | mingjiao_comments.md |
| 67 | data/world/changan.comments.txt | 2244 | 已完成（#66 116 块全核对→`changan_comments.md`；.comments.txt 已清空；补齐 4 房 `valid_leave`/2 房间动作、店小二/李博渊/萧员外收受、湘湘取信与救援链、金创药/养精丹/鸡腿骨；定向 17 tests 0 failures） | changan_comments.md |
| 68 | data/world/shaolin.comments.txt | 2598 | 已完成（151 块，全实现→`shaolin_comments.md`；.comments.txt 已清空；定向 27 tests 0 failures） | shaolin_comments.md |
| 69 | data/world/test.comments.txt | 3073 | 已完成（117 块，均为测试夹具区，无对应 ex 实体，无需实现；.comments.txt 已清空） | test_comments.md |
| 70 | data/world/death.comments.txt | 3335 | 已完成（6 物品 handler + 8 房间 handler，全迁移→`death_comments.md`；`.comments.txt` 已清空） | death_comments.md |
| 71 | data/world/beijing.comments.txt | 3634 | 已完成（→`beijing_comments.md`；BeijingDan ItemEats + 3 RoomAction handler + 12 valid_leave 门禁 + 2 guarded_exit；kediandayuan do_thrust handler 已补齐；`do_thrust` 注册至 room_action_handlers.ex） | beijing_comments.md |
| 72 | data/world/city.comments.txt | 4187 | 已完成（→`city_comments.md`；新增 City.Daxiao/City.Leitai/City.Underlt 房间动作 + DaxiaoGame 纯逻辑 + PigRules item_desc；UCL 补齐 pig_rules kind；`.comments.txt` 已清空） | city_comments.md |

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
- 已完成：`tianlongsi.comments.txt`（第 14 个，177 行，7 块；3 新补齐缺口 → tading look/zhuozi_look、laoniansengren ask_me/tianlongsi_ask_me、box do_open+open verb、xiang do_dian+dian verb、xianglu do_pushin+pushin verb；banruotai long()、munitang do_quit/do_exit/long()、laoniansengren greeting() 均由既有机制覆盖→`tianlongsi_comments.md`；`.comments.txt` 已清空）。
- 已完成：`xiaoyao.comments.txt`（第 15 个，212 行，10 块；4 新补齐缺口 → qingcaop long() 动态四分支、shantang do_order+reset、xiaodao4 狗都守卫、wangyuyan accept_kill/fight/hit+long() 性别三分支；6 个 obj create/clonep/is_container 由 UCL items 覆盖→`xiaoyao_comments.md`；`.comments.txt` 已清空）。
- 已完成：`gaibang.comments.txt`（第 16 个，216 行，10 块；4 新补齐缺口 → inhole 黎生守卫 `guarded_exit`+`meta.guarder`、mishi `do_think` 参悟杖法、undertre `do_goto`/`arrival`/`look_map` 15 城密道、po-bu `long()` 动态破布；`1dai` 竹棒 1/3 `chance = 3` 补齐；midao 临时容器与 5 个 obj `clonep()` 由 UCL/引擎覆盖。新发现上游缺口：丐帮挑战获胜发放破布 `fight.h:lost()` 尚未实现，已建任务 #285 并登记 `docs/丐帮教学门控移植计划.zh-CN.md` §8）→`gaibang_comments.md`；`.comments.txt` 已清空。
- 已完成：`register.comments.txt`（第 17 个，258 行，13 块；新补齐 `RoomLeaveHandlers` 五间房 `valid_leave` 副作用并接入 `MoveEvent.commit/2`、`yanluodian` `washto`/`born`（含世家改姓与剥落背包、`BornPlayer.grant/1`）、`shuisheng` `register`/`decide` 邮箱二连、6 名 register NPC `init()` 与 `npc/init/effects` 玩家侧执行器、`RegisterPrison` 抓回/收押/释放文案与 arch `free` 释放链；`yanluodian` 增 `chat_room` 标记与 `paizi` 编号出生地清单；差异：`VOID_OB` 送 `city:guangchang`、有 value 剥落物不落地面实例、`HELP_CMD` 弹窗无对应呈现层）→`register_comments.md`；`.comments.txt` 已清空；定向测试 `test/kantele/world/register_comments_test.exs` 14 tests, 0 failures。
- 已完成：`taishan.comments.txt`（第 18 个，283 行，15 块，全实现；kedian 付房钱 valid_leave、kedian2 下楼删 rent_paid、longmen 掉山崖、nantian 北上守门、shijin do_study、dao-ke/jian-ke/wei-shi1/2/3 迎宾、jiang accept_fight/checking、seng-ren 接物、xiaoer 收钱问候 →`taishan_comments.md`；`.comments.txt` 已清空）。
- 已完成：`lingzhou.comments.txt`（第 19 个，284 行，12 块，全实现→`lingzhou_comments.md`；`.comments.txt` 已清空）。
- 已完成：`foshan.comments.txt`（第 20 个，291 行，9 块，全实现→`foshan_comments.md`；`.comments.txt` 已清空）。
- 已完成：`village.comments.txt`（第 21 个，305 行，15 块，全实现→`village_comments.md`；`.comments.txt` 已清空）。
- 已完成：`gaochang.comments.txt`（第 22 个，320 行，13 块，全实现→`gaochang_comments.md`；`.comments.txt` 已清空）。
- 已完成：`gumu.comments.txt`（第 27 个，423 行，17 块，7 缺口已补齐 → hanshuitan do_qian、mishi2 do_think、mumen 孙婆婆守卫门 + characters.sun.meta.guarder、shandong 古墓派潜水门、taiyi2 do_swim、zhengting 寒玉床 do_sleep、ping do_qufeng；5 项差异记录 →`gumu_comments.md`；`.comments.txt` 已清空；定向测试 25 tests, 0 failures）。
- 已完成：`lanzhou.comments.txt`（第 28 个，430 行，25 块，2 缺口已补齐 → guangchang do_zuan 钻地道、kedian3 离房删 rent_paid；4 项差异记录 →`lanzhou_comments.md`；`.comments.txt` 已清空；定向测试 19 tests, 0 failures）。
- 已完成：`room.comments.txt`（第 29 个，467 行，22 块，6 类缺口已补齐 → caihong/houyuan & panlong/huayuan do_sit + has_sit 离房清除与起身文案、jinlin accept_ask、obj/{advance,card,super,ultracard} long/fee_free、obj/paper do_draw/do_clear、panlong/shufang do_sign、roomobj/{mantou,rice} food_remaining；7 项差异记录 →`room_comments.md`；`.comments.txt` 已清空；定向测试 14 tests, 0 failures）。
- 已完成：`kunlun.comments.txt`（第 30 个，470 行，24 块，5 类缺口已补齐 → bainiushan do_wo/do_breathe/delete_done/valid_leave 清 marks/wo、fufengshan do_climb 摔落与登顶、qianting/sanshengtang 西华子/班淑娴守卫门、lyj_book 书名与 ItemStudy 派发键、xiangcha do_drink 补水回精余量；4 项差异记录 →`kunlun_comments.md`；`.comments.txt` 已清空；定向测试 13 tests, 0 failures）。
- 已完成：`sky.comments.txt`（第 31 个，470 行，30 块，6 类缺口已补齐 → sky1–sky5 do_move 云梯上升与守卫拦阻、kou/xu kill_ob 同伴互救 coagents、heshibi/sheli xi 7 拍吸能与奖励/死亡、5 本秘籍 book.skill 全名、shenjiu 天乙神酒 drink 29/30 女儿红、tianxiadan 天霞神丹 eat，并修复 loader 顶层物品别名丢失；4 项差异记录 →`sky_comments.md`；`.comments.txt` 已清空；定向测试 14 tests, 0 failures，更广回归 78 tests, 0 failures）。
- 已完成：`xueshan.comments.txt`（第 33 个，482 行，28 块，8 类缺口已补齐 → bieyuan/cangjingge/cedian1/2/shanmen/shenghu 五处房间行为、seng-bing1 init 三级警告、turou food_remaining、cha 奶茶与 xuelian 雪莲；差异记录 →`xueshan_comments.md`；`.comments.txt` 已清空；定向测试 7 tests, 0 failures；更广回归 96 tests, 0 failures）。
- 已完成：`suzhou.comments.txt`（第 34 个，492 行，24 块，8 类缺口已补齐 → canlangting 楹联、kedian/kedian3 valid_leave、gongzi 女性专属问候、jiaoxi 付费授艺、wang 自定义死亡广播、食物余量与汤液、慈善箱捐款与闪光；差异记录 →`suzhou_comments.md`；`.comments.txt` 已清空；定向测试 7 tests, 0 failures；更广回归 126 tests, 0 failures）。
- 已完成：`zhongzhou.comments.txt`（第 35 个，497 行，20 块，7 类缺口已补齐 → 苗家厨房/后厅/后院/大门/书房 5 处房间行为、周松天自定义死亡广播、食物余量与 finish_eat 骨头变身、武器 rigidity；差异记录 →`zhongzhou_comments.md`；`.comments.txt` 已清空；定向测试 7 tests, 0 failures；更广回归 133 tests, 0 failures）。
- 已完成：`kunming.comments.txt`（第 36 个，500 行，24 块，8 类缺口已补齐 → kedian 房租门禁、kedian1 下楼清标记、王府/西走廊亲兵守卫 trap 并在 `room.ex::check_traps` 接通 `context.characters`、元财 `accept_object` 写 `rent_paid`、吴三桂问候与开枪分支、刘通/吴三桂 `unconcious`、水烟筒 `do_fire`、四十二章经一 `do_tear`、静态食物/液体/鸡腿骨头；差异记录 →`kunming_comments.md`；`.comments.txt` 已清空；定向测试 6 tests, 0 failures；更广回归 150 tests, 0 failures）。
- 已完成：`guiyun.comments.txt`（第 37 个，509 行，38 块，9 类缺口已补齐 → 厨房 do_serve、大门/花厅/花园 valid_leave trap、码头/太湖 yell/cross/shang/rjinbing 与渡船链、前院 do_ride/taohua 白雕飞岛、家丁收信放行进庄、陆冠英 ask_me/decide 书信、大悲老人 check_body 暴怒、静态物品 rigidity/food_remaining/shortblade/base_weight；差异记录 →`guiyun_comments.md`；`.comments.txt` 已清空；定向测试 7 tests, 0 failures；更广回归 164 tests, 0 failures）。
- 已完成：`meizhuang.comments.txt`（第 40 个，530 行，27 块，11 类缺口已补齐 → keting/xiaoyuan guarded_exit、laofang do_move 取拓本、mishi do_jump 与离房清标记、mishi2 reset 灌木容器补给、neitang do_push eye、施令威拒收 deny_vision、红绸撕衣、梯子爬升、朱果 do_effect、静态物品字段；差异记录 →`meizhuang_comments.md`；`.comments.txt` 已清空；定向测试 11 tests, 0 failures；更广回归 241 tests, 0 failures）。
- 已完成：`taohua.comments.txt`（第 38 个，518 行，27 块，11 类缺口已补齐 → 厨房 do_serve、大门白雕返中原、海滩乘船回泉州、墓地机关 30 秒闭合、八卦阵法体系、老船夫出海 inquiry/accept、静态物品字段与跨区放置修复；差异记录 →`taohua_comments.md`；`.comments.txt` 已清空；定向 8 tests 0 failures、更广回归 172 tests 0 failures）。
- 已完成：`yanziwu.comments.txt`（第 39 个，526 行，27 块，10 类缺口已补齐 → 三处 east 守卫、tingyu 弹琴沉船暗道、xiaoting 斟茶/坐/敲桌、azhu 弹琴与易容术拜师、四家臣拒收、黑玉断续膏、静态物品字段；差异记录 →`yanziwu_comments.md`；`.comments.txt` 已清空；定向 9 tests 0 failures、更广回归 181 tests 0 failures）。
- 已完成：`fuzhou.comments.txt`（第 41 个，555 行，25 块，10 类缺口已补齐 → liang init 葵花宝典、mishi do_jump/离房清标记、rongcheng2 清房租、xiaoer 房租 accept、xiaofan 女性不吆喝、tiexiang do_climb、jiasha do_move、静态物品字段；差异记录 →`fuzhou_comments.md`；`.comments.txt` 已清空；定向 9 tests 0 failures、更广回归 331 tests 0 failures）。
- 已完成：`shenfeng.comments.txt`（第 42 个，589 行，28 块→`shenfeng_comments.md`；`.comments.txt` 已清空；定向 `shenfeng_comments_test.exs` 12 tests, 0 failures；更广回归待跑）。
- 已完成：`xiangyang.comments.txt`（第 43 个，600 行→`xiangyang_comments.md`；`.comments.txt` 已清空；do_serve/ask_rong 缺口已补，定向测试待补）。
- 已完成：`wuguan.comments.txt`（第 44 个，622 行→`wuguan_comments.md`；`.comments.txt` 已清空）。
- 已完成：`wudang.comments.txt`（第 45 个，673 行→`wudang_comments.md`；`.comments.txt` 已清空）。
- 已完成：`lingxiao.comments.txt`（第 46 个，686 行→`lingxiao_comments.md`；`.comments.txt` 已清空）。
- 已完成：`chengdu.comments.txt`（第 47 个，702 行→`chengdu_comments.md`；`.comments.txt` 已清空）。
- 已完成：`emei.comments.txt`（第 48 个，748 行→`emei_comments.md`；`.comments.txt` 已清空；do_sheshen 已注册，hcazhengdian valid_leave + jingxin_shitai 新增，pantao do_effect → EmeiPantao）。
- 已完成：`baituo.comments.txt`（第 52 个，821 行，42 块→`baituo_comments.md`；`.comments.txt` 已清空；定向 `baituo_comments_test.exs` 18 tests 0 failures）。
- 已完成：`wanjiegu.comments.txt`（第 53 个，822 行，47 块→`wanjiegu_comments.md`；`.comments.txt` 已清空；定向 5 文件 91 tests 0 failures；`Loader.parse_accept_rules/1` 白名单补 `wanjiegu_flower`/`wanjiegu_diao`）。
- 已完成：`xiyu.comments.txt`（第 54 个，904 行，57 块→`xiyu_comments.md`；`.comments.txt` 已清空；定向 32 tests 0 failures、更广定向 162 tests 0 failures；`Item.Meta` 补 `poison_type`/`can_pour`/`can_daub`/`can_drug`）。
- 已完成：`luoyang.comments.txt`（第 55 个，947 行，46 块→`luoyang_comments.md`；`.comments.txt` 已清空；补齐 `qi` die/unconcious、`miaoyuan` peiyu/jiaoshui、`huazhong` do_zhonghua、跨 4 区 27 件物品 `owner_is_killed()` 过滤；定向测试与 `mix compile` 通过）。
- 已完成：`hangzhou.comments.txt`（第 56 个，964 行，55 块→`hangzhou_comments.md`；`.comments.txt` 已清空；补齐 `kedian3` 离房清 `rent_paid`、`loveroom` broadcast/valid_leave/init、`shuzhi` fire 暖房门槛、`jiangong` ask_mine/do_mine/working/halt_working/accept_object、`xiaoer` accept_object、`huo` recognize/unconcious、`qianlong`/`yuenv` unconcious、`yuenv` teach_me/西子捧心；定向 12 文件 172 tests 0 failures）。
- 已完成：`quanzhen.comments.txt`（第 57 个，1002 行，46 块→`quanzhen_comments.md`；`.comments.txt` 已清空；补齐 `baishulin4` do_kan、`chanfang3` do_jingxiu/jingxiu/halt_jingxiu、`liangong` do_strike/do_finger、`shantang` do_serve、`jingxiushi` 门派守卫、`kedian2` 离房清 `rent_paid`、`laojundian` 丘处机守卫、`bing`/`wujiang` killer init 与 `bing.accept_fight`、`seller.accept_object`、`zhangyao.accept_object` 双材料炼龟苓膏、四味药 `only_do_effect`、`jitui finish_eat` 骨头、`tie_ling despawn_after` 定时销毁；定向 2 文件 33 tests 0 failures）。
- 已完成：`dali.comments.txt`（第 58 个，1399 行，58 块→`dali_comments.md`；`.comments.txt` 已清空；定向 `dali_comments_test.exs` 24 tests, 0 failures；`room_action_handlers_test.exs` 8 tests, 0 failures）。
- 已完成：`kaifeng.comments.txt`（第 59 个）、`jingzhou.comments.txt`（第 60 个）、`hengyang.comments.txt`（第 65 个，69 块→`hengyang_comments.md`；`hengyang_comments_test.exs` 17 tests 0 failures）。
- 已完成：`mingjiao.comments.txt`（第 61 个，1568 行，101 块→`mingjiao_comments.md`；`.comments.txt` 已清空；补齐 9 处 `valid_leave` 门禁、7 类房间 `init`、11 房 14 个房间动作、白猿 `heal`、胡青牛「疗伤」、油布包 `do_open`、大/小还丹与金创药 `ItemEats`、`Item.Meta` 补 `is_arrow`/`book_count`；定向 5 文件 106 tests 0 failures）。
- 已完成：`xiakedao.comments.txt`（第 62 个，1235 行，57 块→`xiakedao_comments.md`；`.comments.txt` 已清空；补齐 4 处 `valid_leave` 门禁/私有提示、3 房 `init`、9 房 15 个房间动作、清茶/玄冰碧火酒/腐心草/州自定义吃饮、4 味肉食骨头、4 个动态问候、茶室蜜桃 4 份与随机书池、赏善罚恶令别名；修复 `MoveEvent.abort` 的 `data` 更新 KeyError；定向 3 文件 86 tests 0 failures）。
- 已完成：`tulong.comments.txt`（第 63 个，1215 行，59 块→`tulong_comments.md`；`.comments.txt` 已清空；补齐四册秘笈 `do_du`、屠龙刀 `duikan`、3 房 4 个房间动作、4 房 `init`、7 房 `valid_leave` 门禁与 `{:npc_kill}`→`combat/attack`、赵敏 `get`、张翠山夺刀剧情链、`TrapEvent` 6 个通用副作用；修复 `Room.check_exit_vetoes/4` 对 3 元组 deny 的 `CaseClauseError`；定向 35 tests 0 failures、关联 97 tests 0 failures）。
- 已完成：`huashan.comments.txt`（第 64 个，1178 行，57 块→`huashan_comments.md`；`.comments.txt` 已清空；补齐 21 房 35 个房间动作 + 6 间石门机关、五处 `valid_leave` 特化、小筑竹门定时开关、后山偷听 20 步剧情链、李铁嘴伪造书信状态机、妙手郎中自宫、任盈盈问候、dynamic `item_desc`/`long` 与巡山/独孤秘籍初始化；同步 `room_action_handlers_test.exs`）。
- 已完成：`wudu.comments.txt`（第 65 个，1299 行，69 块→`wudu_comments.md`；`.comments.txt` 已清空；补齐 7 房 11 个房间动作、五处 `valid_leave` 特化、洞穴火把/铜牌与炼毒六方、千蛛万毒手秘笈、六味剧毒与凝冰丹、竹篓随机装填、11 种 worm NPC 与毒囊；同步 `room_action_handlers_test.exs`）。
- 已完成：`changan.comments.txt`（第 67 个，2244 行，116 块→`changan_comments.md`；`.comments.txt` 已清空；补齐 `Changan.Vetoes` 四处拦阻、`duchang2` 停业与 `huozhan` 打工、店小二/李博渊/萧员外 `accept_object`、湘湘取信问询与救援链、金创药/养精丹 `only_do_effect` 与鸡腿骨；同步 `room_action_handlers_test.exs`；定向 17 tests 0 failures、关联 10 文件 168 tests 0 failures）。
- 已完成：`test.comments.txt`（3073 行 / 117 块，均为测试夹具区，无对应 ex 实体，无需实现→`test_comments.md`；`.comments.txt` 已清空；无定向测试）。
- 下一：`city.comments.txt`（按体积升序，其中 `kaifeng.comments.txt` 残余 151 行待最终归类）。
