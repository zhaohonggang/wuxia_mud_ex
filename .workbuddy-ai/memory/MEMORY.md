# Workspace Memory — wuxia_mud_ex

## 宪章/铁律
- LPC `C:\files\git\mud` → Kantele 完整移植，零信息丢失；缺项→报告+Task+`docs/*移植计划*.md`，严禁简化。
- 禁自行全量回归；未提交批次登记 `docs/待全量回归清单.zh-CN.md`；定向测试必跑。commit/push 必须明确授权，且带 `character_metadata_backup.sql`。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过。改前 Grep lib/test/docs+LPC；回填 inquiries 后审 diff；战斗属性加断言。UTF-8；旧编码构建期换算，运行时直查。

## 环境
`PATH=/c/Users/honggang/tools/erl-25.3.2.6/bin:/c/Users/honggang/tools/elixir-1.13.4-otp25/bin:$PATH`；`MIX_HOME=/c/Users/honggang/tools/mix-1.13`；`MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13`；`ERL_LIBS=$MIX_BUILD_PATH/lib`；`MIX_ENV=test`；`ERL_CRASH_DUMP_BYTES=0`。

## UCL/loader 坑
- 块内赋值换行无逗号；数组末项无尾逗号；标识符无数字。`teach_skills={max=N gongxian=0}`；`no_teach`: flat=展示/map-unlock=条件/string=拒；负 `cost_gongxian`=LPC +N。
- inquiries `_`→`-` 归一：min_levels/level_deny/level_order/improve_skills/min_skills/min_skills_deny/recruit_skill_order；`min_skill_levels` 不归一。字符串 `"true"` 认可；`min_max_neili` 下界。
- UCL 只 unescape `\"`/`\'`；字面 `\n` 不换行，双反斜杠被拒 → 真实换行用 `{nl}` 在 handler 转（#926）。房间禁裸 `$n/$N`（clone_lib 豁免）；非 object_only 禁同行 `} },`。Windows Python 写 UCL 用 `'wb'`+`\n`。`IO.write` 中文用 `File.write!/2`；无 `Path.join/3`/`File.rm/2`。
- NPC id 是短 uuid；原型用 `meta.zone_id`+name。加载中期 `zone.items`=map，加载后=list；LPC `-`→ex `_`。

## 引擎坑/门序
- 玩家侧回执注册到 `Kantele.Character.Events`（首 router），否则静默未处理。`Conn.publish_message/5` cons 表头 → 多段断言先 reverse；`Conn.prompt/3` 追加提示符。View=`Kantele.Character.CommandView`。
- `message_vision(...,this_player())` 用 `{name}`；respect 用 `{respect}`；`message_sort` 模板原样传。`Room.NameMatch.matches?/2` 不查 alias → `CombatEvent.ally_matches?/2`。`engage/4` 在 `Kantele.World.Room.CombatEvent`，内部 tell_room 要全限定。
- `recruit_gate?/3` 缺省 `permit_first` 成功返 `:ok`；`betrayed_*` 读 `meta.env.detach/betrayer`；无 apprentice 块≠不收徒（仅 teach 要 `deny_all=true`）。recognition 四门：`shen_warn_below/shen_warn_msg`、`literate_deny`、`unknown_skill_deny`、`first_meet_mark|say`。
- apprentice gates：`permit_first,gender_first,lpc_xiaoyao,wuyazi,xuanming,mingjiao,ouyang,meizhuang,taohua,wudang,quanzhen,ren,wudu,gaibang,gumu_yang,honghua_chen,honghua_yu`。grant gates：`lpc_zhenyuan_tian,masterd,kunlun,duan_yideng,duan,emei,meizhuang,jiumozhi_fen/yan,hong,ouyang,quanzhen,ren,honghua`。
- give_item：`master_before_gates` 仅前移师父门；`npc_say`/`silent_success`/`npc_say_intro`/`npc_look_msg`/`give_vision`/`already_npc_say` 缺省关；`improve_skills` 每项一次 +1 不去重。峨眉剃度 `kind="emei_tonsure"`。
- 同 name/arity `defp` 重定义；`rescue`→`rescue_cfg`；`~s(...)` 含 `)` → `~s[...]`。`put_character/2` 只写 `private.update_character`。大测试勿整文件 format。

## 状态/下一指针
- 单一入口 `docs/移植缺口统一执行计划.zh-CN.md`（UG-01→UG-12）；UG-03/04/06/07 全清；#619/39 门派完成；27–54 批随 `8fa6baf6` 提交；55–63 批已实现未提交。
- UG05缺口55（#1020 已代码完成并登记为回归清单第 124 条，Task #1324 已完结）；#738/#741（华山 feng/linghu recognize_apprentice 首授门）已代码完成并登记回归清单第 125 条，Task #738 完结；#913/#914/#916/#917/#919/#924/#925/#926/#928/#929/#935/#936/#953/#954/#961/#963/#964/#965/#966/#967/#968/#969/#970/#971/#972/#973/#975/#976/#977/#978/#979/#980/#981/#982/#983/#984/#985/#1013/#1019/#1024/#1025/#1026/#1027/#1028,34-36 均已代码完成并登记回归清单，等待全量回归授权（#1029 已完结，移出待处理）。
- 华山 recognize 机制：`SectMaster.check_recognize_gate/4` 按 `recognize.profile` 分派（`huashan_feng`/`huashan_linghu`/`hu_cheng`）；新增返回形状 `{:refuse, msg, effects}`（拒绝+副作用，仅 skills_event.teach/2 消费）；`trap/effect` 新增 `{:improve_skill, skill, levels}`。learn_command 需随事件带 `student_temp`。
- no_teach 闭包（#739）：`parse_teach` 第四形状 `{skill={check="..."}}` → `no_teach_check`；`SectMaster.no_teach_check/3` 按 profile（`feng_lonely_sword`）；胡斐三门走既有 `unlock`（mark/min_exp）。`learn_text/2` 支持 `{nl}`。
- 独孤破式（#743）：`unlock_perform/3` 第三参 marks；按 `unlock_types` 首类型判已会、逐类型写 `can_perform/dugu-jiujian/<type>`；`po.ex` 攻击侧传 `learned_types`、目标侧按 type 命中 `ap*2`。
- 收徒名额（#744）：`parse_apprentice` 透传 `apprentice_available/recruit_delay_ms/busy_say/quota_deny`；`FamilyEvent.recruit_delay_result/4` + `recruit_delayed/2`（`family/recruit-delayed`，玩家进程 send_after 等价 NPC call_out）；LPC 拼错键故不递减。
- teach_pfm 随机文案（#748）：`masterd_maxed_text/1`（random(4)，显式 maxed 优先）+ `masterd_success_variants/0`；`SectMasterGrant.success_text/2`（msg2→learned→lpc_masterd random(5)→通用）。现有 111 条均已回填，行为不变。
- 阿大 recognize（#990）：`profile = gaibang_ada`（门派→师父/袋数 OR 门→三剑法白名单→sword 179 上限→temp `can_learn/ada`+两句台词）；`family_beggarlvl/1` 读 `meta.family.beggarlvl`（区别于 env 版）。
- 洪七公 no_teach（#993）：`hong_dagou`（mark/袋数7/侠义80000→三句台词+mark）与 `hong_xianglong`（本帮袋数9/他派 require_mark/侠义80000/已会→18 子技能 set_skill 10 后仍拒绝）；`trap/effect` 新增 `{:set_skill,s,l}`；师父门派名缺失回退 `teach.family`。
- 青竹令（#994）：`InquiryHandlers.GaibangQingzhu`（kind `gaibang_qingzhu`）六门 + 动态贡献 `lvl<=0 ? 100 : lvl*100+200` + 100s 冷却（temp `have_ling`）。
- 已修正既有失败：血刀老祖「密道/血刀/血刀经」测试期望过期（数据早已切真实 handler），改为断言 kind；Task #1333 完成。
- 下一指针：以 TaskList 为准筛选 UG-05 真缺口（华山 #738/#739/#741/#743/#744/#748 已全部完成并登记 #125–#129；桃花岛整批见回归清单 #10，非 #909–#912）。优先处理未登记回归清单的项。
