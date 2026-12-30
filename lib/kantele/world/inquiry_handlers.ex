defmodule Kantele.World.InquiryHandlers do
  @moduledoc """
  数据驱动问询（inquiry）的**玩家侧**效果分发。

  与 `Kantele.World.NpcActionHandlers`（NPC 私有动词）同构：UCL 的 inquiry
  值写成 map 时，`kind` 指定玩家侧处理模块；NPC 侧 `NpcAskEvent` 只负责把
  `kind` / 配置 / 当前库存回执给玩家进程，真正落库与渲染在玩家进程完成。

  新增 kind 时在 `@handlers` 注册即可，无需改 `NpcAskEvent`。
  """

  @handlers %{
    "give_item" => Kantele.World.InquiryHandlers.GiveItem,
    "hire_helper" => Kantele.World.InquiryHandlers.HireHelper,
    "message_sort" => Kantele.World.InquiryHandlers.MessageSort,
    "counter_perform" => Kantele.World.InquiryHandlers.CounterPerform,
    "teleport_service" => Kantele.World.InquiryHandlers.TeleportService,
    # #831 天地会 ask_tuihui：party/party_name 门控 + 退会清理 party/rank/level。
    "tiandihui_quit" => Kantele.World.InquiryHandlers.TiandihuiQuit,
    "smith_job" => Kantele.World.InquiryHandlers.SmithJob,
    # d/city/npc/smith.c ask_back()：血刀弟子「血海无边」密道回中原。
    "city_smith_back" => Kantele.World.InquiryHandlers.CitySmithBack,
    # d/beijing/npc/*.c ask_weiwang()：8 名北京 NPC 查询「威望/江湖威望」。
    "weiwang" => Kantele.World.InquiryHandlers.Weiwang,
    "yelvqi_job" => Kantele.World.InquiryHandlers.YelvqiJob,
    "wuxiuwen_tools" => Kantele.World.InquiryHandlers.WuxiuwenTools,
    "hostile" => Kantele.World.InquiryHandlers.Hostile,
    "jobs_job" => Kantele.World.InquiryHandlers.JobsJob,
    # A-5-i 监工 ask_transit()：石料/铜矿石押运领活链。
    "transit_job" => Kantele.World.InquiryHandlers.TransitJob,
    # A-5-c C4：北京领赏（康熙 ask_reward 殿试链；御前侍卫传送链为 C5 并入）。
    "beijing_reward" => Kantele.World.InquiryHandlers.BeijingReward,
    # A-5-b：平一指/书童/厨娘的 ask_job() 领活链（按 profile 分流）。
    "job_ask" => Kantele.World.InquiryHandlers.JobAsk,
    "sect_master_grant" => Kantele.World.InquiryHandlers.SectMasterGrant,
    # #1634 东方不败 ask_kuihua：性别门 + 两段 call_out 演示链 + 技能替换。
    "dongfang_kuihua" => Kantele.World.InquiryHandlers.DongfangKuihua,
    "sect_master_teach_skill" => Kantele.World.InquiryHandlers.SectMasterTeachSkill,
    "sect_master_unlock_perform" => Kantele.World.InquiryHandlers.SectMasterUnlockPerform,
    "meizhuang_riyue" => Kantele.World.InquiryHandlers.MeizhuangRiyue,
    "tonsure" => Kantele.World.InquiryHandlers.Tonsure,
    # #853 峨嵋九名师太共用 tobebonze.h ask_for_join：同门/class/性别三门 + pending。
    "emei_tonsure" => Kantele.World.InquiryHandlers.EmeiTonsure,
    # #857 灭绝师太「还俗」ask_for_quit：同门/未出家门 + pending/quit_bonze。
    "emei_quit_bonze" => Kantele.World.InquiryHandlers.EmeiQuitBonze,
    # #877 任我行「比剑/剑法」ask_bijian 决斗：五门条件门 + 八路剑法叙事 + kill_ob。
    "ask_bijian" => Kantele.World.InquiryHandlers.AskBijian,
    # #855 李明霞「上山/back」带人传送 + 回程定时器。
    "emei_li_back" => Kantele.World.InquiryHandlers.EmeiLiBack,
    # UG-05 #911 桃花岛冯默风 ask_learn/ask_me 带人过桃花阵（含 can_learn/huang/count 门）。
    "taohua_guide" => Kantele.World.InquiryHandlers.TaohuaGuide,
    # UG-05 #911 黄药师 ask_leave 离岛（桃花岛弟子拒绝 / 其余玩家送海边）。
    "taohua_leave" => Kantele.World.InquiryHandlers.TaohuaLeave,
    "born_family_reply" => Kantele.World.InquiryHandlers.BornFamilyReply,
    # #1634 当前门派双分支纯文本问询（胡逸之 ask_me）。
    "family_reply" => Kantele.World.InquiryHandlers.FamilyReply,
    # 少林打铁僧 ask_qiao：marks/问过老乔 一次性问答。
    "shaolin_ask_qiao" => Kantele.World.InquiryHandlers.ShaolinAskQiao,
    "wudang_jiuyang" => Kantele.World.InquiryHandlers.WudangJiuyang,
    "luohan_zhen" => Kantele.World.InquiryHandlers.LuohanZhen,
    "npc_item_grant" => Kantele.World.InquiryHandlers.NpcItemGrant,
    # #1688 陆高轩「秘籍」：book_count 库存门 + 门派门 + 随机发放手法/步法
    "shenlong_secret_book" => Kantele.World.InquiryHandlers.BookGrant,
    "herb_seller" => Kantele.World.InquiryHandlers.HerbSeller,
    "learn_mark" => Kantele.World.InquiryHandlers.LearnMark,
    "npc_reply" => Kantele.World.InquiryHandlers.NpcReply,
    # #949 小昭五问：LPC say()/command("say"/"sigh"/"nod") 房间广播
    "lpc_say" => Kantele.World.InquiryHandlers.LpcSay,
    # #29 d/room/npc/jinlin.c::accept_ask：任意话题同一句房间广播
    "jinlin_ask" => Kantele.World.InquiryHandlers.JinlinAsk,
    "xiaoyao_zhihuan" => Kantele.World.InquiryHandlers.XiaoyaoZhihuan,
    "xueshan_tonsure" => Kantele.World.InquiryHandlers.XueshanTonsure,
    "xueshan_midao" => Kantele.World.InquiryHandlers.XueshanMidao,
    "xueshan_lun" => Kantele.World.InquiryHandlers.XueshanLun,
    "xuedao_midao" => Kantele.World.InquiryHandlers.XuedaoMidao,
    "xuedao_dao" => Kantele.World.InquiryHandlers.XuedaoTreasure,
    "xuedao_book" => Kantele.World.InquiryHandlers.XuedaoTreasure,
    "xuedao_tonsure" => Kantele.World.InquiryHandlers.XuedaoTonsure,
    # #994 丐帮简长老「青竹令」：门派/经验/袋数/动态贡献/已有/冷却六门
    "gaibang_qingzhu" => Kantele.World.InquiryHandlers.GaibangQingzhu,
    # #1000 林朝英「玉女心经」口诀：师父姓名/已授标记/技能 180 三门 + nod/vision
    "gumu_xinjing" => Kantele.World.InquiryHandlers.GumuXinjing,
    # #1001 杨过「黯然销魂掌」：已会/性别/sadly/人格/int/str/内力/内功/拳脚/武学十门
    "gumu_teach_sad" => Kantele.World.InquiryHandlers.GumuTeachSad,
    # #813 QUEST_D->accept_ask("历练"/"历炼"/"锻炼") 通用门派历练流程；
    # 与 #955 张无忌任务 spec 登记的 "quest" 是两套机制，不可合并。
    "quest_lilian" => Kantele.World.InquiryHandlers.QuestLilian,
    "quest" => Kantele.World.InquiryHandlers.Quest,
    # 神龙教老船夫：出海（chu_hai）
    "shenlong_chuanfu" => Kantele.World.InquiryHandlers.ShenlongChuanfu,
    # 天龙寺老年僧人 ask_me：查 marks/ask_temp2，置 marks/ask_temp3，回黑影/胡说文案。
    "tianlongsi_ask_me" => Kantele.World.InquiryHandlers.TianlongsiAskMe,
    "guiyun_ask_me" => Kantele.World.InquiryHandlers.GuiyunAskMe,
    # #38 桃花岛老船夫「出海」：门派免资费直航 / 其余索一两金子
    "taohua_chu_hai" => Kantele.World.InquiryHandlers.TaohuaChuHai,
    # #43 襄阳郭靖 ask_rong：query_int>=30 托付送信桃花岛
    "ask_rong" => Kantele.World.InquiryHandlers.XiangyangAskRong,
    # #52 白驼山张妈「金花」：inquiry_state.shoe 门 + 发绣花鞋
    "zhangma_hua" => Kantele.World.InquiryHandlers.BaituoZhangma,
    # #53 万劫谷黄眉大师「救人/救木婉清/help」：段延庆在场则缠斗
    "wanjiegu_savemu" => Kantele.World.InquiryHandlers.WanjieguMonkSavemu,
    # #56 杭州监工 ask_mine()：六道门 + 逐字领活文案（d/hangzhou/npc/jiangong.c）
    "hangzhou_mine_job" => Kantele.World.InquiryHandlers.HangzhouMineJob,
    # #56 越女 teach_me()：女性/已会/身法/轻功四门 + 授 yuenv-jian 10 级
    "yuenv_teach_me" => Kantele.World.InquiryHandlers.YuenvTeachMe,
    # #61 胡青牛「疗伤」：明教弟子受伤才服丸回满（2 秒延时）
    "mingjiao_hu_heal" => Kantele.World.InquiryHandlers.MingjiaoHuHeal,
    # #64 华山李铁嘴「伪造」：say + write + set_temp("marks/李", 1)
    "huashan_teller_forge" => Kantele.World.InquiryHandlers.HuashanTellerForge,
    # #66 湘湘「信/父亲/letter/家」：四道门 + 发家书
    "changan_xiangxiang_letter" => Kantele.World.InquiryHandlers.ChanganXiangxiangLetter
  }

  @doc "按 `kind` 查处理模块；未知 kind 返回 nil（静默忽略）"
  def lookup(kind) when is_binary(kind), do: Map.get(@handlers, kind)
  def lookup(_), do: nil
end
