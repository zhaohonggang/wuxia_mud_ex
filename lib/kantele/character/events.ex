defmodule Kantele.Character.Events do
  @moduledoc false

  use Kalevala.Event.Router

  alias Kalevala.Event.ItemDrop
  alias Kalevala.Event.ItemPickUp
  alias Kalevala.Event.Message
  alias Kalevala.Event.Movement
  alias Kantele.Character.AgeEvent
  alias Kantele.Character.ChannelEvent
  alias Kantele.Character.CombatEvent
  alias Kantele.Character.DetachEvent
  alias Kantele.Character.EmoteEvent
  alias Kantele.Character.ExpellEvent
  alias Kantele.Character.SayEvent
  alias Kantele.Character.StaticQuestEvent
  alias Kantele.Character.TellEvent
  alias Kantele.Character.SchemeStepEvent
  alias Kantele.Character.ShaolinCallbackEvent
  alias Kantele.Character.ClosedStepEvent
  alias Kantele.Character.NewsAutoNoticeEvent
  alias Kantele.Character.SuicideStepEvent
  alias Kantele.Character.TempClearEvent
  alias Kantele.Character.MetaPatchEvent
  alias Kantele.Character.SkyXiStepEvent
  alias Kantele.Character.LandscapeRewardEvent
  alias Kantele.Character.TrapEvent
  alias Kantele.Character.VisionEvent
  alias Kantele.Character.WhisperEvent

  scope(Kantele.Character) do
    module(DelayedEvent) do
      event("commands/delayed", :run)
    end

    module(ExerciseEvent) do
      event("exercise/tick", :tick)
    end

    # LPC `clone/user/user.c::update_age()` 的 heart_beat 驱动：玩家进程自投递，
    # 累积 mud_age/age（文庙生日祝福依赖）。NPC 进程不需要跑年龄心跳。
    module(AgeEvent) do
      event("character/age_tick", :tick)
    end

    # LPC newsd.c::auto_notice：离线新闻定时提醒（角色进程自投递）
    module(NewsAutoNoticeEvent) do
      event("character/news_auto_notice", :step)
    end

    # LPC suicide.c::slow_suicide：15 秒自杀倒计时的 callback busy 等价物
    # （会话态 + 角色进程自投递；必须注册在玩家首个 scope，见 N6 路由坑）
    module(SuicideStepEvent) do
      event("character/suicide_step", :step)
    end

    # #30 白牛山 do_breathe 的 call_out("delete_done", 5, me) 延迟清 temp
    module(TempClearEvent) do
      event("character/temp_clear", :call)
    end

    # #58 NPC 侧 checking 回调跨进程改玩家 meta.temp / meta.title
    module(MetaPatchEvent) do
      event("character/meta_patch", :call)
    end

    # #31 何氏壁 / 魔尊舍利 call_out("xiqu1".."xiqu7", me) 吸能 7 拍链
    module(SkyXiStepEvent) do
      event("character/sky_xi_step", :step)
    end

    module(ConditionEvent) do
      event("poison/apply", :apply)
      event("condition/tick", :tick)
      # NPC 侧 clear_condition("killer") 等具名清除，须在宿主进程执行。
      event("condition/clear", :clear_named_event)
    end

    module(RespirateEvent) do
      event("respirate/tick", :tick)
    end

    module(JingzuoEvent) do
      event("jingzuo/wakeup", :wakeup)
    end

    module(EffectEvent) do
      # 通用角色副作用（房间进程判定 -> 角色进程执行，见 Kantele.Character.EffectEvent）
      event("character/effects", :run)
    end

    module(TrapEvent) do
      # 出口陷阱副作用（房间进程判定 -> 角色进程执行，见 Kantele.Character.TrapEvent）
      event("trap/effect", :run)
    end

    module(ShaolinCallbackEvent) do
      # 少林延时 call_out 链（戒律院三连审 / 松林陷阱 / 乔三槐苏醒）
      event("shaolin/callback", :run)
    end

    # LPC adm/daemons/event/*.c：景观事件奖励/传闻须在角色进程内落盘。
    module(LandscapeRewardEvent) do
      event("character/landscape_reward", :run)
    end

    # A-5-i 下游：工匠收货奖励（LPC worker-wang/liu heart_beat 的 pay/bonus）。
    module(TransitDeliveryEvent) do
      event("transit/delivery", :run)
    end

    module(TeleportEvent) do
      # 外部进程强制位移（LPC `ob->move(room)`：NPC 老鸨踢人出门）
      event("character/teleport", :run)
    end

    module(RestoreEvent) do
      # 外部进程发起的「从数据库存档重载自身运行态」（LPC restore 核心语义）
      event("character/restore", :run)
    end

    # Task #8 W2：immortal/admin 命令必须走目标进程自更新，不能在命令进程里
    # 直接改别人 vitals/inventory。
    module(AdminRecoverEvent) do
      event("admin/recover", :run)
    end

    module(AdminGiveItemEvent) do
      event("admin/give-item", :run)
    end

    # Task #8 W3：kickout 同样必须走目标 Foreman 进程，由目标自己落盘并断线。
    module(AdminKickoutEvent) do
      event("admin/kickout", :run)
    end

    # Task #4 T5：捕快 catch_ob 的落狱链（move/vitals/conditions/unconcious）。
    module(CatcherCaptureEvent) do
      event("catcher/capture", :run)
      event("catcher/no_fight", :run_no_fight)
    end

    # 屠人场 daemon → 玩家进程（LPC PK_D 的 override/init/reward 等价）
    module(PkdEvent) do
      event("pkd/enter", :enter)
      event("pkd/teleport", :teleport)
      event("pkd/notice", :notice)
      event("pkd/kickout", :kickout)
      event("pkd/restore", :restore)
      event("pkd/check_out", :check_out)
      event("pkd/check_quit", :check_quit)
      event("pkd/reward", :reward)
    end

    module(ShopEvent) do
      event("shop/list-result", :list_result)
      event("shop/buy-result", :buy_result)
    end

    module(QuestEvent) do
      event("quest/turnin-request", :turnin_request)
      event("quest/report", :report)
      event("quest/ask-result", :ask_result)
      event("quest/cancel-result", :cancel_result)
      # LPC killed.c:505-510 die()：动态师门目标被击杀 → 打 quest/notice = "die"
      event("quest/target-killed", :target_killed)
      # LPC questd.c 师门任务逾期 → 清 quest + 注销 QuestTarget
      event("quest/expired", :expired)
    end

    # LPC QUEST_D 静态任务：NPC 只转发 ask，玩家侧完成 doReward/doAssign。
    module(StaticQuestEvent) do
      event("quest/static-ask", :ask)
    end

    module(FamilyEvent) do
      event("family/result", :result)
      # #744 LPC call_out("do_recruit", 2, ob) 的到期回调
      event("family/recruit-delayed", :recruit_delayed)
    end

    # Task #4 T6：punishd.c::family_punish 无惩罚者门派的直接清理分支。
    module(FamilyPunishClearEvent) do
      event("family/punish_clear", :run)
    end

    module(DetachEvent) do
      event("family/detach-result", :detach_result)
      event("family/detach-outcome", :detach_outcome)
    end

    # 师父（玩家）逐出弟子：房间校验后把惩罚投递到弟子自己的角色进程
    module(ExpellEvent) do
      event("family/expell-apply", :expell_apply)
    end

    # 少林辈分晋升（#633–#635）玩家侧回执。
    module(ShaolinPromotionEvent) do
      event("shaolin_promotion/give", :give)
      event("shaolin_promotion/duel-result", :duel_result)
      event("shaolin_promotion/fight-started", :fight_started)
    end

    # 被背着的**玩家**收到「已被人带走」通知（LPC `ob->move(...)` + `ob->revive()`）。
    # NPC 走 NonPlayerEvents 的同名注册。
    module(CarryEvent) do
      event("characters/taken_by_ouyangke", :taken_by_ouyangke)
      event("characters/ouyangke_sob", :sob)
    end

    module(GiveEvent) do
      event("characters/give", :receive)
      event("give/result", :result)

      # 跟随者/随从转让（Task #1297）：target 收到跟随者后设置 leader 并回执，赠与人从 meta.followers 移除
      event("characters/give_character", :receive_character)
      event("give_character/result", :result_character)

      # 背着的人交给 NPC（LPC give.c 角色对象分支）：赠与人从 meta.carrying 移除
      event("give_character_object/result", :result_character_object)
      event("xiaoer/process_give", :xiaoer_process_give)
      event("forge/accept", :forge_accept)
      event("forge/refund", :forge_refund)
      # 干将的私有提示（`tell_rules` 的 tell_object）
      event("forge/notice", :forge_notice)

      # 转世献丹回执（地藏王进程 → 玩家进程，销毁精元丹 + 传送无间道）
      event("reborn/give-jingyuandan", :reborn_give_jingyuandan)
      # 锁阳丹药引回执（阎罗进程 → 玩家进程，收四味药引 + 置位已解）
      event("suoyangdan/give-ingredient", :suoyangdan_give_ingredient)

      # 炼丹房小童收草药回执（小童进程 → 玩家进程，四道门 + 经验/潜能奖励）
      event("liandan/caiyao", :liandan_caiyao)

      # 猎人收捕兽夹回执（猎人进程 → 玩家进程，置位 marks/hunter 放行捕猎教学）
      event("hunter/give-trap", :hunter_give_trap)

      # 觉远大师收「楞伽经」回执（NPC 进程 → 玩家进程，置位 can_learn/jiuyang-shengong/shaolin）
      event("shaolin_lengjia/give", :shaolin_lengjia_give)

      # 少林三老收黑索/赐物回执（NPC 进程 → 玩家进程，移除实例并提示「甚好，甚好。」）
      event("shaolin_du/destruct-item", :shaolin_du_destruct_item)

      # 昆仑何足道收还两极剑回执（NPC 进程 → 玩家进程，销毁实例 + 嫡传/非嫡传分文案）
      event("kunlun/liangji_return", :kunlun_liangji_return)
      # 武修文收还工具回执（武修文进程 → 玩家进程，落 mark/还了）
      event("wuxiuwen/returned", :wuxiuwen_returned)

      # 侠客岛黄衣使者收雇金回执（NPC 进程 → 玩家进程，销毁钱币 + 生成随从）
      event("xiakedao/rent_return", :xiakedao_rent_returned)
      # 大宗师绝招 quest 回执（独孤九剑残本 / 九阴真经上下册）
      event("ultra/give-item", :ultra_give_item)
      # #834 王维扬收引荐信/厚背紫金刀回执（信件 inline 授天刀八势）
      event("zhenyuan/wangweiyang_accept", :zhenyuan_wangweiyang_accept)
      # #914 鸠摩智收六脉神剑谱回执（skybook 计数 → 满 10 授火焰刀）
      event("jiumozhi/book_accepted", :jiumozhi_book_accepted)

      # #992 洪七公配偶链：授配偶 xianglong-zhang + improve_skill（NPC 进程 → 配偶进程）
      event("hongqigong/spouse_grant", :hongqigong_spouse_grant)
    end

    module(EnterWorldEvent) do
      # 无间道 entering_world 动画步进（玩家侧，Reborn.trigger + Teleport）
      event("character/entering_world_step", :entering_world_step)
    end

    module(HellZhenEvent) do
      # 十八层地狱 call_out 链（玩家侧；阎罗 ask 转世 起链后逐层推进）
      event("character/hell_zhen_step", :step)
    end

    module(DongfangKuihuaEvent) do
      # #1634 东方不败 ask_kuihua 演示链（玩家侧 call_out）
      event("character/dongfang_kuihua_step", :step)
    end

    module(MirrorEvent) do
      event("mirror/give", :give_result)
    end

    module(MazeEvent) do
      event("maze/enter", :enter)
    end

    module(NpcScriptEvent) do
      event("npc/give", :give_result)
      event("npc/learn", :learn_result)
      event("npc/faction", :faction_result)
      event("npc/perform", :perform_result)
      event("npc/register_summon", :register_result)
      event("npc/inquiry", :inquiry_result)
    end

    module(AssistEvent) do
      event("assist/request", :request)
    end

    module(StealEvent) do
      event("steal/result", :result)
    end

    module(SleepEvent) do
      event("sleep/wakeup", :wakeup)
    end

    module(SwearEvent) do
      event("swear/request", :request)
      event("swear/pending", :pending)
      event("swear/joined", :joined)
      event("swear/cancelled", :cancelled)
    end

    module(BrothersEvent) do
      event("brothers/broken", :broken)
    end

    module(SmashEvent) do
      event("character/smitten", :smitten)
    end

    module(EngageEvent) do
      event("engage/propose", :propose)
      event("engage/pending", :pending)
      event("engage/joined", :joined)
      event("engage/cancelled", :cancelled)
      event("engage/divorced", :divorced)

      # #1005a LPC combatd.c 配偶死亡 static/sadly 累加（死者进程 → 在线配偶进程）
      event("engage/spouse-death", :spouse_death)
    end

    module(LeagueEvent) do
      event("league/joined", :joined)
      event("league/removed", :removed)
      event("league/dismissed", :dismissed)
      event("league/grant", :grant)
    end

    module(CutEvent) do
      event("cut/result", :result)
    end

    module(FollowEvent) do
      event("follow/set-leader", :set_leader)
      event("follow/register", :register)
      event("follow/unregister", :unregister)
      event("follow/move", :move)
      event("follow/no_follow", :no_follow)
    end

    module(TeamEvent) do
      event("team/invite-request", :invite_request)
      event("team/accept", :accept)
      event("team/refuse", :refuse)
      event("team/declined", :declined)
      event("team/set", :set_team)
      event("team/disband", :disband)
      event("team/kicked", :kicked)
      event("team/member-left", :member_left)
      event("team/talk", :talk)
      event("team/formation", :formation)
      event("team/swear", :swear)
      event("team/xp-share", :xp_share)
      # team swear 完整状态机（LPC swear.c）
      event("team_swear/pending", :swear_pending)
      event("team_swear/request", :swear_request)
      event("team_swear/right", :swear_right_pending)
      event("team_swear/refuse", :swear_refuse_pending)
      event("team_swear/joined", :swear_joined)
      event("team_swear/declined", :swear_declined)
      event("team_swear/cancelled", :swear_cancelled)
    end

    module(CombatEvent) do
      event("combat/start", :start)
      event("combat/tick", :tick)
      event("combat/incoming", :incoming)
      event("combat/attacker-cost", :attacker_cost)
      event("combat/perform-incoming", :perform_incoming)
      event("combat/perform-feedback", :perform_feedback)
      event("combat/enemy-died", :enemy_died)
      event("combat/enemy-left", :enemy_left)
      event("hunting/drops", :hunting_drops)
      event("combat/halt", :halt)
      event("combat/yield", :yield)
      event("combat/reject-dead", :reject_dead)
      event("combat/buff-expire", :buff_expire)
      event("combat/respawn", :respawn)
      event("vitals/regen", :regen)
      event("character/revive", :revive)
      event("character/death_stage", :death_stage)

      event(Message, :echo, interested?: &CombatEvent.interested?/1)
    end

    module(FanliangyiEvent) do
      event("array/fanliangyi-dao", :array)
    end

    module(EmoteEvent) do
      event(Message, :echo, interested?: &EmoteEvent.interested?/1)
    end

    module(InventoryEvent) do
      event("inventory/list", :list)
    end

    module(ItemEvent) do
      event(ItemDrop.Abort, :drop_abort)
      event(ItemDrop.Commit, :drop_commit)

      event(ItemPickUp.Abort, :pickup_abort)
      event(ItemPickUp.Commit, :pickup_commit)

      event("item/hide", :hide_commit)
    end

    module(MoveEvent) do
      event(Movement.Commit, :commit)
      event(Movement.Abort, :abort)
      event(Movement.Notice, :notice)
    end

    module(SayEvent) do
      event("say/send", :broadcast)
      event(Message, :echo, interested?: &SayEvent.interested?/1)
    end

    module(VisionEvent) do
      event(Message, :echo, interested?: &VisionEvent.interested?/1)
    end

    module(SkillsEvent) do
      event("skills/learn-result", :learn_result)
    end

    module(TellEvent) do
      event("tell/send", :broadcast)
      event(Message, :echo, interested?: &TellEvent.interested?/1)
    end

    module(WhisperEvent) do
      event("whisper/send", :broadcast)
      event(Message, :echo, interested?: &WhisperEvent.interested?/1)
    end

    module(ChannelEvent) do
      event(Message, :echo, interested?: &ChannelEvent.interested?/1)
    end

    module(BiEvent) do
      event("bi/result", :result)
    end

    # 拱猪座位同步：动作 handler 判定，角色进程落地 `temp["pigging_seat"]`
    # （meta 只有本进程能安全修改；见 Kantele.Character.PigEvent）。
    module(PigEvent) do
      event("pig/seat", :seat)
      event("pig/feed_power", :feed_power)
    end

    # 独孤九剑「破气式」no_exert 恢复：战斗进程置位后以 Process.send_after
    # 投递，角色进程落地清除 no_exert 并播报恢复文案（见 Kantele.Character.PoqiEndEvent）。
    module(PoqiEndEvent) do
      event("poqi/end", :poqi_end)
    end

    # 赌场赢钱落地：房间进程结算后发 `casino/payout`，角色进程加扁平铜钱
    # （meta 只有本进程能安全修改；见 Kantele.Character.CasinoPayoutEvent）。
    module(CasinoPayoutEvent) do
      event("casino/payout", :credit)
    end

    # 乞讨结算落地：房间进程裁定后，victim 扣币（beg/debit）、beggar 加币+技能
    # （beg/credit）。meta 只有本进程能安全修改，跨进程事件与 casino/payout 同款。
    module(BegDebitEvent) do
      event("beg/debit", :run)
    end

    module(BegCreditEvent) do
      event("beg/credit", :run)
    end

    module(YitianEvent) do
      event("yitian/result", :result)
    end

    # NPC init() 回执（#1245 庄允城威望写入 + tell；#17 register NPC 私有文案/发物/踢出）。
    module(NpcInitEvent) do
      event("npc/init/weiwang", :weiwang)
      event("npc/init/effects", :effects)
    end
  end
end

defmodule Kantele.Character.IncomingEvents do
  @moduledoc false

  use Kalevala.Event.Router

  scope(Kantele.Character) do
    module(ContextEvent) do
      event("Context.Lookup", :lookup)
    end
  end
end

defmodule Kantele.Character.NonPlayerEvents do
  @moduledoc false

  use Kalevala.Event.Router

  alias Kalevala.Event.Movement
  alias Kantele.NPC.Daoguo
  alias Kantele.NPC.OuyangKe

  scope(Kantele.Character) do
    module(CombatEvent) do
      event("combat/start", :start)
      event("combat/tick", :tick)
      event("combat/incoming", :incoming)
      event("combat/attacker-cost", :attacker_cost)
      event("combat/perform-incoming", :perform_incoming)
      event("combat/perform-feedback", :perform_feedback)
      event("combat/enemy-died", :enemy_died)
      event("combat/enemy-left", :enemy_left)
      event("hunting/drops", :hunting_drops)
      event("combat/halt", :halt)
      event("combat/yield", :yield)
      event("combat/reject-dead", :reject_dead)
      event("combat/buff-expire", :buff_expire)
      event("combat/respawn", :respawn)
      event("vitals/regen", :regen)
      event("character/revive", :revive)
      event("character/death_stage", :death_stage)
    end

    module(FanliangyiEvent) do
      event("array/fanliangyi-dao", :array)
    end

    module(ConditionEvent) do
      event("poison/apply", :apply)
      event("condition/tick", :tick)
      event("condition/apply", :apply_named)
      event("condition/clear", :clear_named_event)
    end

    # Task #4 T5：捕快心跳扫描（LPC zhang.c::scan），由 start_catch 自投递。
    module(CatcherScanEvent) do
      event("catcher/scan", :scan_event)
    end

    module(VoteEvent) do
      event("vote/block", :block)
      event("vote/unblock", :unblock)
      event("vote/notice", :notice)
      event("vote/expired", :expired)
    end

    module(ConditionDownEvent) do
      event("condition/down", :run)
    end

    module(SnowRegionEvent) do
      event("snow/cold", :cold)
    end

    module(FleeEvent) do
      event("room/flee", :run)
    end

    module(MoveEvent) do
      event(Movement.Commit, :commit)
      event(Movement.Abort, :abort)
      event(Movement.Notice, :notice)
    end

    module(SkillsEvent) do
      event("skills/teach", :teach)
      # #879 条件 no_teach 解锁：师父侧 exp 达标后回传 mark，学生侧落盘。
      event("skills/unlock-mark", :unlock_mark)
    end

    module(NpcShopEvent) do
      event("shop/list", :list)
      event("shop/buy", :buy)
      # #967 LPC reset()：NPC 进程定时恢复 inquiry_state 库存。
      event("npc/reset", :reset)
    end

    module(GanjiangEvent) do
      event("forge/handoff", :handoff)
      # 锻造链分步定时（LPC `call_out("work_step_N", ...)`）
      event("forge/step", :step)
    end

    module(ForgingAnswer) do
      event("forge/answer", :answer)
    end

    module(ForgingTimeoutEvent) do
      # LPC `moye.c time_out`：报价 30 秒未付款 → 退料退款
      event("forge/quote_timeout", :quote_timeout)
      # LPC `ganjiang.c waiting`：起名阶段超时 → 催prompt / 销毁不退款
      event("forge/waiting", :waiting)
    end

    module(NpcAskEvent) do
      event("characters/ask", :call)
      event("quest/ask", :call)
      event("quest/cancel", :call)
      event("npc/inquiry_consume", :inquiry_consume)
      # #875 黑白子 ask_qipan 发放后 NPC 自补一把棋盘（LPC new + move + wield）。
      event("npc/replenish", :replenish)
      # A-5-i 双儿 ask_go() 成功后 NPC 进程内改名 / 改 id / 改 long。
      event("npc/rename", :rename)
    end

    # A-5-c C4：NPC 侧瞬移（康熙 ask_reward 门 1 的 move("/d/beijing/hg")，
    # kangxi.c:94；玩家进程无法代移 NPC，经事件发回 NPC 进程自移）。
    module(NpcGotoEvent) do
      event("npc/goto", :call)
    end

    # 收受端：玩家把物品交给 NPC（对应 LPC accept_object / 通用收受）。
    # 之前 NPC 事件路由里没有 `characters/give`，房间转发的赠送事件被静默丢弃，
    # 赠与者因 `assign(:prompt, false)` 收不到任何回执 → 体感「give 没反应 / 无日志」。
    # 这里只挂收受端 `:receive`；回执类（give/result、hunter/give-trap 等）由玩家
    # 侧 Kantele.Character.Events 处理，NPC 侧不需要。
    # 跟随者/随从转让收受端（Task #1297）：NPC 作为新领袖收到跟随者转让请求，设置 leader 并回执
    module(GiveEvent) do
      event("characters/give", :receive)
      event("characters/give_character", :receive_character)
      # 背着的人交给 NPC（LPC give.c 角色对象分支 / accept_object）
      event("characters/accept_character", :accept_character)
    end

    # 被背着的角色收到「已被人带走」通知（LPC `ob->move(...)` + `ob->revive()`）：
    # 落 sex 计数、复活、传送到目标房间、必要时改 chat_msg。
    module(CarryEvent) do
      event("characters/taken_by_ouyangke", :taken_by_ouyangke)
      event("characters/ouyangke_sob", :sob)
    end

    # 欧阳克 `do_back()` 定时回调（LPC `call_out("do_back", 10 + random(10))`）
    module(OuyangKe) do
      event("npc/ouyangke_do_back", :do_back)
    end

    # #1492 道果修理链：道果自己记 generation token，木人进程落地 damaged/fight_times。
    module(Daoguo) do
      event("npc/daoguo_repair", :repair_state)
    end

    module(NpcCutEvent) do
      event("characters/cut", :call)
    end

    module(NpcFamilyEvent) do
      event("family/apprentice", :apprentice)
      event("family/detach", :detach)
      event("family/detach-cancel-notice", :detach_cancel_notice)
    end

    module(FamilyPunishClearEvent) do
      event("family/punish_clear", :run)
    end

    module(CoagentEvent) do
      event("coagent/help", :help)
      event("coagent/finish", :finish)
    end

    module(WanderEvent) do
      event("room/wander", :run)
    end

    module(InvasionEquipEvent) do
      event("invasion/equip", :call)
    end

    module(CallOutEvent) do
      event("npc/call-out", :run)
    end

    module(SchemeStepEvent) do
      event("character/scheme_step", :step)
    end

    module(ClosedStepEvent) do
      event("character/closed_step", :step)
    end

    module(BiEvent) do
      event("bi/begin", :begin_event)
    end

    module(YitianEvent) do
      event("yitian/begin", :begin_event)
    end

    # 少林辈分晋升（#633–#635）NPC 侧：give 回执 + accept_fight 起 checking 轮询。
    module(ShaolinPromotionEvent) do
      event("shaolin_promotion/give-result", :npc_give_result)
      event("shaolin_promotion/accept-fight", :accept_fight)
    end

    # 大宗师评价（ultra.h）：NPC 侧 2 拍评级 + 玩家侧试招/评级回执。
    module(UltraEvent) do
      event("ultra/accept-fight", :accept_fight)
      event("ultra/fight-result", :fight_result)
      event("ultra/rank-result", :rank_result)
      event("ultra/init", :clear_intent)
    end

    # #816 阿紫 accept_kill 给鼎分支：NPC 进程落 set("swmuding", 0) + give。
    module(XingXiuAziEvent) do
      event("xingxiu_azi/revoke-swmuding", :revoke_swmuding)
    end
  end
end
