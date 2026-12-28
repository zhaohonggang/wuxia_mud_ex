defmodule Kantele.World.ItemActionHandlers do
  @moduledoc """
  物品 `add_action` handler 注册表（第十二批）。

  LPC 物品通过 `add_action(<handler_fn>, <verb>)` 注册私有动词（注意参数序：
  函数名在前、动词在后）。loader 已把这两个参数读入物品定义
  `meta.actions`（`%{verb: "play", handler: "play_qin"}`，见
  `scripts/backfill_item_actions.py`）。本模块负责把 **handler 名**解析为
  可执行的 Elixir `{module, function}`，由 `ItemActionDispatcher` 调用。

  ## 注册策略

  与 NPC 通道（按 `room_id` 索引）不同，物品通道的同一动词在不同物品间
  共享同一份 LPC 实现（`inherit/misc/_qin.c` 的 `play_qin` 被 19 个乐器
  inherit），故按 **LPC handler 名**索引：`handler => {module, function}`。
  物品数据的 `handler` 字段本身即是权威分派依据，新增一种乐器只需回填
  UCL，无需改本表。

  ## 安全性(P7)

  未注册的 handler 名经 `lookup/1` 返回 `{:unimplemented, handler}`，
  分发器据此跳过该候选物品（等价 LPC 该对象 `return 0`），**对全局命令
  零行为影响**。仅当某 handler 被真正移植并注册后，对应物品动作才被激活。

  ## 已注册（第十二批）

  - `play_qin` / `play_xiao` / `play_zheng`（演奏）：三份指向
    `Kantele.World.ItemActions.Play`，按 handler 名分派到
    tanqin-jifa / chuixiao-jifa / guzheng-jifa（ guards + 分级文案 +
    `start_busy(3+random(3))`，逐字对 `kungfu/skill/*-jifa.c` 的 `play()`）；
    `do_effect`（曲目技能效果）@todo —— 歌谱技能（bihai-chaosheng 等）在
    Kantele 是 P9 骨架。
  - `do_read`（阅读）：`Kantele.World.ItemActions.Read`，泛型实现 ——
    读书即渲染该物品 `meta.read_text`（回填自 do_read 的 notify_fail 长文案）。

  ## #1415 新增

  `do_nie_18niou` / `do_pick_huangjinfu` / `do_move_shenfeng_skeleton` /
  `do_mai_jinshe_skeleton` / `do_open_jinshe_smallbox` / `do_open_jinshe_bigbox`
  全部指向 `Kantele.World.ItemActions.LonelyBook`，按 handler 名分派到各自分支；
  用带后缀的 handler 名规避 LPC 同名 `do_move` / `do_pick` / `do_open` 冲突。
  """

  @registry %{
    "play_qin" => {Kantele.World.ItemActions.Play, :run},
    "play_xiao" => {Kantele.World.ItemActions.Play, :run},
    "play_zheng" => {Kantele.World.ItemActions.Play, :run},
    "do_read" => {Kantele.World.ItemActions.Read, :run},
    # #1850 apply：全局 `can_be_applied` 通道（膏药）与物品私有 add_action
    # 通道（烟雾弹 / 麝香粉）共用实现，由 handler 名选择 LPC 语义分支。
    "do_apply" => {Kantele.World.ItemActions.Apply, :run},
    "do_apply_yanwu" => {Kantele.World.ItemActions.Apply, :run},
    "do_apply_shexiang" => {Kantele.World.ItemActions.Apply, :run},
    "convert_lingshe" => {Kantele.World.ItemActions.ConvertBian, :run},
    "convert_snake" => {Kantele.World.ItemActions.ConvertBian, :run},
    # #1415：`/clone/lonely/book/*` 放置路径。handler 名带物品后缀，避免与
    # 其它对象的 LPC do_move / do_pick / do_open 同名冲突。
    "do_nie_18niou" => {Kantele.World.ItemActions.LonelyBook, :run},
    "do_pick_huangjinfu" => {Kantele.World.ItemActions.LonelyBook, :run},
    "do_move_shenfeng_skeleton" => {Kantele.World.ItemActions.LonelyBook, :run},
    "do_mai_jinshe_skeleton" => {Kantele.World.ItemActions.LonelyBook, :run},
    "do_open_jinshe_smallbox" => {Kantele.World.ItemActions.LonelyBook, :run},
    "do_open_jinshe_bigbox" => {Kantele.World.ItemActions.LonelyBook, :run},
    # 留言板（inherit/misc/bboard.c）：handler 名带 `board_` 前缀，避免与书册
    # `do_read` 冲突；实现见 `Kantele.World.ItemActions.Board`。
    "board_post" => {Kantele.World.ItemActions.Board, :run},
    "board_read" => {Kantele.World.ItemActions.Board, :run},
    "board_discard" => {Kantele.World.ItemActions.Board, :run},
    # #27 古墓蜂浆瓶（d/gumu/obj/ping.c）：战斗中 qufeng 驱蜂伤敌
    "do_qufeng" => {Kantele.World.ItemActions.QuFeng, :run},
    # #29 画纸（d/room/obj/paper.c）：draw / clear 作画与抹除
    "do_draw" => {Kantele.World.ItemActions.Paper, :run},
    "do_clear" => {Kantele.World.ItemActions.Paper, :run},
    # #31 天界双宝（d/sky/obj/{heshibi,sheli}.c）：xi 吸能 7 拍链
    "do_xi_heshibi" => {Kantele.World.ItemActions.SkyXi, :run},
    "do_xi_sheli" => {Kantele.World.ItemActions.SkyXi, :run},
    # #36 昆明水烟筒（d/kunming/npc/obj/yantong.c）：fire yan 消耗水烟、加精
    "do_fire_yantong" => {Kantele.World.ItemActions.KunmingYantong, :run},
    # #36 昆明四十二章经一（d/kunming/obj/book14_1.c）：tear 封皮取羊皮图
    "do_tear_book14_1" => {Kantele.World.ItemActions.KunmingBook, :run},
    # #38 桃花岛奇门阵法：铁八卦破阵（d/taohua/obj/bagua.c）、布阵箱布阵（xiang.c）
    "do_break" => {Kantele.World.ItemActions.TaohuaBagua, :run},
    "pozhen" => {Kantele.World.ItemActions.TaohuaBagua, :run},
    "do_array" => {Kantele.World.ItemActions.TaohuaXiang, :run},
    "buzhen" => {Kantele.World.ItemActions.TaohuaXiang, :run},
    # #40 梅庄红绸撕衣（dingduan 落血棋衣）与梯子爬升（置 marks/跳1）。
    "do_tear_hongchou" => {Kantele.World.ItemActions.MeizhuangHongchou, :run},
    "do_climb_tizi" => {Kantele.World.ItemActions.MeizhuangTizi, :run},
    # #41 福州铁箱爬升（置 marks/跳1）与袈裟挪动（毒气/巫师喷嚏）。
    "do_climb_tiexiang" => {Kantele.World.ItemActions.FuzhouTiexiang, :run},
    "do_move_jiasha" => {Kantele.World.ItemActions.FuzhouJiasha, :run},
    # #51 铁掌帮：山水画倒水、武穆遗书研读、鱼肠剑捡起（中针晕倒送 shanlu_6）、
    # 铁掌掌谱研读、两具骸骨挪动（毒气身亡 / 钢针晕倒 / 得武穆遗书）。
    # handler 名带物品后缀，避免与其它区域同名 LPC do_* 冲突。
    "do_jiao_shanshui" => {Kantele.World.ItemActions.TiezhangShanshuiJiao, :run},
    "do_du_wumu" => {Kantele.World.ItemActions.TiezhangWumuYishuDu, :run},
    "do_jian_ycj" => {Kantele.World.ItemActions.TiezhangYcjJian, :run},
    "do_du_zhangpu" => {Kantele.World.ItemActions.TiezhangZhangpuDu, :run},
    "do_move_haigu" => {Kantele.World.ItemActions.TiezhangHaigu, :run},
    "do_move_haigu_1" => {Kantele.World.ItemActions.TiezhangHaigu, :run},
    # #52 白驼山：金丹/青丹/蛇胆膏私有 eat、引路神蛇 home、竹篓 catch/free
    "do_eat_jindan" => {Kantele.World.ItemActions.BaituoEat, :run},
    "do_eat_qingdan" => {Kantele.World.ItemActions.BaituoEat, :run},
    "do_eat_shedangao" => {Kantele.World.ItemActions.BaituoEat, :run},
    "do_home_shenshe" => {Kantele.World.ItemActions.BaituoHome, :run},
    "do_catch_zhulou" => {Kantele.World.ItemActions.BaituoZhulou, :run},
    "do_free_zhulou" => {Kantele.World.ItemActions.BaituoZhulou, :run},
    # #54 西域：冬不拉演奏、伊犁马骑乘、火折点火、毒蛇胆拒食
    "do_play_dongbula" => {Kantele.World.ItemActions.XiyuDongbula, :run},
    "do_ride_horse" => {Kantele.World.ItemActions.XiyuHorse, :run},
    "do_light_fire" => {Kantele.World.ItemActions.XiyuFire, :run},
    "do_eat_shedan" => {Kantele.World.ItemActions.XiyuShedan, :run},
    # #55 洛阳：花种播种（d/luoyang/npc/obj/huazhong.c）
    "do_zhonghua" => {Kantele.World.ItemActions.LuoyangHuazhong, :run},
    # #61 明教：油布包开包取《楞伽经》（d/mingjiao/obj/bag.c::do_open）
    "do_open_bag" => {Kantele.World.ItemActions.MingjiaoBag, :run},
    # #63 屠龙：四册秘笈 do_du（降龙十八掌秘笈 / 武穆遗书 / 圣火令 / 九阴真经）
    "do_du" => {Kantele.World.ItemActions.TulongBookDu, :run},
    # #63 屠龙：屠龙刀 duikan 对砍倚天剑（d/tulong/obj/tulongdao.c::do_open）
    "do_open_tulongdao" => {Kantele.World.ItemActions.TulongDuikan, :run},
    # #65 五毒：千蛛万毒手秘笈 du / research|yanjiu（d/wudu/obj/qianzhumiji.c）
    "do_du_qianzhumiji" => {Kantele.World.ItemActions.WuduQianzhumiji, :run},
    "do_yanjiu_qianzhumiji" => {Kantele.World.ItemActions.WuduQianzhumiji, :run}
  }

  @doc "按 LPC handler 名查注册表。返回 `{:ok, {module, function}}` 或 `{:unimplemented, handler}`"
  def lookup(handler) when is_binary(handler) do
    case Map.fetch(@registry, handler) do
      {:ok, target} -> {:ok, target}
      :error -> {:unimplemented, handler}
    end
  end
end
