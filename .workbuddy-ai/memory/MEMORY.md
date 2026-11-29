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
- UG-05 真缺口63；#913/#914/#916/#917/#919/#924/#925/#926/#928/#929/#935/#936/#953/#954/#961/#963/#964/#965/#966/#967/#968/#969/#970/#971/#972/#973/#975/#976/#977/#978/#979/#980/#981/#982/#983/#984/#985/#1024/#1025/#1026/#1027/#1028/#1034/#1035 闭。116
- 下一指针：先查 TaskList 确认 UG-05 下一个真缺口，继续同协议推进。
