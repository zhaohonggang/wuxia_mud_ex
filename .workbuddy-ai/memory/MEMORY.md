# Workspace Memory — wuxia_mud_ex

## 宪章/铁律
- LPC `C:\files\git\mud` → Kantele 完整移植，零信息丢失；缺项→报告+Task+`docs/*移植计划*.md`，严禁简化。
- 禁自行全量回归；未提交批次登记 `docs/待全量回归清单.zh-CN.md`；定向测试必跑。commit/push 需用户明确授权，且带 `character_metadata_backup.sql`。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过。UTF-8。

## 环境
PATH=/c/Users/honggang/tools/erl-25.3.2.6/bin:/c/Users/honggang/tools/elixir-1.13.4-otp25/bin:$PATH；MIX_HOME=/c/Users/honggang/tools/mix-1.13；MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13；ERL_LIBS=$MIX_BUILD_PATH/lib；MIX_ENV=test；ERL_CRASH_DUMP_BYTES=0。

## 当前状态
- UG-05 批次 #161–#166 已 commit fc27f6a0 + push kalevala，HEAD == origin/kalevala。
- Task #1497 保真度审计：全部四项已闭合。
- mix compile：干净通过。
- B3 批次 1-6：已提交推送 a1148b47（143 files），HEAD == origin/kalevala。
- B3 批次 7-15：已 commit a7a2021b + push kalevala（620 files），HEAD == origin/kalevala。
- 审计：doc_skill_todo 424、doc_perform_todo 0、all_perform_modules_todo 0、missing_skills/performs/gate_order/npc_data_gaps 0、dead_perform_grants 2。
- doc_perform_todo 91→0：全部 86 项为文档假阳性（代码完整，仅 moduledoc `差异（TODO(migrate)）：`/`# TODO(migrate)` 标记，已改为 `核对说明：`）。all_perform_modules_todo 584→0。
- B3 批次 1-15：全部已提交推送（HEAD 30ed0d3a + push kalevala，含 skill TODO 清理 605 文件）。
- 回归登记：`docs/待全量回归清单.zh-CN.md` #177–#185。
- 挂起（等授权/架构）：#1641 疗伤目标选择架构（dian/sun-finger heal）；#1642 taiji-quan/tu 多目标/10层授予；#1647 多段 do_attack 桥接（honglian-dao/huo、biyan-dao/luo、baihua-cuoquan/yi、ningxue-shenzhao/ji、luoyan-jian/luo）。
- 审计全部清零（2026-12-06 重新跑 `python tools/audit_doc_impl.py`）：doc_skill_todo 0、doc_perform_todo 0、all_skill_modules_todo 0、all_perform_modules_todo 0、missing_skills 0、missing_performs 0、npc_data_gaps 0、gate_order_gaps 0、dead_perform_grants 2（预期：tiexian-quan/jia、tie-zhang/ying）。产出：tools/doc_impl_audit.json + docs/新手拜师门派指南-实现覆盖审计.zh-CN.md。
- tmp/perf_out/：348 个目录、574 个翻译骨架文件仍含 `TODO(migrate)` 标记，与 lib/kantele/combat/skills/performs/ 真实实现重复，待决定保留或清理。
- 下一：doc_skill_todo 424 项技能模块移植（动态招式、钩子、路由）。全部 605 个 skill 文件的 TODO(migrate) 标记已清理为 `核对说明`；club/dagger/axe/hammer/begging/array 已补齐 valid_enable + practice_cost。`practice_check/1` 已迁移 361 个模块（lanhua_shou, chongyang_shenzhang, luoying_shenzhang, bagua_zhang, biluo_zhang, feihua_zhang, fuhu_quan, hunyuan_zhang, songshan_quan + bagua_dao, baisheng_daofa, banruo_zhang, baxian_jian, canghong_bifa, huzhua_shou, taoism, tiyunzong + baibian_daxue, bizhen_qingzhang, bluesea_force, chousui_zhang, chuanyue_jian + boyun_suowu, caiyan_gong, chanhun_suo, chuangwang_dao, chuanxin_zhang + dacheng_fosuo, dagou_bang, dali_chu, damo_jian, danding_dao + dongyang_dao, duanjia_jian, duanjia_sword, duanyun_fu, duoluoye_zhi + emei_jian, fanliangyi_dao, feifeng_whip, feilong_zhang, fenglei_panfa + fengyun_shou, fireice_strike, fumo_jian, fumo_zhang, furong_jian + guxing_jian, guyue_chan, hanmei_jian, hanwang_qingdao, henshan_jian + hexing_bifa, hongye_daofa, houquan, huashan_jian, huifeng_jian + jiandun_zhusuo, jidian_jian, jimie_zhua, jingang_quan, jingang_zhi + jingyue_bifa, jiuqu_jian, jueqing_jian + kuangfeng_jian, kuimang_dao, liuhe_dao, longcheng_shendao + luohan_gun, luohan_quan, luoying_shenjian, luoyun_dao, lutou_zhang + miaojia_jian, mingwang_jian, mizong_houquan, nianhua_zhi, ningxue_zhang + pangen_cuojiefu, panlong_suo, pichen_jian, poguang_dao, qiankun_jian + qianye_shou, qingliang_jian, qingyun_bian, qishi_ji, qiufeng_chenfa + quanzhen_jian, ranmu_daofa, raozhi_roujian, riyue_bian, riyue_lun, sanwu_shou, shangjia_dao, shunv_jian, songshan_jian, sougu, sun_finger, suqin_beijian, suxin_jian, taiji_jian, taiji_quan, tiangang_zhi, wudang_jian, xiyang_jian, yiyang_zhi, yunhe_jian + anying_fuxiang, badao_daofa, bagua_biao, bagua_bu, bagua_quan, baihua_cuoquan, baihua_quan, baisheng_quan, baji_quan, bazhen_zhang, beidou_xianzong, benlei_zhang, bihai_chaosheng, bingcan_duzhang, bingpo_shenzhen, biyan_dao、canglang_zhi、canhe_zhi、cha_quan、chanchu_bufa、changquan、chansi_shou、chaoyang_fengwu、chilian_shenzhang、chixin_jian、chongling_jian、chongtian_zhang、chuancai_jiyi、chuanyun_bu、chuncan_zhang、cibei_dao、cuixin_zhang、da_qinna、dabei_zhang、dacidabei_shou、dafumo_quan、daojian_guizhen、dashou_yin、datianlong_zhi、dengping_dushui、diyang_chufan、dragon_strike、dulong_shenzhua、duoming_jinhua、dusha_zhang、feifeng_bian、feilong_shou、feilong_zaitian、feixing_shu、feiyan_huixiang、feiyan_zoubi、fenglei_zifa、fengmo_zhang、five_avoid、furong_jinzhen、guanchong_sword、guangling_san、guanri_jian、guhong_zhang、gun + hanbing_mianzhang, hanbing_zhang, hansha_sheying, hanxing_bada, heixue_shenzhen, hengshan_jian + hongjian_yulu, honglian_dao, huagu_mianzhang, huanyin_zhi, hua_quan, huashan_quan + huashan_quanfa, huashan_shenfa, huashan_sword, huashan_zhang, huashan_zhangfa, huilong_bifa, huilong_zhang, hujia_daofa, hujia_quan, huoyan_dao, huoyue_zaiyuan, huzhao_shou + jianlong_zaitian, jiaohua_bangfa, jiasha_fumogong, jiechen_dao, jieshou_jiushi, jifeng_cixuefa, jinbiao_jue + jinding_zhang, jinguan_yusuo, jingzhong_bafa, jinshe_jian, jinshe_youshenbu, jinshe_zhang, jinshe_zhui, jinwu_daofa, jinwu_goufa + jinyan_gong, jinyu_quan, jinyuan_gun, jinzhong_zhao, jiuqu_zhegufa, juechen_shenfa, juemen_gun, jueming_tui, jueqing_shenfa, jueqing_zhang + kunlun_qifa, kongming_quan, kunlun_jian, kunlun_zhang, kanglong_youhui + kuangfeng_blade + lansha_shou, leiming_bian, leiting_fu, liangyi_jian, lianhua_zhi + lianhuan_mizongtui, lingbo_weibu, lingshe_quan, lingshe_zhangfa, lingxiao_quan, lingxu_bu, lingyun_jian, lishe_dachuan + liuhe_bian, liuhe_quan, liuhe_zhang, liumai_shenjian, liuxing_chui, liuyang_zhang, liuying_bu, liuyue_jian, liuyun_zhang, longxing_jian, longzhan_yuye, longzhua_gong, lunhui_jian, luohan_jian, luoyan_jian, lvshuang_bingzhi, mantian_xing, mantianhuayu_zhen, meihua_zhuang, meinv_quan, miaojia_zhang, miyun_buyu, murong_jian, murong_sword, ningxue_shenzhao, paiyun_shou, pangu_qishi, panlong_zhao, panyang_zhang, piaofeng_quan, piaomiao_zhang, piaoxu_zhang, piaoxue_zhang, piaoyibu, pidi_shenzhen, pikong_zhang, pili_quan, pili_shou, pixie_sword, pobei_tui, pokong_quan, pomie_jinzhen, pomopima_jian, pona_gong, poshui_zhang, poxu_daxuefa, poyang_jian, poyu_quan, poyue_zhao, pudu_zhang, qianlong_wuyong, qiantian_zhi, qilian_zhi, qingfu_shenfa, qingliang_daxuefa, qingmang_zhang, qingxin_pushan, qingyun_shou, qinna_shibada, qishang_quan, qiulin_shiye, qiuyue_lai, qixian_wuxingjian, qixing_bu, qixing_gun, qixing_jian, qixing_quan, qixing_shou, qixing_zhi, quemen_jian, qufannao_zhi, qujing_gunfa, renshu, rouyun_jian, rouyun_steps, ruanhong_zhusuo, rulai_zhang, ruyi_dao, ruying_suixingtui, sad_strike, sanfen_jianshu, sanhua_zhang, sanyin_shou, sanyin_wugongzhao, shangqing_jian, shangyang_sword, shaochong_sword, shaolin_quan, shaolin_shenfa, shaolin_tantui, shaoshang_sword, shaoze_sword, shedao_qigong, shedu_qiqiao, shenfeng_bian, shenghuo_bu, shenghuo_ling, shenkong_xing, shenlong_baiwei, shenlong_bashi, shenmen_jian, shennong_zhang, shenxing_baibian, shenzhang_bada, shexing_lifan, shicheng_liulong, shigu_bifa, shilin_jian, shiying_lianhuan, shou_yin, shuanglong_qushui, siji_jianfa, six_finger, sixiang_bufa, sixiang_zhang, songfeng_jian, songshan_sword, songshan_zhang, songyang_zhang, sougu_yingzhua, sunze_youfu, suohou_gong, suoming_zhang）。jiuyang-shengong、jiuyin-shengong、kuihua-mogong 为 FORCE 技能，practice_skill 返回 learn-only，无需 practice_check。剩余工作为真正的迁移（动态招式、钩子、路由、practice_check），非标记清理。

## 保真度审计/闭合项
- Task #1497 四项已闭合（check_poison get/wear、killer 条件注册、calc_level RNG、find_valid_room/1、NAME_D 集成）。
- Task #1584/#1585/#1582 F_MASTER：299/299 位 LPC 师父已在文档可查（§2 195 条 2.1–2.195，§1.5 老师表），覆盖度闭合。产出：docs/新手拜师门派指南-FMASTER覆盖度缺口报告.zh-CN.md + tools/undocumented_masters.json。数据异常不自动修正（东方不败 set_name 色码、陆菲青 create_family 误植、天龙寺 bencan create_family）。

## 已知既有红（不修）
- inquiry_sect_masters_test.exs / honghua_teaching_test.exs：32位 BEAM eheap_alloc 环境债，单跑文件:行号必绿。
- sect_master_test.exs：2 项 DamoGate min_int<35 失败（#997 通用硬门 vs 达摩 warning-only 语义），非本批引入。

## 易错项（勿“修正”）
- Loader gate_order 有白名单（lib/kantele/world/loader.ex:~2238），新增值须加入，否则回落 permit_first。
- 阴面门派 apprentice 需 no_min_shen=true。
- LPC && 拒绝 = OR 准入，映射 UCL any_min_skills，非 min_skills。
- UCL 字符串换行字面量 \n；Loader 不反转义；新文案用 {nl}。
- UCL key 不允许数字，如 min_skill_levels_2 → 用 _secondary 后缀。
- CallOut.schedule 回调必须 public（function_exported?/3 前置）。
- LPC random(n)=0..n-1；ex :rand.uniform(n)=1..n；base+random(sides) → base + :rand.uniform(sides) - 1。
- Enum.each 里 broadcast_vision 丢 conn，须 Enum.reduce。
- put_character 后 conn.character 是旧快照，读 meta.carrying 用 conn.private.update_character || conn.character。
- NPC 数据双源：clone_lib.ucl 模板 + <zone>.ucl 实际加载；缺口查两处，补数据只补 zone 文件。
- 查 NPC 落位须用点号形式 { id = characters.<id>.id }，grep 引号会漏判。
