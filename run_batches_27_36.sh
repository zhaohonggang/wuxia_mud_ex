#!/usr/bin/env bash
# Run regression batches 27-36 sequentially, stopping on first failure/OOM.
set -u
cd C:/files/git/wuxia_mud_ex

COMPOSE="docker compose -f docker-compose.dev.yml run --rm"
ENVS="-e MIX_ENV=test -e TEST_DATABASE_URL=postgresql://postgres:postgres@db:5432/ex_venture_test -e ERL_CRASH_DUMP_BYTES=0"
TEST_CMD="app sh -c 'unset DATABASE_URL; mix test"

# Each batch: a space-separated list of files under test/kantele/world/
declare -A BATCHES
BATCHES[27]="inquiry_handlers_test_3b.exs inquiry_handlers_test_3c.exs inquiry_recruit_int_con_test.exs inquiry_sect_masters_test_1.exs inquiry_sect_masters_test_2.exs inquiry_sect_masters_test_3.exs inquiry_sect_masters_test_4.exs inquiry_sect_masters_test_5.exs"
BATCHES[28]="inquiry_sect_masters_test_6.exs integration_convert_spawn_test.exs integration_wushe_qu_spawn_test.exs interaction_hints_test.exs invasion_record_test.exs item_action_dispatcher_test.exs apply_test.exs item_actions_convert_bian_test.exs item_actions_lonely_book_test.exs item_actions_play_effect_test.exs item_actions_play_test.exs item_actions_read_test.exs item_desc_handlers_test.exs item_eats_death_test.exs item_liquid_test.exs item_missing_definition_test.exs item_open_test.exs item_resolve_test.exs"
BATCHES[29]="item_study_test.exs jingzhou_comments_test.exs jiumozhi_book_accept_test.exs jobs_e2e_test.exs jueqing_comments_test.exs kaifeng_comments_test.exs kickoff_test.exs kunlun_combat_chat_test.exs kunlun_comments_test.exs kunlun_guarder_test.exs kunming_comments_test.exs landscape_event_test.exs lanzhou_comments_test.exs lingxiao_teaching_test.exs loader_test.exs lpc_condition_test.exs lpc_converter_npc_functions_test.exs lpc_converter_room_test.exs luohan_zhen_test.exs"
BATCHES[30]="luoyang_comments_test.exs map_data_test.exs meizhuang_bijian_test.exs meizhuang_comments_test.exs meizhuang_qipan_test.exs meizhuang_yaoqin_test.exs miao_name_gate_test.exs mingjiao_comments_test.exs mingjiao_teaching_test.exs mingjiao_xiaozhao_inquiry_test.exs mirror_daemon_test.exs mirror_zixu_spawn_test.exs mirror_zixu_test.exs murong_teaching_test.exs name_d_test.exs non_recruit_gates_test.exs npc_action_handlers_test.exs catcher_test.exs punisher_test.exs relay_emote_test.exs"
BATCHES[31]="npc_greeting_test.exs npc_init_zhuangyu_test.exs npc_meta_attributes_test.exs npc_prepared_test.exs object_cleanup_test.exs object_clone_test.exs ouyang_give_item_test.exs ouyang_greeting_test.exs ouyang_post_recruit_test.exs ouyang_reset_test.exs ouyang_teaching_test.exs ouyangke_accept_test.exs pig_game_test.exs pill_backfill_test.exs punish_daemon_family_punish_test.exs punish_daemon_generic_punisher_test.exs punish_daemon_test.exs quanzhen_comments_test.exs quanzhen_qiu_guard_test.exs quanzhen_teaching_test.exs quanzhen_zhou_competition_test.exs quanzhen_zone_inquiries_test.exs quanzhou_comments_test.exs quarrys_data_test.exs"
BATCHES[32]="quest_target_npc_test.exs register_comments_test.exs riyue_ren_teaching_test.exs qianting_test.exs shop_request_event_test.exs room_action_dispatcher_test.exs room_action_handlers_test.exs wujiandao_test.exs kaifeng_test.exs room_comments_test.exs room_const_test.exs room_dynamic_exit_test.exs room_event_flag_test.exs room_flags_test.exs room_item_init_shaolin_test.exs room_item_init_test.exs room_look_event_test.exs room_resolve_action_test.exs room_team_swear_test.exs room_test.exs room_water_flag_backfill_test.exs season_event_test.exs sect_master_grant_improve_test.exs sect_quest_test.exs shang_teaching_test.exs shaolin_apprentice_dialogue_test.exs shaolin_comments_test.exs"
BATCHES[33]="shaolin_comments_v2_test.exs shaolin_daoguo_repair_test.exs shaolin_du_accept_test.exs shaolin_recognize_test.exs shaolin_teaching_test.exs shared_npc_rest_test.exs shared_npc_test.exs shenfeng_comments_test.exs signature_npc_test.exs singleton_book_inquiry_test.exs singleton_items_test.exs sky_comments_test.exs snake_init_test.exs snow_region_event_test.exs snow_region_test.exs story_bizhen_test.exs story_challenge_combat_test.exs story_challenge_name_generator_test.exs story_challenge_settlement_test.exs story_challenger_test.exs story_feng_test.exs story_gift_items_test.exs story_gift_test.exs story_guigu_test.exs story_huanyin_test.exs story_lighting_test.exs story_lpc_text_test.exs story_mengzi_test.exs story_player_effect_test.exs story_sanfenjian_test.exs story_sun_test.exs story_test.exs story_water_test.exs"
BATCHES[34]="suzhou_comments_test.exs taishan_comments_test.exs taohua_chen_mei_coagent_test.exs taohua_comments_test.exs taohua_guide_leave_test.exs taohua_huang_no_teach_test.exs tianlongsi_ben_test.exs tianlongsi_jiumozhi_spawn_test.exs tianlongsi_kurong_test.exs tiezhang_comments_test.exs tiezhang_fen_init_test.exs tiezhang_gu_tuition_test.exs tiezhang_gu_zitie_test.exs tiezhang_npc_properties_test.exs transit_delivery_test.exs transit_end_to_end_test.exs trap_bagua_runtime_test.exs trap_bagua_test.exs trap_shaolin_gate_test.exs trap_wuxing_runtime_test.exs trap_wuxing_test.exs tulong_comments_test.exs ultra_and_special_npc_test.exs"
BATCHES[35]="virtual_maze_test.exs w3_object_engine_test.exs wanjiegu_comments_test.exs weather_test.exs weiqi_test.exs wudu_accept_object_test.exs wudu_comments_test.exs wudu_owner_state_test.exs wudu_qianzhu_learn_mark_test.exs wudu_recruit_title_test.exs wudu_reset_test.exs xiakedao_comments_test.exs xiakedao_give_ling_test.exs xiaoyao_guarder_test.exs xiaoyao_item_grant_test.exs xiaoyao_pass_zhenlong_test.exs xiaoyao_zhihuan_test.exs xingxiu_flatter_test.exs xingxiu_swmuding_test.exs xiyu_comments_test.exs xuedao_apprentice_side_effect_test.exs"
BATCHES[36]="xuedao_grant_gate_test.exs xuedao_laozu_accept_test.exs xueshan_comments_test.exs yanziwu_comments_test.exs zhenyuan_family_exception_test.exs zhenyuan_guarder_coagents_test.exs zhenyuan_wangjianying_presence_test.exs zhenyuan_wangweiyang_accept_test.exs zhongzhou_comments_test.exs"

OVERALL_FAIL=0
for n in $(seq 27 36); do
    files="${BATCHES[$n]}"
    echo ""
    echo "########################################################################"
    echo "### BATCH $n : $files"
    echo "########################################################################"
    echo ""
    full_cmd="$COMPOSE $ENVS $TEST_CMD test/kantele/world/$files'"
    echo "Running: $full_cmd"
    echo ""
    eval "$full_cmd"
    rc=$?
    echo ""
    echo "### BATCH $n exit code: $rc"
    if [ $rc -ne 0 ]; then
        echo "### STOPPING: batch $n failed (exit $rc)."
        OVERALL_FAIL=1
        break
    fi
    echo "### BATCH $n PASSED."
done

echo ""
echo "========================================================================"
if [ $OVERALL_FAIL -eq 0 ]; then
    echo "ALL BATCHES 27-36 PASSED."
else
    echo "SOME BATCHES FAILED (stopped at batch $n)."
fi
echo "========================================================================"
exit $OVERALL_FAIL
