defmodule Kantele.World.RoomActionHandlers do
  @moduledoc """
  房间 `add_action` handler 注册表（P5-1b）。

  LPC 房间通过 `add_action("verb", "handler")` 注册自定义动词，handler 是 LPC
  函数名（如 `do_move`、`do_climb`）。回填（P5-1a2）已把 304 个房间的
  `verb → handler` 写入 UCL `Room.actions`。本模块负责把 **handler 名** 解析为
  可执行的 Elixir `{module, function}`，由 P5-1b-2 的对象级分发路由调用。

  ## 移植策略（P5-1b-3 重大修正）
  LPC 同名 handler（`do_move`/`do_climb`/...）在**每个房间 `.c` 是各自独立的函数体**，
  绝非共享（例：`d/baituo/neishi.c` 的 `do_move` 开密道、`d/death/lunhuisi.c` 的
  `do_move` 推石桌，互不相干）。因此注册表必须是**房间级**：`lookup(room_id, handler_name)`
  按 `room_id` 区分同名 handler。每个房间移植其独有 `do_*` 为一个
  `use Kantele.World.RoomAction` 的模块，注册到下方 `@registry` 的对应房间桶。

  ## 注册示例
      @registry %{
        "baituo:neishi" => %{
          "do_move" => {Kantele.World.RoomActions.Baituo.Neishi.Move, :run}
        }
      }

  ## 安全性（P7）
  未注册的房间/handler 经 `lookup/2` 返回 `{:unimplemented, name}`，分发路由据此
  给出 `:not_handled` 放行全局命令，**对全局命令零行为影响**。仅当某房间某 verb 的
  handler 被真正移植并注册后，该房间的该动作才被拦截激活。
  """
  # 房间级注册表：room_id -> (handler_name -> {module, function})。
  # 绝大多数已注册动词**不在全局命令表**，激活后不影响任何全局命令：
  #   - huashan:lianhua do_tiao：纯 write 文本（专用模块 Tiao）
  #   - emei:shierpan3 do_clap：message_vision 房间广播（专用模块 Clap）
  #   - hangzhou:liuzhuang do_knock / huanggong:inwell do_reach：纯消息/分支
  #     （数据驱动 MessageOnly，见 room_actions/message_only.ex）
  #   - baituo:neishi do_move：状态变更（开/关 down 密道）专用模块 Move
  #
  # **唯一例外**是 shaolin:putiyuan 的 do_get（P5-4h）：`get` 是核心全局命令，
  # 该 handler 必须把「不认识的输入」全部 `:not_handled` 放行（LPC 原文三处
  # `return 0`），只接管 `book/jing from|in hole`。改动它时务必保住这个契约。

  # 拱猪房（P5-4ad）：`inherit/room/pigroom.c` 的 `init()` 里 add_action 了十个动词，
  # 四间房（eproom/nproom/sproom/wproom）完全共用，故先抽成一份再挂四份。
  # 全部 handler 名都进同一个模块，靠 `params.verb` 再分派（见 PigRoom.dispatch/4）。
  # 注意 `sell` 与 `bid` 在 LPC 里就是同一个 `do_bid`。
  @pig_actions %{
    "do_sit" => {Kantele.World.RoomActions.City.PigRoom, :run},
    "do_leave" => {Kantele.World.RoomActions.City.PigRoom, :run},
    "do_deal" => {Kantele.World.RoomActions.City.PigRoom, :run},
    "do_bid" => {Kantele.World.RoomActions.City.PigRoom, :run},
    "do_pass" => {Kantele.World.RoomActions.City.PigRoom, :run},
    "do_play" => {Kantele.World.RoomActions.City.PigRoom, :run},
    "do_refresh" => {Kantele.World.RoomActions.City.PigRoom, :run},
    "do_skip" => {Kantele.World.RoomActions.City.PigRoom, :run},
    "do_claim" => {Kantele.World.RoomActions.City.PigRoom, :run}
  }

  # 棋苑围棋/五子棋（P5-9 #9）：`qiyuan2/3/4` 三间棋室 `init()` 共用七动词，
  # 抽一份挂三份；对局状态在房间 state["qiyuan"]，棋盘规则在 `Kantele.World.Weiqi`。
  @qiyuan_actions %{
    "do_sit" => {Kantele.World.RoomActions.City.Qiyuan, :run},
    "do_leave" => {Kantele.World.RoomActions.City.Qiyuan, :run},
    "do_play" => {Kantele.World.RoomActions.City.Qiyuan, :run},
    "do_pass" => {Kantele.World.RoomActions.City.Qiyuan, :run},
    "do_new" => {Kantele.World.RoomActions.City.Qiyuan, :run},
    "do_undo" => {Kantele.World.RoomActions.City.Qiyuan, :run},
    "do_refresh" => {Kantele.World.RoomActions.City.Qiyuan, :run}
  }

  @registry %{
    # #26 泉州/澎湖/赤嵌三处 `enter chuan|zhou` 登船（含海上航程与到岸文案）
    "quanzhou:chiqian" => %{
      "do_enter" => {Kantele.World.RoomActions.Quanzhou.Enter, :run}
    },
    "quanzhou:haigang" => %{
      "do_enter" => {Kantele.World.RoomActions.Quanzhou.Enter, :run}
    },
    "quanzhou:penghu" => %{
      "do_enter" => {Kantele.World.RoomActions.Quanzhou.Enter, :run}
    },
    "huashan:lianhua" => %{
      "do_tiao" => {Kantele.World.RoomActions.Huashan.Lianhua.Tiao, :run},
      "do_jump" => {Kantele.World.RoomActions.Huashan.Lianhua.Jump, :run}
    },
    # 剑冢：`move big stone` / `pick fir|sec|thi sword` / `jump lianhua` 与
    # `look fen` 组成独孤求败埋剑谜题（P5-4i）。
    "huashan:jianzhong" => %{
      "do_move" => {Kantele.World.RoomActions.Huashan.Jianzhong.Move, :run},
      "do_pick" => {Kantele.World.RoomActions.Huashan.Jianzhong.Pick, :run},
      "do_jump" => {Kantele.World.RoomActions.Huashan.Jianzhong.Jump, :run}
    },
    # 朝阳峰：`la teng` 抓住青藤 → `jump ya` 跳崖（没拉藤且 dex<30 会摔死进 xuanya，
    # 否则进 jinshedong 金蛇洞）。UCL 已写 `actions = { la, jump }`，零 UCL 改动。
    "huashan:chaoyang" => %{
      "do_la" => {Kantele.World.RoomActions.Huashan.Chaoyang, :run},
      "do_jump" => {Kantele.World.RoomActions.Huashan.Chaoyang, :run}
    },
    "emei:shierpan3" => %{
      "do_clap" => {Kantele.World.RoomActions.Emei.Shierpan3.Clap, :run}
    },
    # 舍身崖壁：do_climb 已走 VisionMove；do_bai（bai fenmu 拜坟取峨嵋九阳功）
    # 由 LonelyBook 房间动作模块接管（Task #1415）。
    "emei:ssyb" => %{
      "do_climb" => {Kantele.World.RoomActions.VisionMove, :run},
      "do_bai" => {Kantele.World.RoomActions.LonelyBook, :run}
    },
    # 舍身崖：do_sheshen（轻功>=220 昏厥，否则死亡，均先移至 st0）
    "emei:dgtsheshenya" => %{
      "do_sheshen" => {Kantele.World.RoomActions.Emei.DgtSheShenYa.Sheshen, :run}
    },
    # 石经峪：du / study 研读金刚经，损精 + 佛学心得（do_study 专用模块）
    "taishan:shijin" => %{
      "do_study" => {Kantele.World.RoomActions.Taishan.Shinjin, :run}
    },
    # 纯消息 / 简单分支：走数据驱动的 MessageOnly（见 room_actions/message_only.ex）
    "hangzhou:liuzhuang" => %{
      "do_knock" => {Kantele.World.RoomActions.MessageOnly, :run}
    },
    "huanggong:inwell" => %{
      "do_climb" => {Kantele.World.RoomActions.Huanggong.Inwell, :run},
      "do_jump" => {Kantele.World.RoomActions.Huanggong.Inwell, :run},
      "do_reach" => {Kantele.World.RoomActions.MessageOnly, :run}
    },
    # 状态变更样板：开/关密道（set/delete("exits/down") + 查 born_family + 广播）
    "baituo:neishi" => %{
      "do_move" => {Kantele.World.RoomActions.Baituo.Neishi.Move, :run}
    },
    # 中央广场：climb tree / enter dong（LPC add_action do_climb/do_enter）
    "city:guangchang" => %{
      "do_climb" => {Kantele.World.RoomActions.VisionMove, :run},
      "do_enter" => {Kantele.World.RoomActions.VisionMove, :run}
    },
    # 房间动作覆盖全局命令的样板（完整移植，非残缺）：禁止吃喝/给/扔/自杀
    "chengdu:guangchang" => %{
      "do_drink" => {Kantele.World.RoomActions.MessageOnly, :run},
      "do_eat" => {Kantele.World.RoomActions.MessageOnly, :run},
      # P2-B F1：成都广场 get（禁 get all、busy/fighting 拒绝、pick_gift 2 秒冷却）
      "do_get" => {Kantele.World.RoomActions.Chengdu.Guangchang.Get, :run}
    },
    "register:prison" => %{
      "do_eat" => {Kantele.World.RoomActions.MessageOnly, :run},
      "do_drink" => {Kantele.World.RoomActions.MessageOnly, :run},
      "do_suicide" => {Kantele.World.RoomActions.MessageOnly, :run},
      "do_give" => {Kantele.World.RoomActions.MessageOnly, :run},
      "do_drop" => {Kantele.World.RoomActions.MessageOnly, :run}
    },
    # #17 阎罗殿：忘忧池洗点(washto)与投胎(born)，对应 yanluodian.c init()
    "register:yanluodian" => %{
      "do_wash" => {Kantele.World.RoomActions.Register.Yanluodian.Wash, :run},
      "do_born" => {Kantele.World.RoomActions.Register.Yanluodian.Born, :run}
    },
    # 位移样板（me->move(__DIR__"x") → Helpers.move_to/2 → Teleport.teleport/2）
    "lingxiao:juegu" => %{
      "do_pan" => {Kantele.World.RoomActions.Lingxiao.Juegu.Pan, :run}
    },
    "hengyang:furong1" => %{
      "do_climb" => {Kantele.World.RoomActions.Hengyang.Furong1.Climb, :run},
      "do_pull" => {Kantele.World.RoomActions.Hengyang.Furong1.Pull, :run},
      "do_think" => {Kantele.World.RoomActions.Hengyang.Furong1.Think, :run}
    },
    # 摩天崖崖底：爬铁链(lian)上崖顶，轻功>80 成功，否则摔下扣 qi
    "motianya:mtyadi" => %{
      "do_climb" => {Kantele.World.RoomActions.Motianya.MtyadiClimb, :run}
    },
    "hengyang:zigaihole" => %{
      "do_move" => {Kantele.World.RoomActions.Hengyang.Zigaihole.Move, :run},
      "do_pick" => {Kantele.World.RoomActions.Hengyang.Zigaihole.Pick, :run}
    },
    "changan:kzsleep" => %{
      "do_bed" => {Kantele.World.RoomActions.Changan.Kzsleep.Bed, :run}
    },
    # #66 长安货栈打工 / 旧赌场停业提示
    "changan:huozhan" => %{
      "do_work" => {Kantele.World.RoomActions.Changan.Huozhan.Work, :run}
    },
    "changan:duchang2" => %{
      "do_bet" => {Kantele.World.RoomActions.Changan.Duchang2.Bet, :run}
    },
    "xiakedao:xiaowu" => %{
      "do_move" => {Kantele.World.RoomActions.Xiakedao.Xiaowu.Move, :run}
    },
    # 批量机制 #2：数据驱动「文案 + 位移 + 文案」（VisionMove 表）
    "mingjiao:gudi3" => %{
      "do_enter" => {Kantele.World.RoomActions.VisionMove, :run}
    },
    "gumu:taiyi1" => %{
      "do_jump" => {Kantele.World.RoomActions.VisionMove, :run}
    },
    "gumu:taiyi2" => %{
      "do_climb" => {Kantele.World.RoomActions.VisionMove, :run},
      "do_swim" => {Kantele.World.RoomActions.Gumu.Taiyi2.Swim, :run}
    },
    # #27 古墓：寒水潭潜(qian tan)、密室参悟(think wall)、正厅寒玉床(sleep)
    "gumu:hanshuitan" => %{
      "do_qian" => {Kantele.World.RoomActions.Gumu.Hanshuitan.Qian, :run}
    },
    "gumu:mishi2" => %{
      "do_think" => {Kantele.World.RoomActions.Gumu.Mishi2.Think, :run}
    },
    "gumu:zhengting" => %{
      "do_sleep" => {Kantele.World.RoomActions.Gumu.Zhengting.Sleep, :run}
    },
    # #28 兰州广场：明教弟子 zuan 钻地道入 mingjiao:didao2
    "lanzhou:guangchang" => %{
      "do_zuan" => {Kantele.World.RoomActions.Lanzhou.Guangchang.Zuan, :run}
    },
    # #29 私人宅院后院/后花园藤椅 sit（has_sit 离房清除由 RoomLeaveHandlers 负责）
    "room:houyuan" => %{
      "do_sit" => {Kantele.World.RoomActions.Room.Sit, :run}
    },
    "room:huayuan" => %{
      "do_sit" => {Kantele.World.RoomActions.Room.Sit, :run}
    },
    "room:shufang" => %{
      "do_sign" => {Kantele.World.RoomActions.Room.Shufang.Sign, :run}
    },
    # #30 白牛山青石卧/吐纳、扶峰山攀崖
    "kunlun:bainiushan" => %{
      "do_wo" => {Kantele.World.RoomActions.Kunlun.Bainiushan.Wo, :run},
      "do_breathe" => {Kantele.World.RoomActions.Kunlun.Bainiushan.Breathe, :run}
    },
    "kunlun:fufengshan" => %{
      "do_climb" => {Kantele.World.RoomActions.Kunlun.Fufengshan.Climb, :run}
    },
    "emei:hcawest" => %{
      "do_jump" => {Kantele.World.RoomActions.VisionMove, :run}
    },
    "emei:xiaoshulin1" => %{
      "do_jump" => {Kantele.World.RoomActions.VisionMove, :run}
    },
    # VisionMove 第二批：LPC 用 message(..., ({me})) 排除行动者的两处
    "wudu:minju7" => %{
      "do_enter" => {Kantele.World.RoomActions.VisionMove, :run}
    },
    # VisionMove 第三批：无参/空参分支（arg: :none / empty_arg）
    "mingjiao:tohsq3" => %{
      "do_jump" => {Kantele.World.RoomActions.VisionMove, :run}
    },
    "wudu:dijiao" => %{
      "do_move" => {Kantele.World.RoomActions.VisionMove, :run}
    },
    "wudu:minju10" => %{
      "do_move" => {Kantele.World.RoomActions.VisionMove, :run}
    },
    # 状态变更：刮去山壁尘土（set_temp("gua")）解锁 look bi/pic1..3
    "hengyang:inzhushendong" => %{
      "do_gua" => {Kantele.World.RoomActions.Hengyang.Inzhushendong.Gua, :run},
      "do_canwu" => {Kantele.World.RoomActions.Hengyang.Inzhushendong.Canwu, :run}
    },
    # 首个**覆盖全局命令**的移植：do_get 只在 `book/jing from|in hole` 且洞已开时
    # 接管，其余输入一律 `:not_handled` 交回全局 GetCommand（LPC 的三处 `return 0`）。
    # do_xian 不在全局命令表，纯新增。详见 P5-4h（菩提院取易筋经）。
    "shaolin:putiyuan" => %{
      "do_get" => {Kantele.World.RoomActions.Shaolin.Putiyuan.Get, :run},
      "do_xian" => {Kantele.World.RoomActions.Shaolin.Putiyuan.Xian, :run}
    },
    # #67 少林 `.comments.txt` v2 审查补齐：房间独有 `add_action` handler
    # （与已移植的 putiyuan / smdian / zhonglou7:knock / guangchang1 / beilin2 并列）。
    "shaolin:bagua" => %{
      "do_enter" => {Kantele.World.RoomActions.Shaolin.Bagua.Enter, :run}
    },
    "shaolin:beilin3" => %{
      "do_study" => {Kantele.World.RoomActions.Shaolin.Beilin3.Study, :run}
    },
    "shaolin:damodong" => %{
      "do_mianbi" => {Kantele.World.RoomActions.Shaolin.Damodong.Mianbi, :run}
    },
    "shaolin:dxbdian" => %{
      "do_ketou" => {Kantele.World.RoomActions.Shaolin.Dxbdian.Ketou, :run}
    },
    "shaolin:gulou7" => %{
      "do_hit" => {Kantele.World.RoomActions.Shaolin.Gulou7.Hit, :run},
      "do_out" => {Kantele.World.RoomActions.Shaolin.Gulou7.Out, :run}
    },
    "shaolin:shang_chufang" => %{
      "do_serve" => {Kantele.World.RoomActions.Shaolin.ShangChufang.Serve, :run}
    },
    "shaolin:shang_lianwue" => %{
      "do_jida" => {Kantele.World.RoomActions.Shaolin.ShangLianwue.Practice, :run},
      "do_tiao" => {Kantele.World.RoomActions.Shaolin.ShangLianwue.Practice, :run}
    },
    "shaolin:shang_lianwuw" => %{
      "do_jida" => {Kantele.World.RoomActions.Shaolin.ShangLianwuw.Jida, :run}
    },
    "shaolin:zhonglou1" => %{
      "do_open" => {Kantele.World.RoomActions.Shaolin.Zhonglou1.Open, :run}
    },
    "shaolin:zhushe" => %{
      "do_move" => {Kantele.World.RoomActions.Shaolin.Zhushe.Move, :run}
    },
    # 拱猪四房：十个动词全部由 PigRoom 接管（牌局状态在房间 state["pig_game"]）。
    "city:eproom" => @pig_actions,
    "city:nproom" => @pig_actions,
    "city:sproom" => @pig_actions,
    "city:wproom" => @pig_actions,
    # 赌场（P5-9 #9 一次性场景）：`bet` 动词（UCL 映射 do_bet）由 City.Bet 接管，
    # 骰局状态在房间 state["casino"]；庄家 NPC（changan_zhuangjia）由 UCL room_characters 载入。
    "city:bet" => %{
      "do_bet" => {Kantele.World.RoomActions.City.Bet, :run}
    },
    # 大小赌场（d/city/daxiao.c）：`gamble` 动词（UCL 映射 do_gamble）由 City.Daxiao 接管，
    # 三粒色子大小，4-10 小 / 11-17 大，豹子通吃。状态在房间 state["daxiao"]。
    "city:daxiao" => %{
      "do_gamble" => {Kantele.World.RoomActions.City.Daxiao, :run}
    },
    # 擂台（d/city/leitai.c）：invite / kickout / lclose / lopen 四个巫师动词由 City.Leitai 接管，
    # 擂台关闭/开放状态由 Kantele.World.Arena ETS 缓存管理。look_tiaofu 已由 ArenaState item_desc 覆盖。
    "city:leitai" => %{
      "do_invite" => {Kantele.World.RoomActions.City.Leitai, :run},
      "do_kickout" => {Kantele.World.RoomActions.City.Leitai, :run},
      "do_lclose" => {Kantele.World.RoomActions.City.Leitai, :run},
      "do_lopen" => {Kantele.World.RoomActions.City.Leitai, :run}
    },
    # 擂台下层（d/city/underlt.c）：pass 动词由 City.Underlt 接管，传递玩家上擂台，
    # 前置 refuse 门控由 Leitai.refuse/2 实现。
    "city:underlt" => %{
      "do_pass" => {Kantele.World.RoomActions.City.Underlt, :run}
    },
    # 长安赌场大堂（`changan:duchang`，移植自 `d/changan/duchang.c`）是同一套骰局的
    # 第二个实例：UCL 同样挂 `actions = { bet = "do_bet" }` 并载入 `characters.zhuangjia`
    # 庄家，骰局状态各自按 room_id 隔离在 state["casino"]。复用 City.Bet，零 UCL 改动。
    "changan:duchang" => %{
      "do_bet" => {Kantele.World.RoomActions.City.Bet, :run}
    },
    # 醉仙楼宴厅「承办酒席」（P5-9 #9 一次性场景）：`order`/`broadcast` 由 Banquet 接管，
    # 宴会状态在房间 state["banquet"]。三厅 LPC（furong/meigui/mudan）逻辑完全一致，
    # 仅「厅名」不同；UCL 已挂 `actions = { order = "do_order", broadcast = "do_broadcast" }`，
    # 零 UCL 改动。
    "city:furong" => %{
      "do_order" => {Kantele.World.RoomActions.Banquet, :run},
      "do_broadcast" => {Kantele.World.RoomActions.Banquet, :run}
    },
    "city:meigui" => %{
      "do_order" => {Kantele.World.RoomActions.Banquet, :run},
      "do_broadcast" => {Kantele.World.RoomActions.Banquet, :run}
    },
    "city:mudan" => %{
      "do_order" => {Kantele.World.RoomActions.Banquet, :run},
      "do_broadcast" => {Kantele.World.RoomActions.Banquet, :run}
    },
    # 棋苑围棋/五子棋（P5-9 #9 一次性场景）：三间棋室七动词全部由 Qiyuan 接管。
    "city:qiyuan2" => @qiyuan_actions,
    "city:qiyuan3" => @qiyuan_actions,
    "city:qiyuan4" => @qiyuan_actions,
    # 房间密道捷径 `back`（d/city/ma_chufang.c、d/chengdu/qingyanggong.c 的 do_back）：
    # 五毒教 / 峨嵋派弟子进房得密信后输入 back 直通本派密道。
    "city:ma_chufang" => %{"do_back" => {Kantele.World.RoomActions.BackPassage, :run}},
    "chengdu:qingyanggong" => %{"do_back" => {Kantele.World.RoomActions.BackPassage, :run}},
    # ---- 动态出口消费端首批（P5-4ae）----
    # LPC `set/delete("exits/<dir>", ...)` 的玩家触发路径。共用
    # `RoomActions.DynamicExit`（判在 / 开 / 关 / 定时关）。
    # 注意 handler 名以 UCL `actions` 的值为准（转换器抽的是 `add_action` 的第二个
    # 参数，不是函数名）：`meizhuang:didao3` 的 `pull` 动词挂的是 `do_open`。
    # `open`/`close` 是全局命令，这些房间都没有 `doors` 配置，遮蔽不损失既有功能，
    # 且与 LPC `add_action` 优先级一致。
    "changan:xunbufang" => %{
      "do_open" => {Kantele.World.RoomActions.Changan.Xunbufang.Open, :run}
    },
    "guanwai:xiuxishi" => %{
      "do_open" => {Kantele.World.RoomActions.Guanwai.Xiuxishi.Open, :run},
      "do_close" => {Kantele.World.RoomActions.Guanwai.Xiuxishi.Close, :run}
    },
    "huashan:xiuxishi" => %{
      "do_open" => {Kantele.World.RoomActions.Huashan.Xiuxishi.Open, :run},
      "do_close" => {Kantele.World.RoomActions.Huashan.Xiuxishi.Close, :run}
    },
    "lingxiao:shanya" => %{
      "do_open" => {Kantele.World.RoomActions.Lingxiao.Shanya.Open, :run}
    },
    "foshan:pm_restroom" => %{
      "do_open" => {Kantele.World.RoomActions.Foshan.PmRestroom.Open, :run},
      "do_close" => {Kantele.World.RoomActions.Foshan.PmRestroom.Close, :run},
      "do_look" => {Kantele.World.RoomActions.Foshan.PmRestroom.Look, :run}
    },

    # 佛山：英雄会馆后厅 do_look（看牌子/看板显示帮助），见 foshan/pmc/look.ex
    "foshan:pmc" => %{
      "do_look" => {Kantele.World.RoomActions.Foshan.Pmc.Look, :run}
    },
    "meizhuang:didao3" => %{
      "do_open" => {Kantele.World.RoomActions.Meizhuang.Didao3.Pull, :run}
    },
    # ---- 动态出口消费端第二批（P5-4ag）----    # 峨眉舍身崖下「深潭」三连房：`wang`（四处张望）随机冒出四向出口、3 秒后自灭；
    # 只有 `st2` 的 north 有 1/4 概率通向 `emei:ssyb`（脱困唯一出路）。
    # 三房共用同一模块，按 room_id 查出口表。
    "emei:st0" => %{
      "do_wang" => {Kantele.World.RoomActions.Emei.Shentan.Wang, :run}
    },
    "emei:st1" => %{
      "do_wang" => {Kantele.World.RoomActions.Emei.Shentan.Wang, :run}
    },
    "emei:st2" => %{
      "do_wang" => {Kantele.World.RoomActions.Emei.Shentan.Wang, :run}
    },
    # 凌霄内门吊桥（`shanya` 的另一端）与少林山门殿大门：双向门 + 10 秒自动关，
    # `close` 走同一回调但延迟 2 秒（LPC `remove_call_out` 顶掉 `open` 的定时器）。
    "lingxiao:gate" => %{
      "do_open" => {Kantele.World.RoomActions.Lingxiao.Gate.Open, :run},
      "do_close" => {Kantele.World.RoomActions.Lingxiao.Gate.Close, :run}
    },
    "shaolin:smdian" => %{
      "do_open" => {Kantele.World.RoomActions.Shaolin.Smdian.Open, :run},
      "do_close" => {Kantele.World.RoomActions.Shaolin.Smdian.Close, :run}
    },
    # ---- 动态出口消费端（P5-4ak）：do_open/do_close 收尾（2 房）----
    # `hangzhou:loveroom`：`open`/`close` 动词，开/关 `down`→`hangzhou:jiulou`
    # （单向、无定时关，出口常开；附带 `temp["plugin"]` 置位 + 江湖通告广播）。
    # `meizhuang:tianjing`：`open` 动词，开 `south`→`meizhuang:gate` 双向门 + 10s
    # 定时自关（`close_gate` 定时器，无玩家手动 close）。
    "hangzhou:loveroom" => %{
      "do_order" => {Kantele.World.RoomActions.Hangzhou.Loveroom.Order, :run},
      "do_open" => {Kantele.World.RoomActions.Hangzhou.Loveroom.Open, :run},
      "do_close" => {Kantele.World.RoomActions.Hangzhou.Loveroom.Close, :run},
      # #56 LPC d/hangzhou/loveroom.c::do_broadcast（包租者三色江湖通告）
      "do_broadcast" => {Kantele.World.RoomActions.Hangzhou.Loveroom.Broadcast, :run}
    },
    "meizhuang:tianjing" => %{
      "do_open" => {Kantele.World.RoomActions.Meizhuang.Tianjing.Open, :run}
    },
    # ---- 门/容器第二批（P5-6）：开石盒/石匣发秘籍（2 房）----
    # `tiezhang:mishi`：`open he|shi he` 取铁掌掌谱（`present` 判重，可重复获得
    # 的条件是身上没有）。`wudu:mishi`：`open xia` 取千蛛万毒手秘笈 —— 房间状态
    # `mishi_book` + 玩家 `can_learn/qianzhu-wandushou` 双门控（该 flag 全语料无
    # set 点，发秘笈分支当前不可达，见模块 moduledoc），其它参数 `:not_handled`
    # 放行全局 `open`。
    "tiezhang:mishi" => %{
      "do_open" => {Kantele.World.RoomActions.Tiezhang.Mishi.Open, :run}
    },
    # #51 tiezhang.comments.txt：假山跃瀑（do_cross）、练功房插铁沙（do_cha）、
    # 拇指峰采气（do_caiqi）、石室嵌手印（do_qian），零 UCL 改动（actions 已挂）。
    "tiezhang:hhyuan_3" => %{
      "do_cross" => {Kantele.World.RoomActions.Tiezhang.Hhyuan3.Cross, :run}
    },
    "tiezhang:lgfang" => %{
      "do_cha" => {Kantele.World.RoomActions.Tiezhang.Lgfang.Cha, :run}
    },
    "tiezhang:mzfeng" => %{
      "do_caiqi" => {Kantele.World.RoomActions.Tiezhang.Mzfeng.Caiqi, :run}
    },
    "tiezhang:shishi" => %{
      "do_qian" => {Kantele.World.RoomActions.Tiezhang.Shishi.Qian, :run}
    },
    "wudu:mishi" => %{
      "do_open" => {Kantele.World.RoomActions.Wudu.Mishi.Open, :run}
    },
    # `shaolin:zhonglou7`：`knock bell` 敲钟（扣 qi 20 + 广播 + random(2) 加减
    # combat_exp；LPC 文案含繁体「麽」，逐字保留）。
    "shaolin:zhonglou7" => %{
      "do_knock" => {Kantele.World.RoomActions.Shaolin.Zhonglou7.Knock, :run},
      "do_out" => {Kantele.World.RoomActions.Shaolin.Zhonglou7.Out, :run}
    },
    # ---- 动态出口消费端第三批（P5-4ah）----
    # `do_break` 砸墙/砸门/砸冰壁/劈石门一类：10 个房间共用 `RoomActions.Break`
    # 共享原语（内力/最大内力/武力门控、开出口、扣内力、定时关、昏厥、扣 qi、
    # 卸武器），各房只留「参数校验 + 条件门控 + 文案」。守卫统一用
    # `Break.open?/2`（出口是否已开）等价 LPC `query("break")`，因为 break 标志与
    # 出口存在在本批各房里 1:1 同步。
    "beijing:front_yard" => %{
      # d/beijing/front_yard.c::do_jida：击打沙袋，练 cuff/strike（与 shaolin:shang_lianwuw 同构）
      "do_jida" => {Kantele.World.RoomActions.Beijing.FrontYard.Jida, :run}
    },
    "beijing:front_yard2" => %{
      # d/beijing/front_yard2.c::do_jida/do_tiao：击打木桩/跳沙坑，练八卦拳掌/轻功
      "do_jida" => {Kantele.World.RoomActions.Beijing.FrontYard2.Practice, :run},
      "do_tiao" => {Kantele.World.RoomActions.Beijing.FrontYard2.Practice, :run}
    },
    "beijing:zhuang3" => %{
      "do_break" => {Kantele.World.RoomActions.Beijing.Zhuang3.Break, :run}
    },
    # #71 beijing:kediandayuan do_thrust（ci/stab/thrust 动词，戳墙剧情）
    "beijing:kediandayuan" => %{
      "do_thrust" => {Kantele.World.RoomActions.Beijing.Kediandayuan.Thrust, :run}
    },
    "chengdu:eastroad3" => %{
      "do_break" => {Kantele.World.RoomActions.Chengdu.Eastroad3.Break, :run}
    },
    "fuzhou:houyuan" => %{
      "do_break" => {Kantele.World.RoomActions.Fuzhou.Houyuan.Break, :run}
    },
    "fuzhou:laozhai" => %{
      "do_break" => {Kantele.World.RoomActions.Fuzhou.Laozhai.Break, :run}
    },
    "fuzhou:mishi" => %{
      "do_jump" => {Kantele.World.RoomActions.Fuzhou.Mishi.Jump, :run}
    },
    "huashan:sgyhole1" => %{
      "do_break" => {Kantele.World.RoomActions.Huashan.Sgyhole1.Break, :run}
    },
    "jinshe:shanbi" => %{
      "do_break" => {Kantele.World.RoomActions.Jinshe.Shanbi.Break, :run}
    },
    "lingxiao:wave" => %{
      "do_break" => {Kantele.World.RoomActions.Lingxiao.Wave.Break, :run}
    },
    # #46 lingxiao.comments.txt：冰梯跳崖（do_jump，按轻功分三档）
    "lingxiao:bingti" => %{
      "do_jump" => {Kantele.World.RoomActions.Lingxiao.Bingti.Jump, :run}
    },
    # #46 lingxiao.comments.txt：冰车下山（do_take，门派门控 + 位移）
    "lingxiao:car" => %{
      "do_take" => {Kantele.World.RoomActions.Lingxiao.Car.Take, :run}
    },
    # #46 lingxiao.comments.txt：厨房送饭（do_serve，门派门控 + ricewater 计数）
    "lingxiao:cook" => %{
      "do_serve" => {Kantele.World.RoomActions.Lingxiao.Cook.Serve, :run}
    },
    # #46 lingxiao.comments.txt：梅道摘花（do_pick，四间房共用，按房间区分梅色）
    "lingxiao:meiroad1" => %{
      "do_pick" => {Kantele.World.RoomActions.Lingxiao.Meiroad.Pick, :run}
    },
    "lingxiao:meiroad2" => %{
      "do_pick" => {Kantele.World.RoomActions.Lingxiao.Meiroad.Pick, :run}
    },
    "lingxiao:meiroad3" => %{
      "do_pick" => {Kantele.World.RoomActions.Lingxiao.Meiroad.Pick, :run}
    },
    "lingxiao:qianyuan" => %{
      "do_pick" => {Kantele.World.RoomActions.Lingxiao.Meiroad.Pick, :run}
    },
    # #46 lingxiao.comments.txt：温泉潜水（do_dive，内功门控）
    "lingxiao:water" => %{
      "do_dive" => {Kantele.World.RoomActions.Lingxiao.Water.Dive, :run}
    },
    "mingjiao:shandong" => %{
      "do_break" => {Kantele.World.RoomActions.Mingjiao.Shandong.Break, :run}
    },
    "xiakedao:midao4" => %{
      "do_break" => {Kantele.World.RoomActions.Xiakedao.Midao4.Break, :run}
    },
    "shenfeng:yongdao3" => %{
      "do_break" => {Kantele.World.RoomActions.Shenfeng.Yongdao3.Break, :run},
      # Task #1415：get huangjin fu from gate（黄金斧单件，需基本内功 > 200）
      "do_get" => {Kantele.World.RoomActions.LonelyBook, :run}
    },
    # 雪山山谷（Task #1415）：get zhongping from mash 取中平枪谱 + enter mash
    # 血刀门专属密道；do_get / do_enter 都由 LonelyBook 接管。
    "xuedao:sroad8" => %{
      "do_get" => {Kantele.World.RoomActions.LonelyBook, :run},
      "do_enter" => {Kantele.World.RoomActions.LonelyBook, :run}
    },
    # 还施水阁（Task #1415）：move jia 推书架取三种少林指法单件秘籍之一。
    "yanziwu:huanshi" => %{
      "do_move" => {Kantele.World.RoomActions.LonelyBook, :run}
    },
    # ---- 门/容器收尾批（P5-6）：瑶琴暗器 + 砸船桅杆 ----
    #   - yanziwu:tingyu：break qin → 梅花镖，qi<200 死、否则昏厥（无出口变化）
    #   - tulong:boat2：break boat/船（需背包持 stone）→ 3s 后桅杆尽倒 +
    #     房间 state "dao" + "long" 运行期房述覆盖（Room.LookEvent.long_description/1）
    "yanziwu:tingyu" => %{
      "do_break" => {Kantele.World.RoomActions.Yanziwu.Tingyu.Break, :run},
      # #39 听雨居九弦瑶琴：tan/play qin → 沉入 yanziwu:hu，10s mantuo 到 hupan。
      "do_tan" => {Kantele.World.RoomActions.Yanziwu.Tingyu.Tan, :run}
    },
    # #39 晓寒厅：sit chair / tap|knock desk|table（素素上茶链）。
    "yanziwu:xiaoting" => %{
      "do_sit" => {Kantele.World.RoomActions.Yanziwu.Xiaoting, :run},
      "do_tap" => {Kantele.World.RoomActions.Yanziwu.Xiaoting, :run}
    },
    "tulong:boat2" => %{
      "do_break" => {Kantele.World.RoomActions.Tulong.Boat2.Break, :run}
    },
    # #63 屠龙：boat3 跳甲板、haigang 参加扬刀立威大会、road1 离开万安寺
    "tulong:boat3" => %{
      "do_jump" => {Kantele.World.RoomActions.Tulong.Boat3.Jump, :run}
    },
    "tulong:haigang" => %{
      "do_accept" => {Kantele.World.RoomActions.Tulong.Haigang.Accept, :run}
    },
    "tulong:road1" => %{
      "do_leave" => {Kantele.World.RoomActions.Tulong.Road1.Leave, :run}
    },
    # ---- 动态出口消费端第四批（P5-4aj）----
    # `do_push` 推门/推石壁/推草丛/推大床一类：8 个房间共用 `RoomActions.Push`
    # 共享原语（内力/最大内力/臂力/技能门控、开出口、扣内力、定时关、邻居占用判定）。
    # 各房只留「参数校验 + 条件门控 + 文案」。
    #   - guanwai:jingxiu / huashan:xiaolu2：双向门 + 邻居 xiuxishi 占用判定 + 10s 自关
    #   - hengyang:liufugate：需玩家临时标记 marks + 5s 自关
    #   - lingxiao:didi：max_neili>=500 + 5s 自关（无参，恒拦截）
    #   - wanjiegu:entrance：草丛/grass + 10s 自关
    #   - xiakedao:dating：neili>=100 开屏风后甬道、扣 100、5s 自关
    #   - xiakedao:yadi：需 yadi_swim 临时标记 + neili>150、扣 150、5s 自关
    #   - changan:qunyuys8：query_str>=30 开床下暗格、5s 自关
    "guanwai:jingxiu" => %{
      "do_push" => {Kantele.World.RoomActions.Guanwai.Jingxiu.Push, :run},
      # P5-6 收尾：do_knock 与 guanwai:jingxiu 的 do_push 同房，共用 RestKnock 原语
      "do_knock" => {Kantele.World.RoomActions.Guanwai.Jingxiu.Knock, :run},
      # #64 踢门：do_kick 同房，qi<40 昏厥 / qi<100 受创 / 否则踹开南门并 10s 自关
      "do_kick" => {Kantele.World.RoomActions.Guanwai.Jingxiu.Kick, :run}
    },
    "huashan:xiaolu2" => %{
      "do_push" => {Kantele.World.RoomActions.Huashan.Xiaolu2.Push, :run},
      # P5-6 收尾：do_knock 与 huashan:xiaolu2 的 do_push 同房，共用 RestKnock 原语
      "do_knock" => {Kantele.World.RoomActions.Huashan.Xiaolu2.Knock, :run},
      # #64 do_kick door|men：内力 <40/100 两档反噬，>=100 踹开竹门并定时自关
      "do_kick" => {Kantele.World.RoomActions.Huashan.Xiaolu2.Kick, :run}
    },
    "hengyang:liufugate" => %{
      "do_push" => {Kantele.World.RoomActions.Hengyang.Liufugate.Push, :run},
      # P5-6 收尾：knock 写 marks/liufu，正是本房 do_push 的开门条件
      "do_knock" => {Kantele.World.RoomActions.Hengyang.Liufugate.Knock, :run}
    },
    # P5-6 收尾：揽月居暗语谜题入口（whisper/do_say 已实现）
    "yanziwu:lanyue" => %{
      "do_knock" => {Kantele.World.RoomActions.Yanziwu.Lanyue.Knock, :run},
      "do_say" => {Kantele.World.RoomActions.Yanziwu.Lanyue.Say, :run}
    },
    "lingxiao:didi" => %{
      "do_push" => {Kantele.World.RoomActions.Lingxiao.Didi.Push, :run}
    },
    "wanjiegu:entrance" => %{
      "do_push" => {Kantele.World.RoomActions.Wanjiegu.Entrance.Push, :run}
    },
    # #53 万劫谷后院 `push rock`：2 秒延时计数，满 9 次（第 10 次 push 时 check_trigger）开 north
    "wanjiegu:backyard" => %{
      "do_push" => {Kantele.World.RoomActions.Wanjiegu.Backyard.Push, :run}
    },
    "xiakedao:dating" => %{
      "do_push" => {Kantele.World.RoomActions.Xiakedao.Dating.Push, :run}
    },
    "xiakedao:yadi" => %{
      "do_push" => {Kantele.World.RoomActions.Xiakedao.Yadi.Push, :run}
    },
    "changan:qunyuys8" => %{
      "do_push" => {Kantele.World.RoomActions.Changan.Qunyuys8.Push, :run}
    },
    # ---- 动态出口消费端第五批（P5-4al）：do_knock / do_pull ----
    # 敲门/拉柜一类「参数命中即开单向或双向出口 + 定时关」的开门机关，共用
    # `RoomActions.KnockPull` 共享原语。`knock`/`pull` 均非全局命令，遮蔽不损失既有功能。
    #   - shaolin:guangchang1：knock gate/north 开 north↔smdian 双向门 + 10s 自关
    #   - wanjiegu:grassland：knock 段/duan 开 north→xiaoting 单向 + 10s 自关
    #   - quanzhen:diziju：pull cabinet 开 down→mishi 单向 + 8s 自关
    #   - quanzhen:fu_woshi：pull drawer 开 down→fu-midao 单向 + 5s 自关
    #   - wanjiegu:tree_hole：pull 大铁环/ring 开 enter→tunnel1 单向 + 10s 自关
    #   - meizhuang:gate：knock 铜环暗号 4-2-5-3 集齐后开 north↔tianjing 双向门 + 10s 自关
    #     （与 meizhuang:tianjing 的 open 打通同一组双向出口；暗号进度存 meta.temp["knock_step"]）
    "shaolin:guangchang1" => %{
      "do_knock" => {Kantele.World.RoomActions.Shaolin.Guangchang1.Knock, :run}
    },
    "wanjiegu:grassland" => %{
      "do_knock" => {Kantele.World.RoomActions.Wanjiegu.Grassland.Knock, :run}
    },
    "quanzhen:diziju" => %{
      "do_pull" => {Kantele.World.RoomActions.Quanzhen.Diziju.Pull, :run}
    },
    "quanzhen:fu_woshi" => %{
      "do_pull" => {Kantele.World.RoomActions.Quanzhen.FuWoshi.Pull, :run}
    },
    # #57 全真房间动作：砍灌木取茯苓 / 禅房静修 / 练功房打纸册与刺沙袋 / 膳堂领饭
    "quanzhen:baishulin4" => %{
      "do_kan" => {Kantele.World.RoomActions.Quanzhen.Baishulin4.Kan, :run}
    },
    "quanzhen:chanfang3" => %{
      "do_jingxiu" => {Kantele.World.RoomActions.Quanzhen.Chanfang3.Jingxiu, :run}
    },
    "quanzhen:liangong" => %{
      "do_strike" => {Kantele.World.RoomActions.Quanzhen.Liangong.Practice, :run},
      "do_finger" => {Kantele.World.RoomActions.Quanzhen.Liangong.Practice, :run}
    },
    "quanzhen:shantang" => %{
      "do_serve" => {Kantele.World.RoomActions.Quanzhen.Shantang.Serve, :run}
    },
    "wanjiegu:tree_hole" => %{
      "do_pull" => {Kantele.World.RoomActions.Wanjiegu.TreeHole.Pull, :run}
    },
    "meizhuang:gate" => %{
      "do_knock" => {Kantele.World.RoomActions.Meizhuang.Gate.Knock, :run}
    },
    # ---- 动态出口消费端第六批（P5-4am）：触发器型 do_circle/do_kan/do_mai/do_turn/do_unlock/do_use/do_zhan ----
    # 「参数命中 + 条件门控（臂力/内力/武器/钥匙/火折/临时标记）→ 开出口（多数定时自关）」
    # 型房间，共用 `RoomActions.Trigger` 共享原语。
    #   - heimuya:huoting：circle wan（str>=12）旋碗开/关 down↔didao1 双向，无定时关
    #   - shenlong:lin1：kan bush（持刀/剑 + neili>100，扣 50）开 north→lin2 + 20s 自关
    #   - xiakedao:gudi：mai/bury gu（neili>100，扣 100）开 east→midao6 + 5s 自关
    #   - beijing:aofu_shufang：turn bashou（marks/画2）开 down→aofu_mishi + 8s 自关
    #   - xueshan:chanshi：turn lunpan 开 down→midao + 8s 自关
    #   - jingzhou:houyuan：unlock men/east（须持 guifang key，钥匙消耗）开 east→dongxiang，无定时关
    #   - hengyang:inhole2：use fire（须持 fire）开 west→zigai1 + north→zigai2，无定时关
    #   - gumu:mishi1：ci brick（须持兵器，置 tmarks/砖）+ zhan brick（tmarks/砖>=1）
    #     开 down→houting + 5s 自关；do_ci 虽不改出口，但是 do_zhan 的前置门槛，一并移植
    # 跳过：huanggong:shufang（press desk 的暗门目标 huanggong:mishi 在 LPC 源中不存在，
    # 空目标死内容）。
    "heimuya:huoting" => %{
      "do_circle" => {Kantele.World.RoomActions.Heimuya.Huoting.Circle, :run}
    },
    "shenlong:lin1" => %{
      "do_kan" => {Kantele.World.RoomActions.Shenlong.Lin1.Kan, :run}
    },
    # 海滩：enter chuan 上船前往大海（haitan.c do_enter）
    "shenlong:haitan" => %{
      "do_enter" => {Kantele.World.RoomActions.Shenlong.Haitan.Enter, :run}
    },
    "xiakedao:gudi" => %{
      "do_mai" => {Kantele.World.RoomActions.Xiakedao.Gudi.Mai, :run}
    },
    "beijing:aofu_shufang" => %{
      "do_turn" => {Kantele.World.RoomActions.Beijing.AofuShufang.Turn, :run},
      # R6 do_xian：掀开画卷取把手，置位 marks/画2（do_turn 的前置）
      "do_xian" => {Kantele.World.RoomActions.Beijing.AofuShufang.Turn, :run}
    },
    "xueshan:chanshi" => %{
      "do_turn" => {Kantele.World.RoomActions.Xueshan.Chanshi.Turn, :run}
    },
    "jingzhou:houyuan" => %{
      "do_unlock" => {Kantele.World.RoomActions.Jingzhou.Houyuan.Unlock, :run}
    },
    # #59 jingzhou：江中铁索跳江（do_jump）→ 10% 淹死 / 否则昏厥
    "jingzhou:tiesuo" => %{
      "do_jump" => {Kantele.World.RoomActions.Jingzhou.Tiesuo.Jump, :run}
    },
    # #59 jingzhou：石矿炸山（do_zha）→ 置 temp["zha/山"]，封锁出口
    "jingzhou:shikuang1" => %{
      "do_zha" => {Kantele.World.RoomActions.Jingzhou.ShiKuang1.Zha, :run}
    },
    "jingzhou:shikuang2" => %{
      "do_zha" => {Kantele.World.RoomActions.Jingzhou.ShiKuang2.Zha, :run}
    },
    # #60 hengyang：UCL 已有 actions 的房间补齐 handler
    "hengyang:henshan_chufang" => %{
      "do_serve" => {Kantele.World.RoomActions.Hengyang.HenshanChufang.Serve, :run}
    },
    "hengyang:inhole3" => %{
      "do_use" => {Kantele.World.RoomActions.Hengyang.Inhole3.Use, :run},
      "do_zou" => {Kantele.World.RoomActions.Hengyang.Inhole3.Zou, :run}
    },
    "hengyang:ontree2" => %{
      "do_la" => {Kantele.World.RoomActions.Hengyang.Ontree2.La, :run},
      "do_tiao" => {Kantele.World.RoomActions.Hengyang.Ontree2.Tiao, :run}
    },
    "hengyang:tianquan_hole" => %{
      "do_ba" => {Kantele.World.RoomActions.Hengyang.TianquanHole.Ba, :run},
      "do_he" => {Kantele.World.RoomActions.Hengyang.TianquanHole.He, :run},
      "do_xue" => {Kantele.World.RoomActions.Hengyang.TianquanHole.Xue, :run}
    },
    "hengyang:xuanya" => %{
      "do_climb" => {Kantele.World.RoomActions.Hengyang.Xuanya.Climb, :run},
      "do_tiao" => {Kantele.World.RoomActions.Hengyang.Xuanya.Tiao, :run}
    },
    "hengyang:zigai4" => %{
      "do_use" => {Kantele.World.RoomActions.Hengyang.Zigai4.Use, :run},
      "do_zou" => {Kantele.World.RoomActions.Hengyang.Zigai4.Zou, :run}
    },
    "hengyang:inhole2" => %{
      "do_use" => {Kantele.World.RoomActions.Hengyang.Inhole2.Use, :run}
    },
    "gumu:mishi1" => %{
      "do_ci" => {Kantele.World.RoomActions.Gumu.Mishi1.Ci, :run},
      "do_zhan" => {Kantele.World.RoomActions.Gumu.Mishi1.Zhan, :run}
    },
    # 古墓后厅（Task #1415）：tang coffin 拓九阴真经（可克隆副本）+ niu lock 落密室。
    "gumu:houting" => %{
      "do_tang" => {Kantele.World.RoomActions.LonelyBook, :run},
      "do_niu" => {Kantele.World.RoomActions.LonelyBook, :run}
    },
    # ---- 动态出口消费端第七批（P5-4an）：移像/推石/推桌型 do_move + do_push ----
    # 「参数命中 + 属性门控（臂力/内力/最大内力/基本内功/基本拳）→ 推开出口（多数定时自关）」
    # 型房间，共用 `RoomActions.MoveStone` 共享原语。
    #   - emei:hcadadian：move xiang 开 down→midao + 8s
    #   - gumu:mumen：move shi 开 south→qianting + 5s
    #   - jingzhou:luan2 / tiezhang:wmfeng：move bei（str>=30 + force>=100）开 enter→tomb/shijie_1
    #     + 10s；玩家 write + 房间广播（排除行动者）
    #   - jinshe:yongdao2：move stone（neili>=1500 + str>=35，扣 1000）开 north→shandong + 5s
    #   - kaifeng:hh_xiaozhu：move zhuo（max_neili>=1000；非红花会且余鱼同在席被喝退）
    #     开 down→hh_mishi + 10s；成功也清内力
    #   - shaolin:beilin2：move stone（max_neili>=1000）开 down→beilin3，无定时关
    #   - shenfeng:yushi：move table（须 marks/爬1，读完即删）开 enter↔yongdao5 双向，无定时关
    #   - wudang:nanyangong：move xiang 开 down↔nanyan0 双向 + 3s（两侧播报、只删本房）
    #   - wudu:huating2：move lu 开 down→midao + 8s
    #   - hengyang:outzigai1：push/tui bi（neili>=1500 + unarmed>=80）开 enter↔zigaihole 双向
    #     + 13s；房间级 temp marks/推 同步回收（look bi 的 room_temp_tiers 依赖它）
    #   - shenfeng:shenfeng：move sand 清沙 6 层（房间 mark/sand 计数 + busy 2）；
    #     push gate（force>=300 + sand>=5 + neili>=1500）开 enter↔yongdao1 双向并扣 1000 内力，
    #     失败则震落山脚（move + receive_wound("qi",200) + unconcious）
    "emei:hcadadian" => %{
      "do_move" => {Kantele.World.RoomActions.Emei.Hcadadian.Move, :run}
    },
    "gumu:mumen" => %{
      "do_move" => {Kantele.World.RoomActions.Gumu.Mumen.Move, :run}
    },
    "jingzhou:luan2" => %{
      "do_move" => {Kantele.World.RoomActions.Jingzhou.Luan2.Move, :run},
      # #59 jingzhou：乱葬岗看碑（look_bei）→ 显示凌霜华之墓 ASCII 碑文
      "look_bei" => {Kantele.World.RoomActions.Jingzhou.Luan2.LookBei, :run}
    },
    "tiezhang:wmfeng" => %{
      "do_move" => {Kantele.World.RoomActions.Tiezhang.Wmfeng.Move, :run}
    },
    "jinshe:yongdao2" => %{
      "do_move" => {Kantele.World.RoomActions.Jinshe.Yongdao2.Move, :run}
    },
    "jinshe:shandong" => %{
      "do_think" => {Kantele.World.RoomActions.Jinshe.Shandong, :run},
      "do_pull" => {Kantele.World.RoomActions.Jinshe.Shandong, :run}
    },
    "kaifeng:hh_chufang" => %{
      "do_serve" => {Kantele.World.RoomActions.Kaifeng.HhChufang.Serve, :run}
    },
    "kaifeng:hh_xiaozhu" => %{
      "do_move" => {Kantele.World.RoomActions.Kaifeng.HhXiaozhu.Move, :run}
    },
    # #59 kaifeng #7：藏剑楼二层 zou 走八卦练连环迷踪腿；三层/密室 think 参悟墙上剑法/拳法
    "kaifeng:hh_jianlou2" => %{
      "do_zou" => {Kantele.World.RoomActions.Kaifeng.HhJianlou2.Zou, :run}
    },
    "kaifeng:hh_jianlou3" => %{
      "do_think" => {Kantele.World.RoomActions.Kaifeng.HhJianlou3.Think, :run}
    },
    "kaifeng:hh_mishi" => %{
      "do_think" => {Kantele.World.RoomActions.Kaifeng.HhMishi.Think, :run}
    },
    "shaolin:beilin2" => %{
      "do_move" => {Kantele.World.RoomActions.Shaolin.Beilin2.Move, :run}
    },
    "wudang:nanyangong" => %{
      "do_move" => {Kantele.World.RoomActions.Wudang.Nanyangong.Move, :run}
    },
    # #45 wudang.comments.txt：藏经阁静修（do_jingxiu，太教技能）
    "wudang:cangjingge" => %{
      "do_jingxiu" => {Kantele.World.RoomActions.Wudang.Cangjingge.Jingxiu, :run}
    },
    # #45 wudang.comments.txt：广场纵身（do_float，梯云纵/轻功/内力门控）
    "wudang:guangchang" => %{
      "do_float" => {Kantele.World.RoomActions.Wudang.Guangchang.Float, :run}
    },
    # #45 wudang.comments.txt：果园摘果（do_zhai，人参果树 guocount 计数）
    "wudang:gyroad2" => %{
      "do_zhai" => {Kantele.World.RoomActions.Wudang.Gyroad2.Zhai, :run}
    },
    # #45 wudang.comments.txt：石柱静思（do_mianbi，literate/taoism 门控）
    "wudang:shizhu" => %{
      "do_mianbi" => {Kantele.World.RoomActions.Wudang.Shizhu.Mianbi, :run}
    },
    # #45 wudang.comments.txt：青石大道纵身（do_float，更高门控阈值）
    "wudang:wdroad5" => %{
      "do_float" => {Kantele.World.RoomActions.Wudang.Wdroad5.Float, :run}
    },
    "wudu:huating2" => %{
      "do_move" => {Kantele.World.RoomActions.Wudu.Huating2.Move, :run}
    },
    "hengyang:outzigai1" => %{
      "do_push" => {Kantele.World.RoomActions.Hengyang.Outzigai1.Push, :run},
      # `do_tiao`（tiao/jump down）走地形穿越数据表：轻功<120 摔落昏倒，否则稳稳落地。
      # 本房 `valid_leave` 拦掉了 `down` 出口，缺此 handler 玩家会被困在突石上。
      "do_tiao" => {Kantele.World.RoomActions.TerrainMove, :run}
    },
    "room:qianting" => %{
      "do_push" => {Kantele.World.RoomActions.Room.Panlong.Qianting.Push, :run},
      "do_close" => {Kantele.World.RoomActions.Room.Panlong.Qianting.Close, :run}
    },
    "room:zoudao" => %{
      "do_push" => {Kantele.World.RoomActions.Room.Panlong.Zoudao.Push, :run},
      "do_close" => {Kantele.World.RoomActions.Room.Panlong.Zoudao.Close, :run}
    },
    # ---- 地形穿越类消费端（P5-4aq-A）：攀爬/跳跃/渡水/穿潭 ----
    # 11 间房共用 `RoomActions.TerrainMove` 数据驱动 handler（按 {room_id, 归一化动词}
    # 查表）。动词别名在 handler 内归一：pa→climb、tiao→jump、you→swim。
    #   - hengyang:outzhushendong：climb teng（qi<100 摔落）
    #   - hengyang:outzigai：climb stone（静默提示+位移）/ tiao stone（必摔晕）
    #   - hengyang:shuiliandong：tiao pubu/瀑布（按轻功分三档）
    #   - hengyang:xuanyadi：climb teng（qi 门控）/ tree（静默位移）
    #   - jueqing:eyutan1/eyutan3：cross tan（轻功>120 过潭/落深潭）
    #   - jueqing:eyutan2：swim bank（游回岸上）
    #   - jueqing:ontree1：jump down（跳下枣树）/ ontree3：climb teng（爬出石窟）
    #   - jueqing:undertan：climb tree（爬上枣树）/ underya2：jump tan（入潭到寒潭尽头）
    "hengyang:outzhushendong" => %{
      "do_climb" => {Kantele.World.RoomActions.TerrainMove, :run}
    },
    "hengyang:outzigai" => %{
      "do_climb" => {Kantele.World.RoomActions.TerrainMove, :run},
      "do_tiao" => {Kantele.World.RoomActions.TerrainMove, :run}
    },
    "hengyang:shuiliandong" => %{
      "do_tiao" => {Kantele.World.RoomActions.TerrainMove, :run}
    },
    "hengyang:xuanyadi" => %{
      "do_climb" => {Kantele.World.RoomActions.TerrainMove, :run}
    },
    "jueqing:eyutan1" => %{
      "do_cross" => {Kantele.World.RoomActions.TerrainMove, :run}
    },
    "jueqing:eyutan2" => %{
      "do_swim" => {Kantele.World.RoomActions.TerrainMove, :run}
    },
    "jueqing:eyutan3" => %{
      "do_cross" => {Kantele.World.RoomActions.TerrainMove, :run}
    },
    "jueqing:ontree1" => %{
      "do_jump" => {Kantele.World.RoomActions.TerrainMove, :run}
    },
    "jueqing:ontree3" => %{
      "do_climb" => {Kantele.World.RoomActions.TerrainMove, :run}
    },
    "jueqing:undertan" => %{
      "do_climb" => {Kantele.World.RoomActions.TerrainMove, :run}
    },
    "jueqing:underya2" => %{
      "do_jump" => {Kantele.World.RoomActions.TerrainMove, :run}
    },
    # ---- 绝情谷「硬房」消费端（P5-4aq-B）：duanchang/underya/xiangfang1/jianshi ----
    # 这 4 间房 LPC 的 `do_*` 含「延时移动（call_out）」「房间 state 机关位」
    # 「单例物品实例化」三类语义，无法走数据驱动的 TerrainMove，各写一个专用模块。
    #   - duanchang：do_jump（tiao/jump）两步跳崖 → 延时 trap/effect 落到 underya + 昏厥
    #   - underya：do_bao（抱石）/do_climb（爬藤）/do_jump（潜水）含延时出水回岸
    #   - xiangfang1：do_turn（转花盆开/关暗道房间 state marks/转）/do_jump（跳洞
    #     须机关已开，延时落到 eyutan2，并跨房向 eyutan1 广播）
    #   - jianshi：do_pull（拉画置 marks/拉）/do_pick（取君子剑/淑女剑，单例物品实例化）
    #   - chufang：do_serve（绝情谷弟子门控 + 馒头/清水 + ricewater 计数发物，#32）
    "jueqing:chufang" => %{
      "do_serve" => {Kantele.World.RoomActions.Jueqing.Chufang, :run}
    },
    "jueqing:duanchang" => %{
      "do_jump" => {Kantele.World.RoomActions.Jueqing.Duanchang, :run}
    },
    "jueqing:underya" => %{
      "do_bao" => {Kantele.World.RoomActions.Jueqing.Underya, :run},
      "do_climb" => {Kantele.World.RoomActions.Jueqing.Underya, :run},
      "do_jump" => {Kantele.World.RoomActions.Jueqing.Underya, :run}
    },
    "jueqing:xiangfang1" => %{
      "do_turn" => {Kantele.World.RoomActions.Jueqing.Xiangfang1, :run},
      "do_jump" => {Kantele.World.RoomActions.Jueqing.Xiangfang1, :run}
    },
    "jueqing:jianshi" => %{
      "do_pull" => {Kantele.World.RoomActions.Jueqing.Jianshi, :run},
      "do_pick" => {Kantele.World.RoomActions.Jueqing.Jianshi, :run}
    },
    # ---- P5-8 通信中继·载具：`on_board` 定时载具（heimuya 吊篮 / guiyun 渡船）----
    # 这 4 间房 UCL 已有 `actions`（insert / yell / cross / shang），转换器直写出
    # handler 名；本批把它们统一接到 `Vehicle.Trigger`（数据驱动，按 room_id 查配置
    # 启动 check_trigger→on_board→arrive→close_passage 四步定时链路）。详见
    # `room_actions/vehicle.ex` 与 `room_actions/vehicle_trigger.ex`。
    #   - heimuya:up2 / up3：insert 吊篮（basket）→ up3 / up4
    #   - guiyun:taihu / matou：yell / cross / shang 渡船（duchuan）→ matou / taihu
    "heimuya:up2" => %{
      "do_insert" => {Kantele.World.RoomActions.Vehicle.Trigger, :run}
    },
    "heimuya:up3" => %{
      "do_insert" => {Kantele.World.RoomActions.Vehicle.Trigger, :run}
    },
    # #50 黑木崖山崖/日月坪：do_float（纵身跃崖）+ do_enter（入吊篮）
    "heimuya:shanya3" => %{
      "do_float" => {Kantele.World.RoomActions.Heimuya.Shanya3.Float, :run},
      "do_enter" => {Kantele.World.RoomActions.Heimuya.Shanya3.Enter, :run}
    },
    "heimuya:up1" => %{
      "do_float" => {Kantele.World.RoomActions.Heimuya.Up1.Float, :run}
    },
    # 黑木崖吊篮第三程：do_insert（插入卡牌启动吊篮 → 成德殿）
    "heimuya:up4" => %{
      "do_insert" => {Kantele.World.RoomActions.Vehicle.Trigger, :run}
    },
    # #37 归云庄：do_yell / do_cross / do_shang 保留完整 arg 校验与分支，
    # 船家触发的 check_trigger 四步链路委托 Vehicle.check_trigger/3。
    "guiyun:taihu" => %{
      "do_yell" => {Kantele.World.RoomActions.Guiyun.Boat, :run},
      "do_cross" => {Kantele.World.RoomActions.Guiyun.Boat, :run}
    },
    "guiyun:matou" => %{
      "do_yell" => {Kantele.World.RoomActions.Guiyun.Boat, :run},
      "do_cross" => {Kantele.World.RoomActions.Guiyun.Boat, :run},
      "do_shang" => {Kantele.World.RoomActions.Guiyun.Boat, :run}
    },
    # 逍遥派酒家 order（点菜，发放米饭+水碗，按房间 state :ricewater 计数）。
    # UCL shantang 已挂 actions = { order = "do_order" }。
    "xiaoyao:shantang" => %{
      "do_order" => {Kantele.World.RoomActions.Xiaoyao.Shanthang.Order, :run}
    },
    # ---- 无间道（P4-F）：say/enter/smash 三动词 ----
    # LPC `d/death/liudaolunhui/wujiandao.c` 的 init() 注册了 say/enter/smash 三动词。
    # do_say：诵诗授予无间闪电；do_enter：转世进入动画；do_smash：无间闪电神力攻击。
    "death:wujiandao" => %{
      "do_say" => {Kantele.World.RoomActions.Death.WujiandaoSay, :run},
      "do_enter" => {Kantele.World.RoomActions.Death.WujiandaoEnter, :run},
      "do_smash" => {Kantele.World.RoomActions.Death.WujiandaoSmash, :run}
    },

    # ---- 地府：地阴敲晶体（diyin qiao） ----
    # LPC `d/death/diyin.c`：add_action("do_qiao", "qiao")，敲晶体可获地阴血脉。
    "death:diyin" => %{
      "do_qiao" => {Kantele.World.RoomActions.Death.Diyin.Qiao, :run}
    },

    # ---- 地府：背阴山后（emptyroom get） ----
    # LPC `d/death/emptyroom.c`：init() 注册 eat/get/kill/fight/cast/bian/fly/look/l/perform/steal
    # 全部走 do_get，return 1 阻断。Elixir 侧直接返回原 conn（不做任何变更）。
    "death:emptyroom" => %{
      "do_get" => {Kantele.World.RoomActions.Death.Emptyroom.Get, :run}
    },

    # ---- 地府：轮回司（lunhuisi move/say/turn） ----
    # LPC `d/death/lunhuisi.c`：move/push/pull→do_move，say→do_say，turn→do_turn。
    # do_move 仅拦截 "table"；do_say 诵"天地崩裂时"触发石盘；do_turn 转轮盘开下方出口。
    "death:lunhuisi" => %{
      "do_move" => {Kantele.World.RoomActions.Death.Lunhuisi.Move, :run},
      "do_say" => {Kantele.World.RoomActions.Death.Lunhuisi.Say, :run},
      "do_turn" => {Kantele.World.RoomActions.Death.Lunhuisi.Turn, :run}
    },

    # ---- 地府：奈河桥（qiao1 move/jump/tiao） ----
    # LPC `d/death/qiao1.c`：jump/tiao→do_move，跳桥前需 hell_quest/锁阳丹 或 无孟婆在场。
    "death:qiao1" => %{
      "do_move" => {Kantele.World.RoomActions.Death.Qiao1.Move, :run}
    },

    # ---- 地府：青龙洞（qinglongtan move/xun） ----
    # LPC `d/death/qinglongtan.c`：enter→do_move（跳寒流旋涡），xun→do_xun（搜寻青龙）。
    "death:qinglongtan" => %{
      "do_move" => {Kantele.World.RoomActions.Death.Qinglongtan.Move, :run},
      "do_xun" => {Kantele.World.RoomActions.Death.Qinglongtan.Xun, :run}
    },

    # ---- 郭府打工闭环（P5 补全 yelvqi 打工闭环）：五工作房动词 ----
    # 各房 `actions` 由 UCL 绑定 verb→handler 名（sao/chu/jiao/pi/ju），全部复用
    # 同一配置驱动模块 `Wuguan.Work`，按 room_id 查配置（job/参数词/进度 mark/
    # 完成 mark/管事）。柴房(guofu_chaifang) 与木房(guofu_mufang) 的 verb 都映射
    # 到 handler 名 "do_pi"，房间级注册表各自指向本模块即可。
    "wuguan:guofu_mafang" => %{
      "do_sao" => {Kantele.World.RoomActions.Wuguan.Work, :run}
    },
    "wuguan:guofu_caidi1" => %{
      "do_chu" => {Kantele.World.RoomActions.Wuguan.Work, :run}
    },
    "wuguan:guofu_caidi2" => %{
      "do_jiao" => {Kantele.World.RoomActions.Wuguan.Work, :run}
    },
    "wuguan:guofu_chaifang" => %{
      "do_pi" => {Kantele.World.RoomActions.Wuguan.Work, :run}
    },
    "wuguan:guofu_mufang" => %{
      "do_pi" => {Kantele.World.RoomActions.Wuguan.Work, :run}
    },

    # ---- 文庙 / 武庙二楼：pray 祈福（死亡保护丹来源，T7）----
    # LPC `d/beijing/wenmiao.c`：生日祝福（age>15 且 age_month==1）发潜能 +
    #   `skybook/guard/death +1`；`d/city/wumiao2.c`：节假日祈福按倍率设
    #   `skybook/guard/death`（手机/周末/公历节日/农历节日逐项加倍）。
    # 两房 UCL 早已写 `actions = { pray = "do_pray" }`，此前无 handler 注册。
    "beijing:wenmiao" => %{
      "do_pray" => {Kantele.World.RoomActions.Beijing.Wenmiao.Pray, :run}
    },
    "city:wumiao2" => %{
      "do_pray" => {Kantele.World.RoomActions.City.Wumiao2.Pray, :run}
    },

    # ---- 丐帮：密室参悟杖法 / 树洞下密道 goto（#16 gaibang.comments.txt）----
    # LPC `d/gaibang/mishi.c:do_think`（think wall）与
    # `d/gaibang/undertre.c:do_goto`（goto <城市>，含 3 秒延时 arrival）。
    "gaibang:mishi" => %{
      "do_think" => {Kantele.World.RoomActions.Gaibang.Mishi.Think, :run}
    },
    "gaibang:undertre" => %{
      "do_goto" => {Kantele.World.RoomActions.Gaibang.Undertre.Goto, :run}
    },

    # 灵州：努儿海 do_join("join yipintang") — 一品堂接引，见 lingzhou/nuerhai_join.ex
    "lingzhou:yipinjieyin" => %{
      "do_join" => {Kantele.World.RoomActions.Lingzhou.Nuerhai.Join, :run}
    },

    # #55 洛阳苗园：peiyu / jiaoshui 种花三步流程（d/luoyang/miaoyuan.c）
    "luoyang:miaoyuan" => %{
      "do_peiyu" => {Kantele.World.RoomActions.Luoyang.Miaoyuan, :run},
      "do_jiaoshui" => {Kantele.World.RoomActions.Luoyang.Miaoyuan, :run}
    },

    # 高昌大殿：do_think 参悟佛像基本拳脚（gaochang/dadian.c）
    "gaochang:dadian" => %{
      "do_think" => {Kantele.World.RoomActions.Gaochang.Dadian.Think, :run}
    },

    # 高昌大门：do_turn 扭门环开密道（gaochang/entrance.c）
    "gaochang:entrance" => %{
      "do_turn" => {Kantele.World.RoomActions.Gaochang.Entrance.Turn, :run}
    },

    # 灵鹫宫百丈涧：do_zou 走铁索向仙愁门（lingjiu/jian.c）
    "lingjiu:jian" => %{
      "do_zou" => {Kantele.World.RoomActions.Lingjiu.Jian.Zou, :run}
    },

    # 村庄：玄坛庙 do_enter("hole") — marks/王 时钻洞进小棚子，见 village/temple1/enter.ex
    "village:temple1" => %{
      "do_enter" => {Kantele.World.RoomActions.Village.Temple1.Enter, :run}
    },

    # #31 天界云梯 do_move（d/sky/sky1.c–sky5.c，守卫拦阻 + 逐层瞬移）
    "sky:sky1" => %{
      "do_move" => {Kantele.World.RoomActions.Sky.Yunti, :run}
    },
    "sky:sky2" => %{
      "do_move" => {Kantele.World.RoomActions.Sky.Yunti, :run}
    },
    "sky:sky3" => %{
      "do_move" => {Kantele.World.RoomActions.Sky.Yunti, :run}
    },
    "sky:sky4" => %{
      "do_move" => {Kantele.World.RoomActions.Sky.Yunti, :run}
    },
    "sky:sky5" => %{
      "do_move" => {Kantele.World.RoomActions.Sky.Yunti, :run}
    },

    # #35 中原苗家：chufang do_serve、houyuan do_think、shufang do_think/do_canwu
    "zhongzhou:miaojia_chufang" => %{
      "do_serve" => {Kantele.World.RoomActions.Zhongzhou.MiaojiaChufang, :run}
    },
    "zhongzhou:miaojia_houyuan" => %{
      "do_think" => {Kantele.World.RoomActions.Zhongzhou.MiaojiaHouyuan, :run}
    },
    "zhongzhou:miaojia_shufang" => %{
      "do_think" => {Kantele.World.RoomActions.Zhongzhou.MiaojiaShufang, :run},
      "do_canwu" => {Kantele.World.RoomActions.Zhongzhou.MiaojiaShufang, :run}
    },

    # #37 归云庄：chufang do_serve（桃花岛门控 + 粽子/香茶 + ricewater）、
    # qianyuan do_ride / taohua（白雕飞桃花岛）、matou/taihu 渡船与战船
    "guiyun:chufang" => %{
      "do_serve" => {Kantele.World.RoomActions.Guiyun.Chufang, :run}
    },
    "guiyun:qianyuan" => %{
      "do_ride" => {Kantele.World.RoomActions.Guiyun.Qianyuan, :run}
    },
    # #38 桃花岛：chufang do_serve、damen do_ride/taohua、haitan do_enter/rtaohua、
    # mudi do_push/check_trigger/close_passage/reset
    "taohua:chufang" => %{
      "do_serve" => {Kantele.World.RoomActions.Taohua.Chufang, :run}
    },
    "taohua:damen" => %{
      "do_ride" => {Kantele.World.RoomActions.Taohua.Damen, :run}
    },
    "taohua:haitan" => %{
      "do_enter" => {Kantele.World.RoomActions.Taohua.Haitan, :run}
    },
    "taohua:mudi" => %{
      "do_push" => {Kantele.World.RoomActions.Taohua.Mudi, :run}
    },
    # #40 梅庄：牢房搬人取拓本、密室跳书架、偏房推鹦鹉眼睛入密室。
    "meizhuang:laofang" => %{
      "do_move" => {Kantele.World.RoomActions.Meizhuang.Laofang.Move, :run}
    },
    "meizhuang:mishi" => %{
      "do_jump" => {Kantele.World.RoomActions.Meizhuang.Mishi.Jump, :run}
    },
    "meizhuang:neitang" => %{
      "do_push" => {Kantele.World.RoomActions.Meizhuang.Neitang.Push, :run}
    },
    # ---- #42 shenfeng.comments.txt：独木桥/翡翠池/神峰攀爬/黑暗石室火折 ----
    "shenfeng:bridge1" => %{
      "do_zou" => {Kantele.World.RoomActions.Shenfeng.Bridge.Zou, :run}
    },
    "shenfeng:bridge2" => %{
      "do_zou" => {Kantele.World.RoomActions.Shenfeng.Bridge.Zou, :run}
    },
    "shenfeng:feicui1" => %{
      "do_jump" => {Kantele.World.RoomActions.Shenfeng.Feicui1.Jump, :run}
    },
    "shenfeng:feicui2" => %{
      "do_climb" => {Kantele.World.RoomActions.Shenfeng.Feicui2.Climb, :run},
      "do_zuan" => {Kantele.World.RoomActions.Shenfeng.Feicui2.Zuan, :run}
    },
    "shenfeng:shanjiao" => %{
      "do_climb" => {Kantele.World.RoomActions.Shenfeng.Shanjiao.Climb, :run}
    },
    "shenfeng:shishi" => %{
      "do_tiao" => {Kantele.World.RoomActions.Shenfeng.Shishi.Tiao, :run},
      "do_use" => {Kantele.World.RoomActions.Shenfeng.Shishi.Use, :run}
    },
    "shenfeng:yongdao1" => %{
      "do_tiao" => {Kantele.World.RoomActions.Shenfeng.Yongdao1.Tiao, :run},
      "do_use" => {Kantele.World.RoomActions.Shenfeng.Yongdao1.Use, :run}
    },
    "shenfeng:shenfeng" => %{
      "do_climb" => {Kantele.World.RoomActions.Shenfeng.Shenfeng.Climb, :run},
      "do_move" => {Kantele.World.RoomActions.Shenfeng.Shenfeng.Sand, :run},
      "do_push" => {Kantele.World.RoomActions.Shenfeng.Shenfeng.Push, :run}
    },
    "shenfeng:yushi" => %{
      "do_climb" => {Kantele.World.RoomActions.Shenfeng.Yushi.Climb, :run},
      "do_move" => {Kantele.World.RoomActions.Shenfeng.Yushi.Move, :run}
    },
    # #43 襄阳：聚义馆厨房 do_serve（发高粱米饭+野菜汤，ricewater 计数）
    "xiangyang:juyichufang" => %{
      "do_serve" => {Kantele.World.RoomActions.Xiangyang.Juyichufang.Serve, :run}
    },
    # #54 西域：日月后洞移石桌/取神木王鼎、丝绸之路爬沙山、天山山路跳深涧
    "xiyu:houdong" => %{
      "do_move" => {Kantele.World.RoomActions.Xiyu.Houdong, :run_move},
      "do_pick" => {Kantele.World.RoomActions.Xiyu.Houdong, :run_pick}
    },
    "xiyu:silk3" => %{
      "do_climb" => {Kantele.World.RoomActions.Xiyu.Silk3.Climb, :run}
    },
    "xiyu:tianroad3" => %{
      "do_jump" => {Kantele.World.RoomActions.Xiyu.Tianroad.Jump, :run}
    },
    "xiyu:tianroad4" => %{
      "do_jump" => {Kantele.World.RoomActions.Xiyu.Tianroad.Jump, :run}
    },
    # #61 明教：地道试走、昆仑谷底攀爬/钻洞/捉鱼、神木攀爬、密室磕头、棋局机关、悬天石跃崖
    "mingjiao:didao1" => %{
      "do_zou" => {Kantele.World.RoomActions.Mingjiao.Didao1.Zou, :run}
    },
    "mingjiao:didao2" => %{
      "do_zou" => {Kantele.World.RoomActions.Mingjiao.Didao2.Zou, :run}
    },
    "mingjiao:gudi1" => %{
      "do_climb" => {Kantele.World.RoomActions.Mingjiao.Gudi1.Climb, :run}
    },
    "mingjiao:gudi2" => %{
      "do_climb" => {Kantele.World.RoomActions.Mingjiao.Gudi2.Climb, :run},
      "do_enter" => {Kantele.World.RoomActions.Mingjiao.Gudi2.Enter, :run}
    },
    "mingjiao:gudi5" => %{
      "do_zhuo" => {Kantele.World.RoomActions.Mingjiao.Gudi5.Zhuo, :run}
    },
    "mingjiao:jmqshenmu" => %{
      "do_climb" => {Kantele.World.RoomActions.Mingjiao.Jmqshenmu.Climb, :run}
    },
    "mingjiao:mishi" => %{
      "do_ketou" => {Kantele.World.RoomActions.Mingjiao.Mishi.Ketou, :run}
    },
    "mingjiao:rjqmenlou3" => %{
      "do_sit" => {Kantele.World.RoomActions.Mingjiao.Rjqmenlou3.Sit, :run},
      "do_push" => {Kantele.World.RoomActions.Mingjiao.Rjqmenlou3.Push, :run}
    },
    "mingjiao:xuantianshi" => %{
      "do_tiao" => {Kantele.World.RoomActions.Mingjiao.Xuantianshi.Tiao, :run}
    },
    # #62 侠客岛：茶室/谷底/瀑布/望云台/崖底/渔港/海滩/石室参悟
    "xiakedao:chashi" => %{
      "do_sit" => {Kantele.World.RoomActions.Xiakedao.Chashi.Sit, :run}
    },
    "xiakedao:gudi" => %{
      "do_mai" => {Kantele.World.RoomActions.Xiakedao.Gudi.Mai, :run},
      "do_climb" => {Kantele.World.RoomActions.Xiakedao.Gudi.Climb, :run},
      "do_swim" => {Kantele.World.RoomActions.Xiakedao.Gudi.Swim, :run}
    },
    "xiakedao:pubu" => %{
      "do_jump" => {Kantele.World.RoomActions.Xiakedao.Pubu.Jump, :run},
      "do_plump" => {Kantele.World.RoomActions.Xiakedao.Pubu.Plump, :run}
    },
    "xiakedao:wangyun" => %{
      "do_take" => {Kantele.World.RoomActions.Xiakedao.Wangyun.Take, :run}
    },
    "xiakedao:yadi" => %{
      "do_push" => {Kantele.World.RoomActions.Xiakedao.Yadi.Push, :run},
      "do_climb" => {Kantele.World.RoomActions.Xiakedao.Yadi.Climb, :run},
      "do_swim" => {Kantele.World.RoomActions.Xiakedao.Yadi.Swim, :run}
    },
    "xiakedao:haigang" => %{
      "do_enter" => {Kantele.World.RoomActions.Xiakedao.Haigang.Enter, :run}
    },
    "xiakedao:haitan" => %{
      "do_enter" => {Kantele.World.RoomActions.Xiakedao.Haitan.Enter, :run}
    },
    "xiakedao:shidong2" => %{
      "do_think" => {Kantele.World.RoomActions.Xiakedao.Shidong.Think, :run}
    },
    "xiakedao:shidong4" => %{
      "do_think" => {Kantele.World.RoomActions.Xiakedao.Shidong.Think, :run}
    },
    "xiakedao:shidong7" => %{
      "do_think" => {Kantele.World.RoomActions.Xiakedao.Shidong.Think, :run},
      "do_canwu" => {Kantele.World.RoomActions.Xiakedao.Shidong7.Canwu, :run}
    },
    "xiakedao:shidong10" => %{
      "do_canwu" => {Kantele.World.RoomActions.Xiakedao.Shidong10.Canwu, :run}
    },

    # ---- #64 huashan.comments.txt 全量迁移 ----
    "huashan:buwei2" => %{
      "do_move" => {Kantele.World.RoomActions.Huashan.Buwei2.Move, :run}
    },
    "huashan:chufang" => %{
      "do_serve" => {Kantele.World.RoomActions.Huashan.Chufang.Serve, :run}
    },
    "huashan:jinshedong" => %{
      "do_climb" => {Kantele.World.RoomActions.Huashan.Jinshedong, :run},
      "do_ba" => {Kantele.World.RoomActions.Huashan.Jinshedong, :run},
      "do_wa" => {Kantele.World.RoomActions.Huashan.Jinshedong, :run}
    },
    "huashan:jushi" => %{
      "do_move" => {Kantele.World.RoomActions.Huashan.Jushi, :run},
      "do_pick" => {Kantele.World.RoomActions.Huashan.Jushi, :run}
    },
    "huashan:jzroad5" => %{
      "do_use" => {Kantele.World.RoomActions.Huashan.Jzroad5, :run},
      "do_zuan" => {Kantele.World.RoomActions.Huashan.Jzroad5, :run}
    },
    "huashan:kuihua_1" => %{
      "do_look" => {Kantele.World.RoomActions.Huashan.Kuihua1, :run}
    },
    "huashan:kuihua_2" => %{
      "do_climb" => {Kantele.World.RoomActions.Huashan.Kuihua2, :run}
    },
    "huashan:lockroom1" => %{
      "do_move" => {Kantele.World.RoomActions.Huashan.LockPuzzle, :run}
    },
    "huashan:lockroom2" => %{
      "do_move" => {Kantele.World.RoomActions.Huashan.LockPuzzle, :run}
    },
    "huashan:lockroom3" => %{
      "do_move" => {Kantele.World.RoomActions.Huashan.LockPuzzle, :run}
    },
    "huashan:lockroom4" => %{
      "do_move" => {Kantele.World.RoomActions.Huashan.LockPuzzle, :run}
    },
    "huashan:lockroom5" => %{
      "do_move" => {Kantele.World.RoomActions.Huashan.LockPuzzle, :run}
    },
    "huashan:lockroom6" => %{
      "do_move" => {Kantele.World.RoomActions.Huashan.LockPuzzle, :run}
    },
    "huashan:sgyhole" => %{
      "do_mianbi" => {Kantele.World.RoomActions.Huashan.Sgyhole.Mianbi, :run}
    },
    "huashan:sgyhole2" => %{
      "do_mianbi" => {Kantele.World.RoomActions.Huashan.Sgyhole.Mianbi, :run},
      "do_think" => {Kantele.World.RoomActions.Huashan.Sgyhole.Mianbi, :run}
    },
    "huashan:sgyhole3" => %{
      "do_mianbi" => {Kantele.World.RoomActions.Huashan.Sgyhole.Mianbi, :run}
    },
    "huashan:sgyhole4" => %{
      "do_mianbi" => {Kantele.World.RoomActions.Huashan.Sgyhole.Mianbi, :run}
    },
    "huashan:shanhongpb" => %{
      "do_cross" => {Kantele.World.RoomActions.Huashan.Shanhongpb, :run},
      "do_jump" => {Kantele.World.RoomActions.Huashan.Shanhongpb, :run}
    },
    "huashan:shufang" => %{
      "do_zhengli" => {Kantele.World.RoomActions.Huashan.Shufang, :run}
    },
    "huashan:stone" => %{
      "do_jump" => {Kantele.World.RoomActions.Huashan.Stone, :run}
    },
    "huashan:yunuci" => %{
      "do_jump" => {Kantele.World.RoomActions.Huashan.Yunuci, :run}
    },
    "huashan:ziqitai" => %{
      "do_climb" => {Kantele.World.RoomActions.Huashan.Ziqitai, :run}
    },
    # #65 wudu.comments.txt：洞穴火把/铜牌/攀壁、腾蛟亭参悟、虎穴翻骨、六方炼毒、
    # 密室石壁参悟、南院爬榕树、万毒窟支洞攀壁
    "wudu:dongxue" => %{
      "do_climb" => {Kantele.World.RoomActions.Wudu.Dongxue, :run},
      "do_fire" => {Kantele.World.RoomActions.Wudu.Dongxue, :run},
      "do_insert" => {Kantele.World.RoomActions.Wudu.Dongxue, :run},
      "do_use" => {Kantele.World.RoomActions.Wudu.Dongxue, :run}
    },
    "wudu:huating3" => %{
      "do_think" => {Kantele.World.RoomActions.Wudu.Huating3.Think, :run}
    },
    "wudu:huxue2" => %{
      "do_search" => {Kantele.World.RoomActions.Wudu.Huxue2.Search, :run},
      # #R15 虎穴深处 rain（do_train，LPC 原版仅 add_action 注册动词，函数未定义；ex 侧落地 handler）
      "do_train" => {Kantele.World.RoomActions.Wudu.Huxue2.Train, :run}
    },
    "wudu:liandu" => %{
      "do_lianzhi" => {Kantele.World.RoomActions.Wudu.Liandu.Lianzhi, :run}
    },
    "wudu:mishi" => %{
      "do_open" => {Kantele.World.RoomActions.Wudu.Mishi.Open, :run},
      "do_think" => {Kantele.World.RoomActions.Wudu.Mishi.Think, :run}
    },
    "wudu:nanyuan" => %{
      "do_climb" => {Kantele.World.RoomActions.VisionMove, :run}
    },
    "wudu:wandu3" => %{
      "do_climb" => {Kantele.World.RoomActions.VisionMove, :run}
    },
    # P2 R7：皇宫偏殿 body（回满 qi/jing/neili/jingli/food/water + clear_condition）
    "beijing:hg_w" => %{
      "do_body" => {Kantele.World.RoomActions.Beijing.HgW.Body, :run}
    },
    # P2 R10：踏雪院 amble（冬月踏雪无痕，按 sixiang-bufa 等级分支 + dodge/sixiang-bufa 提升）
    "guanwai:taxue" => %{
      "do_amble" => {Kantele.World.RoomActions.Guanwai.Taxue.Amble, :run}
    },
    # P1 R1：炼丹房 liandan（两步投炉+延时结算，珍品/失败/正常分支 + 炼丹术提升）
    "beijing:liandan_fang" => %{
      "do_liandan" => {Kantele.World.RoomActions.Beijing.LiandanFang.Liandan, :run}
    },
    # P1 R2：采药房 cai（守门+延时结算，毒蛇/毒郎中袭击 + 本草常识提升）
    "beijing:liandan_lin" => %{
      "do_cai" => {Kantele.World.RoomActions.Beijing.LiandanLin.Cai, :run}
    },
    # P1 R8：伐木场 famu（双人协作伐木，守门+延时结算，树倒压晕/奖励）
    "guanwai:famu" => %{
      "do_famu" => {Kantele.World.RoomActions.Guanwai.Famu, :run}
    },
    # P2-B F2：地府客栈 ask <自身 id> about 回家 → 还阳落 city:wumiao
    "death:inn1" => %{
      "redirect_ask" => {Kantele.World.RoomActions.Death.Inn1.RedirectAsk, :run}
    },
    # P2-B F17：牟尼堂 quit（枯荣封门时禁止借退出离开）
    "tianlongsi:munitang" => %{
      "do_quit" => {Kantele.World.RoomActions.Tianlongsi.Munitang.Quit, :run}
    },
    # P2-B F3–F14：地府一重天至十二重天 do_move（仅 yunti 生效，天神拦阻/逐层上升）
    "death:sky1" => %{
      "do_move" => {Kantele.World.RoomActions.Death.Sky.Move, :run}
    },
    "death:sky2" => %{
      "do_move" => {Kantele.World.RoomActions.Death.Sky.Move, :run}
    },
    "death:sky3" => %{
      "do_move" => {Kantele.World.RoomActions.Death.Sky.Move, :run}
    },
    "death:sky4" => %{
      "do_move" => {Kantele.World.RoomActions.Death.Sky.Move, :run}
    },
    "death:sky5" => %{
      "do_move" => {Kantele.World.RoomActions.Death.Sky.Move, :run}
    },
    "death:sky6" => %{
      "do_move" => {Kantele.World.RoomActions.Death.Sky.Move, :run}
    },
    "death:sky7" => %{
      "do_move" => {Kantele.World.RoomActions.Death.Sky.Move, :run}
    },
    "death:sky8" => %{
      "do_move" => {Kantele.World.RoomActions.Death.Sky.Move, :run}
    },
    "death:sky9" => %{
      "do_move" => {Kantele.World.RoomActions.Death.Sky.Move, :run}
    },
    "death:sky10" => %{
      "do_move" => {Kantele.World.RoomActions.Death.Sky.Move, :run}
    },
    "death:sky11" => %{
      "do_move" => {Kantele.World.RoomActions.Death.Sky.Move, :run}
    },
    "death:sky12" => %{
      "do_move" => {Kantele.World.RoomActions.Death.Sky.Move, :run}
    },
    # P2-B F15：阴阳塔顶 fang/put（放七色璎珞招引神兽朱雀）
    "death:yinyangta18" => %{
      "do_fang" => {Kantele.World.RoomActions.Death.Yinyangta18.Fang, :run}
    },
    # P2-B F16：华盖峰 yanlian daojian-guizhen（16 段对白后授胡家刀法）
    "guanwai:huagai" => %{
      "do_yanlian" => {Kantele.World.RoomActions.Guanwai.Huagai.Yanlian, :run}
    },
    # P2-B F17：梯云峰 yanlian daojian-guizhen（16 段对白后授苗家剑法）
    "guanwai:tiyun" => %{
      "do_yanlian" => {Kantele.World.RoomActions.Guanwai.Tiyun.Yanlian, :run}
    }
  }

  @doc """
  解析 (room_id, handler_name) 到 Elixir `{module, function}`。

  返回 `{:ok, {module, function}}` 或 `{:unimplemented, handler_name}`。
  房间不存在 / handler 未在该房间移植 → 均视为未实现（安全降级）。
  """
  def lookup(room_id, handler_name) when is_binary(room_id) and is_binary(handler_name) do
    case Map.get(@registry, room_id) do
      nil ->
        {:unimplemented, handler_name}

      room_map ->
        case Map.get(room_map, handler_name) do
          nil -> {:unimplemented, handler_name}
          {module, function} -> {:ok, {module, function}}
        end
    end
  end

  def lookup(_room_id, handler_name), do: {:unimplemented, handler_name}

  @doc "该房间的 handler 是否已有 Elixir 实现（已注册）。"
  def registered?(room_id, handler_name), do: match?({:ok, _}, lookup(room_id, handler_name))

  @doc "当前已注册的房间 id 列表，用于覆盖度统计。"
  def registered_rooms(), do: Map.keys(@registry)
end
