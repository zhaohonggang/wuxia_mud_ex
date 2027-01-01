defmodule Kantele.World.NpcActionHandlers do
  @moduledoc """
  NPC `add_action` handler 注册表(P5-1c)。

  LPC NPC 通过 `add_action("verb", "do_*")` 注册自定义动词，handler 是 LPC
  函数名。回填(P5-1a)已把 NPC 的 `init.add_actions` 写入 UCL。本模块负责
  把 **handler 名** 解析为可执行的 Elixir `{module, function}`，由 P5-1c-2
  的对象级分发路由调用。

  ## 注册策略

  registry 是**房间级**：`room_id => %{verb => {module, function}}`。
  `room_id` 为 UCL 房间 id（`zone:key`，重启不变），**不使用**
  `Character.generate_id()`（重启后会变动）。按房间区分，避免不同房间
  同名 NPC 的动词互相干扰。

  ## 注册示例

      @registry %{
        "tulong:huichang_back" => %{
          "yun" => {Kantele.World.NpcActions.Yun, :run}
        }
      }

  ## 安全性(P7)

  未注册的房间/verb 经 `lookup/2` 返回 `{:unimplemented, verb}`，分发路由
  据此给出 `:not_handled` 放行全局命令，**对全局命令零行为影响**。
  仅当某房间某 NPC verb 的 handler 被真正移植并注册后，该动作才被
  拦截激活。

  ## 已注册(P5-1c-3)

  - `yun`：纯输出动作（`arg == "roar"` 广播一条 vision 文案，否则 `return 0`
    放行），零状态变更，四个 NPC 注册了它：
    - 殷素素：tulong:huichang_back、tulong:huichang
    - 赵一伤：tulong:jiulou、tulong:was_dayuan

  - `ride*` 十连：beijing 马童快速旅行（八卦门专属），10 个动词复用
    `Kantele.World.NpcActions.Ride`，注册于 `beijing:majuan`：
    - rideyz, ridedl, rideem, ridefs, ridefz, ridehz, ridesz, ridexy, rideyd, rideyl

  - `bi` / `get`：屠龙刀扬刀立威会场四关（常金鹏/元广波/麦鲸/过三拳），
    `Kantele.World.NpcActions.Bi`，注册于 tulong 会场两房间：
    - tulong:huichang_back、tulong:huichang（bi、get）

  - `yao` 要物三连：黄真（xiangyang:qianzhuang，发商令）/ 田嫂（wudu:chufang，
    发两个蛇肉包子）/ 钱正伦（beijing:bingqi，发兵器护甲）复用
    `Kantele.World.NpcActions.Yao`，按 room_id 分派。钱正伦的共享发放上限依赖
    `Kantele.World.NpcActions.Counters`（按 room_id 计数）。

  - `decide` 二连：陆小凤（guiyun:taihu，发引荐书信）/ 黄真
    （xiangyang:qianzhuang，商业协会入退）复用
    `Kantele.World.NpcActions.Decide`，按 room_id 分派。海公公
    （beijing:dongchang，昏迷红区）由 `Decide` 落地；水笙
    （register:entry，邮箱注册）的 `register` / `decide` 二连已由
    `Kantele.World.NpcActions.RegisterEmail` 落地（#17）。

  - `serve` 二连：梅庄/郭府厨师（`meizhuang:chufang`、`wuguan:guofu_fanting`），
    `Kantele.World.NpcActions.Serve`，两份 LPC 实现逐字相同，复用一份
    handler：身上/地上已有饭+茶 → 拒绝；否则发饭 + 茶。

  - `puzzle` 单连：李瘦辞（`beijing:wenmiao`，`Kantele.World.NpcActions.Puzzle`）：
    外部灯谜 API 无部署 → 仅降级提示（@todo：HTTP 出题 + GIFT_D 奖励）。

  - `join` / `unjoin`：黄真（xiangyang:qianzhuang）商业协会入/退的入口标记
    （落 `want_join` / `want_tuoli`，由同房间 `decide` 消费）。`join` 按 verb
    粒度虽在 survey 死功能排除项内（依据天地会），但黄真分支是活的，此处为
    房间级例外（仅此一间命中）。

  - `task` 单连：耶律齐（`wuguan:guofu_dayuan2`，郭府大院），
    `Kantele.World.NpcActions.Task`：`task ok` 覆命领赏的四个守门分支
    （未领工/活没干完/工期内太快/工具未还）+ 成功路径 @todo（银两/经验/
    潜能发放被 P2/P9 与无银两 item 阻塞，暂只播 NPC 台词）。

  - `txbw` 单连：天下布武使者（`city:wuguan`），`Kantele.World.NpcActions.Txbw`：
    花 5000 gold 存款学 29 种入门武功之一的五级守门（用法/经验/存款/
    清单外/已掌握）+ 成功路径 @todo（`improve_skill` 直升语义与 P9 学习
    系统不匹配，暂静默消费）。

  - `exchange` / `duihuan` 二连（积分兑换，店小二，`city:kedian`）：
    `Kantele.World.NpcActions.Exchange`，整链落地——32 种兑换表、积分
    读写（`PlayerMeta.jifen`）、扣分 + 发物（`Helpers.give_item`）；14 种
    世界数据缺失的礼品落 LPC `!ob` 分支文案（不扣分），数据补齐后自动可兑；
    rumor 频道 @todo。

  - `choose` 单连（宠物店老板，`city:zhujuan`）：`Kantele.World.NpcActions.Choose`，
    驭兽术 < 30 / 未付 `pet/money`（say 报价）两道守门；宠物定制链
    （input_to 四步 + 模板落盘）不可移植，且原世界该分支即不可达
    （无任何文件写 `pet/money`），落静默 @todo。

  - `sign` / `join`（乌老大，`pk:entry`）：`Kantele.World.NpcActions.Sign`
    全链落地 LPC `do_sign`（打招呼/1 万经验门/reject_join/骑马/携人/传送准备室）；
    `Kantele.World.NpcActions.Join` 落地 `do_join`（赛事态拒绝 +
    `PK_D->join_competition` 自由进入随机 PK 房间）。

  - `copy` 二连 / `sew` / `mine` / `move`（打工类守门族，书童
    `guiyun:shufang`、朱熹 `city:shuyuan`、曾柔 `city:garments`、监工
    `guanwai:shichang`）：`Kantele.World.NpcActions.Jobs`；
    `hangzhou:kuangshan` 的 `mine` 由 #56 `Kantele.World.NpcActions.HangzhouMine`
    按 LPC 16 段 switch 精确实现，
    LPC 五份同构 handler（`is_busy` → `job/*` temp → 拒绝/多轮干活）的
    共享守门落地——未领活时按各 NPC 文案拒绝（抄书系广播、监工系渲染），
    多轮 `start_busy` 干活流程 @todo（`ask_job` 未移植，该分支不可达）。

  - `bi` 倚天万安寺四关（`tulong:was_lou4` 何太冲/阿三/阿二/阿大 +
    `tulong:jiulou` 阿大单挑）：`Kantele.World.NpcActions.Yitian`，
    链条守卫（`win_he`/`win_asan`/`win_aer` 击杀标记 + 兵器/空手判定，
    跳过已倒下 NPC）与开场文案完整落地；胜负经 8~10 拍脚本结算
    （`CallOut` → `Down.mark_dead` + `yitian/result` 落标记/广播死亡
    文案）；@todo：倚天剑 `move`/`wield`（物品态 API 缺 + UCL 未把剑
    放进剑架）、阿大倒后鹤笔翁/鹿杖客动态 spawn、窗口内真实击杀无
    `win_*`（战斗死亡钩子属红区）、社交动作 heng/grin/nod/shake
    （`emoted.c` 无定义，原世界即静默）。

  - `duihuan` / `list` 二连（浮云，`changan:qunyulou2`，门贡商人）：
    `Kantele.World.NpcActions.Gongxian`，`fuyun.c` 的 `do_list` / `do_duihuan`
    整链落地——16 项兑换表（编号/门贡单价照抄）、`list` 列宽逐字符对齐、
    门贡扣减 + 发物。乾坤石（编号 7，1500 门贡）由此获得 LPC 里唯一的可重复
    来源；其余 13 种物品本仓世界数据未落库，走「没货」分支且不扣门贡。

  - `kneel` 二连：乾隆（hangzhou:liuhe9，`Kantele.World.NpcActions.Kneel`，
    救驾封赏/踢下六和塔）与清法比丘（shaolin:guangchang1，
    `Kantele.World.NpcActions.ShaolinKneel`，LPC `qing-fa.c do_kneel()` 剃度受戒：
    须先由 `ask 清法 剃度` 置 pending，再跪拜改名/置 class=bonze/清 shen）。
    两处是不同 LPC 函数，handler 内按 room_id + NPC 身份双重校验，互不干扰。

  - `flatter` 单连（xiyu:riyuedong，丁春秋）：`Kantele.World.NpcActions.XingxiuFlatter`
    落地 `ding.c:181-200` 两步拜师的后半段；须先由 `attempt_apprentice` 落
    `pending/flatter`，再喊话同时含「星宿老仙」与颂词之一才 recruit。

  - `gu` / `dapi` / `cuihuo` / `repair` / `xiuli` 五连（襄阳铁匠，
    `xiangyang:tiejiangpu`）：`Kantele.World.NpcActions.Smith`,
    LPC `/inherit/char/smith.c` 打工链完整落地——`is_busy` 守卫、
    未领活斥责广播、reward 结算（工钱入 `meta.coins` + 经验/潜能
    + `mark/job_smith` 计数 + 掉气 + `start_busy(3)`）；派活入口在
    inquiry 层 `InquiryHandlers.SmithJob`（kind = "smith_job"）。
    `repair` 两段确认链（报价/扣钱/consistence 归 100）已落地，但
    世界数据无一件物品定义 consistence，当前恒走「似乎不需要在这里
    修理吧？」忠实分支（@todo：物品 consistence 数据 + 实例 meta
    持久化）。

  - `show` 单连（何铁手，`wudu:huating1`）：`Kantele.World.NpcActions.ShowNeedle`，
    `hetieshou.c:716-751 do_show` 含沙射影毒针补满——无参/无物/非本门/
    非含沙射影/已装备/`zhen>5` 六道 `notify_fail` + 补满 `zhen=10`。
    注意 `show` 同时是全局命令（莫邪估价），故六道拒绝一律就地渲染、
    不返回 `:not_handled`。
  """
  # 房间级注册表：room_id -> (verb -> {module, function})。
  @registry %{
    "tulong:huichang_back" => %{
      "yun" => {Kantele.World.NpcActions.Yun, :run},
      "bi" => {Kantele.World.NpcActions.Bi, :run},
      "get" => {Kantele.World.NpcActions.Bi, :run}
    },
    "tulong:huichang" => %{
      "yun" => {Kantele.World.NpcActions.Yun, :run},
      "bi" => {Kantele.World.NpcActions.Bi, :run},
      "get" => {Kantele.World.NpcActions.Bi, :run}
    },
    "tulong:jiulou" => %{
      "bi" => {Kantele.World.NpcActions.Yitian, :run}
    },
    "beijing:majuan" => %{
      "rideyz" => {Kantele.World.NpcActions.Ride, :run},
      "ridedl" => {Kantele.World.NpcActions.Ride, :run},
      "rideem" => {Kantele.World.NpcActions.Ride, :run},
      "ridefs" => {Kantele.World.NpcActions.Ride, :run},
      "ridefz" => {Kantele.World.NpcActions.Ride, :run},
      "ridehz" => {Kantele.World.NpcActions.Ride, :run},
      "ridesz" => {Kantele.World.NpcActions.Ride, :run},
      "ridexy" => {Kantele.World.NpcActions.Ride, :run},
      "rideyd" => {Kantele.World.NpcActions.Ride, :run},
      "rideyl" => {Kantele.World.NpcActions.Ride, :run}
    },
    "xiangyang:qianzhuang" => %{
      "yao" => {Kantele.World.NpcActions.Yao, :run},
      "decide" => {Kantele.World.NpcActions.Decide, :run},
      "join" => {Kantele.World.NpcActions.Decide, :run},
      "unjoin" => {Kantele.World.NpcActions.Decide, :run}
    },
    "guiyun:taihu" => %{
      "decide" => {Kantele.World.NpcActions.Decide, :run}
    },
    "wudu:chufang" => %{
      "yao" => {Kantele.World.NpcActions.Yao, :run}
    },
    "beijing:bingqi" => %{
      "yao" => {Kantele.World.NpcActions.Yao, :run}
    },
    # 海公公：d/beijing/npc/haigonggong.c::do_decide（beijing:dongchang）
    "beijing:dongchang" => %{
      "decide" => {Kantele.World.NpcActions.Decide, :run}
    },
    # 天地会入会（d/kungfu/class/yunlong/tiandihui.h::do_join，入会已禁用，
    # 玩家输入 join 得到「天地会正在清理叛徒，不对外招人。」）
    "beijing:qingmu_dating" => %{
      "join" => {Kantele.World.NpcActions.TiandihuiJoin, :run}
    },
    "beijing:qingmu_dayuan" => %{
      "join" => {Kantele.World.NpcActions.TiandihuiJoin, :run}
    },
    "beijing:qingmu_fang1" => %{
      "join" => {Kantele.World.NpcActions.TiandihuiJoin, :run}
    },
    "beijing:qingmu_fang2" => %{
      "join" => {Kantele.World.NpcActions.TiandihuiJoin, :run}
    },
    "beijing:qingmu_fang3" => %{
      "join" => {Kantele.World.NpcActions.TiandihuiJoin, :run}
    },
    # N10 城门 马超兴 join
    "city:beimen" => %{
      "join" => {Kantele.World.NpcActions.TiandihuiJoin, :run}
    },
    # N11 赌场 胖头陀 join
    "city:duchang" => %{
      "join" => {Kantele.World.NpcActions.TiandihuiJoin, :run}
    },
    "meizhuang:chufang" => %{
      "serve" => {Kantele.World.NpcActions.Serve, :run}
    },
    "wuguan:guofu_fanting" => %{
      "serve" => {Kantele.World.NpcActions.Serve, :run}
    },
    "wuguan:guofu_gate" => %{
      "yun" => {Kantele.World.NpcActions.Yun, :run},
      # N19 郭府 武敦儒 join
      "join" => {Kantele.World.NpcActions.TiandihuiJoin, :run}
    },
    "songshan:songshan_chufang" => %{
      "serve" => {Kantele.World.NpcActions.Serve, :run}
    },
    "wuguan:guofu_dayuan2" => %{
      "task" => {Kantele.World.NpcActions.Task, :run}
    },
    "city:wuguan" => %{
      "txbw" => {Kantele.World.NpcActions.Txbw, :run}
    },
    "city:kedian" => %{
      "exchange" => {Kantele.World.NpcActions.Exchange, :run},
      "duihuan" => {Kantele.World.NpcActions.Exchange, :run}
    },
    "changan:qunyulou2" => %{
      "duihuan" => {Kantele.World.NpcActions.Gongxian, :run},
      "list" => {Kantele.World.NpcActions.Gongxian, :run}
    },
    "city:zhujuan" => %{
      "choose" => {Kantele.World.NpcActions.Choose, :run}
    },
    "pk:entry" => %{
      "sign" => {Kantele.World.NpcActions.Sign, :run},
      "join" => {Kantele.World.NpcActions.Join, :run}
    },
    "guiyun:shufang" => %{
      "copy" => {Kantele.World.NpcActions.Jobs, :run}
    },
    "city:shuyuan" => %{
      "copy" => {Kantele.World.NpcActions.Jobs, :run}
    },
    "city:garments" => %{
      "sew" => {Kantele.World.NpcActions.Jobs, :run}
    },
    "guanwai:shichang" => %{
      "mine" => {Kantele.World.NpcActions.Jobs, :run},
      "move" => {Kantele.World.NpcActions.Jobs, :run}
    },
    # #56 杭州监工 do_mine()/working()/halt_working()（16 段 switch + 铜矿石/工钱结算）
    "hangzhou:kuangshan" => %{
      "mine" => {Kantele.World.NpcActions.HangzhouMine, :run}
    },
    "tulong:was_lou4" => %{
      "bi" => {Kantele.World.NpcActions.Yitian, :run},
      # #63 赵敏 do_get（get <x> from shelf）
      "get" => {Kantele.World.NpcActions.TulongZhaoGet, :run},
      "yun" => {Kantele.World.NpcActions.Yun, :run}
    },
    "beijing:wenmiao" => %{
      "puzzle" => {Kantele.World.NpcActions.Puzzle, :run}
    },
    "hangzhou:liuhe9" => %{
      "kneel" => {Kantele.World.NpcActions.Kneel, :run}
    },
    "shaolin:guangchang1" => %{
      "kneel" => {Kantele.World.NpcActions.ShaolinKneel, :run}
    },
    "xuedao:wangyougu" => %{
      "kneel" => {Kantele.World.NpcActions.XuedaoKneel, :run}
    },
    # #853 峨嵋九名师太共用 tobebonze.h do_kneel：每房间按 NPC 身份过滤。
    # #1002 李莫愁 do_look：只看古墓练功房，非 id 命中放行全局 look。
    "gumu:liangong3" => %{
      "look" => {Kantele.World.NpcActions.HostileLook, :run}
    },
    # #812 丁春秋 flatter 两步拜师：只在日月洞激活，不抢其它 NPC 的同名动词。
    "xiyu:riyuedong" => %{
      "flatter" => {Kantele.World.NpcActions.XingxiuFlatter, :run}
    },
    # 神龙教洪安通 flatter：shenlong:dating，检查 pending/flatter + 四句口号（"万年不老"+"永享仙福"+"寿与天齐"+"文武仁圣"），
    # 成功则 recruit，失败则 kill_ob。attempt_apprentice 已禁用，pending/flatter 现实中不会被设置，
    # handler 仍忠实复现 LPC kungfu/class/shenlong/hong.c::do_flatter。
    "shenlong:dating" => %{
      "flatter" => {Kantele.World.NpcActions.ShenlongFlatter, :run},
      # 神龙教洪安通 join：shenlong:dating，attempt_apprentice 直接拒绝「对不起，我神龙教不对外收徒。」
      "join" => {Kantele.World.NpcActions.ShenlongJoin, :run}
    },
    # 神龙教苏荃 join：shenlong:jushi，attempt_apprentice 直接拒绝「对不起，我神龙教不对外收徒。」
    "shenlong:jushi" => %{
      "join" => {Kantele.World.NpcActions.ShenlongJoin, :run}
    },
    "kaifeng:yaopu" => %{
      "peiyao" => {Kantele.World.NpcActions.Peiyao, :run}
    },
    "xiangyang:tiejiangpu" => %{
      "gu" => {Kantele.World.NpcActions.Smith, :run},
      "dapi" => {Kantele.World.NpcActions.Smith, :run},
      "cuihuo" => {Kantele.World.NpcActions.Smith, :run},
      "repair" => {Kantele.World.NpcActions.Smith, :run},
      "xiuli" => {Kantele.World.NpcActions.Smith, :run}
    },
    # #978 何铁手 `do_show`（hetieshou.c:716-751）：含沙射影毒针补满。
    # 何铁手在 wudu:huating1（LPC `/d/wudu/huating1`）。
    "wudu:huating1" => %{
      "show" => {Kantele.World.NpcActions.ShowNeedle, :run}
    },
    # 第 56 批：LPC `d/city/npc/smith.c` 与 `d/suzhou/datiepu.c` 的 clone
    # 同样继承 `/inherit/char/smith.c`，打工/修理动词按 room_id 分派。
    "city:datiepu" => %{
      "gu" => {Kantele.World.NpcActions.Smith, :run},
      "dapi" => {Kantele.World.NpcActions.Smith, :run},
      "cuihuo" => {Kantele.World.NpcActions.Smith, :run},
      "repair" => {Kantele.World.NpcActions.Smith, :run},
      "xiuli" => {Kantele.World.NpcActions.Smith, :run}
    },
    "suzhou:datiepu" => %{
      "gu" => {Kantele.World.NpcActions.Smith, :run},
      "dapi" => {Kantele.World.NpcActions.Smith, :run},
      "cuihuo" => {Kantele.World.NpcActions.Smith, :run},
      "repair" => {Kantele.World.NpcActions.Smith, :run},
      "xiuli" => {Kantele.World.NpcActions.Smith, :run}
    },
    # 村庄：王小二 do_bihua（bihua 动词），见 npc_actions/village_wang_bihua.ex
    "village:temple2" => %{
      "bihua" => {Kantele.World.NpcActions.VillageWangBihua, :run}
    },
    # #17 水笙邮箱注册二连（d/register/npc/shuisheng.c do_register/do_decide）
    "register:entry" => %{
      "register" => {Kantele.World.NpcActions.RegisterEmail, :run},
      "decide" => {Kantele.World.NpcActions.RegisterEmail, :run}
    },
    # #61 白猿 heal（d/mingjiao/npc/bigmonkey.c::do_lifeheal）
    "mingjiao:gudi4" => %{
      "heal" => {Kantele.World.NpcActions.MingjiaoBigmonkeyHeal, :run}
    },
    # #64 华山妙手郎中 accept zigong（d/huashan/npc/doctor.c::do_accept）
    "huashan:doctorroom" => %{
      "accept" => {Kantele.World.NpcActions.HuashanDoctor, :run}
    },
    # #65-#68 city:leitai 公平子擂台裁判（adm/npc/referee.c）：
    # bihua/bi/hit/fight/qiecuo（do_bihua，双方比武两步挑战）、
    # halt/h（do_halt，静默消费）、
    # beg/steal/quanjia/persuade/touxi/ansuan/kill（do_no，NPC 训斥拒绝）
    "city:leitai" => %{
      "bihua" => {Kantele.World.NpcActions.Referee, :run},
      "bi" => {Kantele.World.NpcActions.Referee, :run},
      "hit" => {Kantele.World.NpcActions.Referee, :run},
      "fight" => {Kantele.World.NpcActions.Referee, :run},
      "qiecuo" => {Kantele.World.NpcActions.Referee, :run},
      "halt" => {Kantele.World.NpcActions.Referee, :run},
      "h" => {Kantele.World.NpcActions.Referee, :run},
      "beg" => {Kantele.World.NpcActions.Referee, :run},
      "steal" => {Kantele.World.NpcActions.Referee, :run},
      "quanjia" => {Kantele.World.NpcActions.Referee, :run},
      "persuade" => {Kantele.World.NpcActions.Referee, :run},
      "touxi" => {Kantele.World.NpcActions.Referee, :run},
      "ansuan" => {Kantele.World.NpcActions.Referee, :run},
      "kill" => {Kantele.World.NpcActions.Referee, :run}
    }
  }

  # 全局动词兜底：对动态 spawn 的 NPC（如灵蛇/毒蛇、门派惩罚者）生效，
  # 它们不绑定特定房间，room_id 级注册表中查不到。
  @global_verbs %{
    "bian" => {Kantele.World.NpcActions.ConvertBian, :run},
    "halt" => {Kantele.World.NpcActions.Punisher, :run}
  }

  @doc """
  解析 (room_id, verb) 到 Elixir `{module, function}`。

  返回 `{:ok, {module, function}}` 或 `{:unimplemented, verb}`。
  先查房间级注册表，未命中再查全局兜底（用于动态 spawn NPC）。
  房间未注册 / verb 未在该房间移植 → 均视为未实现（安全降级）。
  """
  def lookup(room_id, verb) when is_binary(room_id) and is_binary(verb) do
    case Map.get(@registry, room_id) do
      nil ->
        lookup_global(verb)

      room_map ->
        case Map.get(room_map, verb) do
          nil -> lookup_global(verb)
          {module, function} -> {:ok, {module, function}}
        end
    end
  end

  defp lookup_global(verb) do
    case Map.get(@global_verbs, verb) do
      nil -> {:unimplemented, verb}
      {module, function} -> {:ok, {module, function}}
    end
  end

  def lookup(_room_id, _verb), do: {:unimplemented, :unknown}

  @doc "该房间的 verb 是否已有 Elixir 实现（已注册）。"
  def registered?(room_id, verb), do: match?({:ok, _}, lookup(room_id, verb))

  @doc "当前已注册的房间 id 列表，用于覆盖度统计。"
  def registered_rooms(), do: Map.keys(@registry)
end
