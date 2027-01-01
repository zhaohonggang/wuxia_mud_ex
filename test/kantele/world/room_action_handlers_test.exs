defmodule Kantele.World.RoomActionHandlersTest do
  use ExUnit.Case, async: true

  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Baituo.Neishi.Move
  alias Kantele.World.RoomActions.Changan.Kzsleep.Bed
  alias Kantele.World.RoomActions.Emei.Shierpan3.Clap
  alias Kantele.World.RoomActions.Hengyang.Furong1.Climb
  alias Kantele.World.RoomActions.Huanggong.Inwell
  alias Kantele.World.RoomActions.Huashan.Lianhua.Tiao
  alias Kantele.World.RoomActions.Jueqing.Duanchang
  alias Kantele.World.RoomActions.Jueqing.Jianshi
  alias Kantele.World.RoomActions.Jueqing.Underya
  alias Kantele.World.RoomActions.Jueqing.Xiangfang1
  alias Kantele.World.RoomActions.Lingxiao.Juegu.Pan
  alias Kantele.World.RoomActions.MessageOnly
  alias Kantele.World.RoomActions.VisionMove
  alias Kantele.World.RoomActions.Xiakedao.Xiaowu.Move, as: XiaowuMove

  describe "lookup/2（房间级）" do
    test "已移植的房间 handler 解析成功" do
      assert {:ok, {Tiao, :run}} = RoomActionHandlers.lookup("huashan:lianhua", "do_tiao")
      assert {:ok, {Clap, :run}} = RoomActionHandlers.lookup("emei:shierpan3", "do_clap")

      assert {:ok, {MessageOnly, :run}} =
               RoomActionHandlers.lookup("hangzhou:liuzhuang", "do_knock")

      assert {:ok, {MessageOnly, :run}} =
               RoomActionHandlers.lookup("huanggong:inwell", "do_reach")

      assert {:ok, {Inwell, :run}} = RoomActionHandlers.lookup("huanggong:inwell", "do_climb")

      assert {:ok, {Inwell, :run}} = RoomActionHandlers.lookup("huanggong:inwell", "do_jump")

      assert {:ok, {Move, :run}} = RoomActionHandlers.lookup("baituo:neishi", "do_move")

      assert {:ok, {MessageOnly, :run}} =
               RoomActionHandlers.lookup("chengdu:guangchang", "do_drink")

      assert {:ok, {MessageOnly, :run}} = RoomActionHandlers.lookup("register:prison", "do_drop")
    end

    test "位移样板（me->move）四个房间解析成功" do
      assert {:ok, {Pan, :run}} = RoomActionHandlers.lookup("lingxiao:juegu", "do_pan")
      assert {:ok, {Climb, :run}} = RoomActionHandlers.lookup("hengyang:furong1", "do_climb")
      assert {:ok, {Bed, :run}} = RoomActionHandlers.lookup("changan:kzsleep", "do_bed")
      assert {:ok, {XiaowuMove, :run}} = RoomActionHandlers.lookup("xiakedao:xiaowu", "do_move")
    end

    test "VisionMove 批量表十个房间解析成功" do
      assert {:ok, {VisionMove, :run}} = RoomActionHandlers.lookup("mingjiao:gudi3", "do_enter")
      assert {:ok, {VisionMove, :run}} = RoomActionHandlers.lookup("gumu:taiyi1", "do_jump")
      assert {:ok, {VisionMove, :run}} = RoomActionHandlers.lookup("gumu:taiyi2", "do_climb")
      assert {:ok, {VisionMove, :run}} = RoomActionHandlers.lookup("emei:hcawest", "do_jump")
      assert {:ok, {VisionMove, :run}} = RoomActionHandlers.lookup("emei:xiaoshulin1", "do_jump")
      assert {:ok, {VisionMove, :run}} = RoomActionHandlers.lookup("emei:ssyb", "do_climb")
      assert {:ok, {VisionMove, :run}} = RoomActionHandlers.lookup("wudu:minju7", "do_enter")
      assert {:ok, {VisionMove, :run}} = RoomActionHandlers.lookup("mingjiao:tohsq3", "do_jump")
      assert {:ok, {VisionMove, :run}} = RoomActionHandlers.lookup("wudu:dijiao", "do_move")
      assert {:ok, {VisionMove, :run}} = RoomActionHandlers.lookup("wudu:minju10", "do_move")
    end

    test "绝情谷硬房（P5-4aq-B）四个房间解析成功" do
      assert {:ok, {Duanchang, :run}} = RoomActionHandlers.lookup("jueqing:duanchang", "do_jump")
      assert {:ok, {Underya, :run}} = RoomActionHandlers.lookup("jueqing:underya", "do_bao")
      assert {:ok, {Underya, :run}} = RoomActionHandlers.lookup("jueqing:underya", "do_climb")
      assert {:ok, {Underya, :run}} = RoomActionHandlers.lookup("jueqing:underya", "do_jump")

      assert {:ok, {Xiangfang1, :run}} =
               RoomActionHandlers.lookup("jueqing:xiangfang1", "do_turn")

      assert {:ok, {Xiangfang1, :run}} =
               RoomActionHandlers.lookup("jueqing:xiangfang1", "do_jump")

      assert {:ok, {Jianshi, :run}} = RoomActionHandlers.lookup("jueqing:jianshi", "do_pull")
      assert {:ok, {Jianshi, :run}} = RoomActionHandlers.lookup("jueqing:jianshi", "do_pick")
    end

    test "房间未注册 → {:unimplemented, name}" do
      assert {:unimplemented, "do_tiao"} = RoomActionHandlers.lookup("unknown:room", "do_tiao")
    end

    test "房间已注册但 handler 未在该房间移植 → {:unimplemented, name}" do
      assert {:unimplemented, "do_move"} = RoomActionHandlers.lookup("huashan:lianhua", "do_move")
      assert {:unimplemented, "do_tiao"} = RoomActionHandlers.lookup("baituo:neishi", "do_tiao")
      # 同为 do_move，但只在 xiakedao:xiaowu 移植，不会串到 baituo:neishi
      assert {:ok, {Move, :run}} = RoomActionHandlers.lookup("baituo:neishi", "do_move")
      assert {:ok, {XiaowuMove, :run}} = RoomActionHandlers.lookup("xiakedao:xiaowu", "do_move")
    end

    test "非字符串参数安全降级（不崩溃）" do
      assert {:unimplemented, nil} = RoomActionHandlers.lookup(nil, nil)
      assert {:unimplemented, :do_tiao} = RoomActionHandlers.lookup("huashan:lianhua", :do_tiao)
    end
  end

  describe "registered?/2 与 registered_rooms/0" do
    test "已注册房间与 handler 覆盖（样板 + MessageOnly + Move + 全局覆盖 + 位移 + VisionMove 两批）" do
      assert Enum.sort(RoomActionHandlers.registered_rooms()) ==
               [
                 "baituo:neishi",
                 "beijing:aofu_shufang",
                 "beijing:front_yard",
                 "beijing:front_yard2",
                 "beijing:hg_w",
                 "beijing:kediandayuan",
                 "beijing:liandan_fang",
                 "beijing:liandan_lin",
                 "beijing:wenmiao",
                 "beijing:zhuang3",
                 "changan:duchang",
                 "changan:duchang2",
                 "changan:huozhan",
                 "changan:kzsleep",
                 "changan:qunyuys8",
                 "changan:xunbufang",
                 "chengdu:eastroad3",
                 "chengdu:guangchang",
                 "chengdu:qingyanggong",
                 "city:bet",
                 "city:daxiao",
                 "city:eproom",
                 "city:furong",
                 "city:guangchang",
                 "city:leitai",
                 "city:ma_chufang",
                 "city:meigui",
                 "city:mudan",
                 "city:nproom",
                 "city:qiyuan2",
                 "city:qiyuan3",
                 "city:qiyuan4",
                 "city:sproom",
                 "city:underlt",
                 "city:wproom",
                 "city:wumiao2",
                 "death:diyin",
                 "death:emptyroom",
                 "death:inn1",
                 "death:lunhuisi",
                 "death:qiao1",
                 "death:qinglongtan",
                 "death:sky1",
                 "death:sky10",
                 "death:sky11",
                 "death:sky12",
                 "death:sky2",
                 "death:sky3",
                 "death:sky4",
                 "death:sky5",
                 "death:sky6",
                 "death:sky7",
                 "death:sky8",
                 "death:sky9",
                 "death:wujiandao",
                 "death:yinyangta18",
                 "emei:dgtsheshenya",
                 "emei:hcadadian",
                 "emei:hcawest",
                 "emei:shierpan3",
                 "emei:ssyb",
                 "emei:st0",
                 "emei:st1",
                 "emei:st2",
                 "emei:xiaoshulin1",
                 "foshan:pm_restroom",
                 "foshan:pmc",
                 "fuzhou:houyuan",
                 "fuzhou:laozhai",
                 "fuzhou:mishi",
                 "gaibang:mishi",
                 "gaibang:undertre",
                 "gaochang:dadian",
                 "gaochang:entrance",
                 "guanwai:famu",
                 "guanwai:huagai",
                 "guanwai:jingxiu",
                 "guanwai:taxue",
                 "guanwai:tiyun",
                 "guanwai:xiuxishi",
                 "guiyun:chufang",
                 "guiyun:matou",
                 "guiyun:qianyuan",
                 "guiyun:taihu",
                 "gumu:hanshuitan",
                 "gumu:houting",
                 "gumu:mishi1",
                 "gumu:mishi2",
                 "gumu:mumen",
                 "gumu:taiyi1",
                 "gumu:taiyi2",
                 "gumu:zhengting",
                 "hangzhou:liuzhuang",
                 "hangzhou:loveroom",
                 "heimuya:huoting",
                 "heimuya:shanya3",
                 "heimuya:up1",
                 "heimuya:up2",
                 "heimuya:up3",
                 "heimuya:up4",
                 "hengyang:furong1",
                 "hengyang:henshan_chufang",
                 "hengyang:inhole2",
                 "hengyang:inhole3",
                 "hengyang:inzhushendong",
                 "hengyang:liufugate",
                 "hengyang:ontree2",
                 "hengyang:outzhushendong",
                 "hengyang:outzigai",
                 "hengyang:outzigai1",
                 "hengyang:shuiliandong",
                 "hengyang:tianquan_hole",
                 "hengyang:xuanya",
                 "hengyang:xuanyadi",
                 "hengyang:zigai4",
                 "hengyang:zigaihole",
                 "huanggong:inwell",
                 "huashan:buwei2",
                 "huashan:chaoyang",
                 "huashan:chufang",
                 "huashan:jianzhong",
                 "huashan:jinshedong",
                 "huashan:jushi",
                 "huashan:jzroad5",
                 "huashan:kuihua_1",
                 "huashan:kuihua_2",
                 "huashan:lianhua",
                 "huashan:lockroom1",
                 "huashan:lockroom2",
                 "huashan:lockroom3",
                 "huashan:lockroom4",
                 "huashan:lockroom5",
                 "huashan:lockroom6",
                 "huashan:sgyhole",
                 "huashan:sgyhole1",
                 "huashan:sgyhole2",
                 "huashan:sgyhole3",
                 "huashan:sgyhole4",
                 "huashan:shanhongpb",
                 "huashan:shufang",
                 "huashan:stone",
                 "huashan:xiaolu2",
                 "huashan:xiuxishi",
                 "huashan:yunuci",
                 "huashan:ziqitai",
                 "jingzhou:houyuan",
                 "jingzhou:luan2",
                 "jingzhou:shikuang1",
                 "jingzhou:shikuang2",
                 "jingzhou:tiesuo",
                 "jinshe:shanbi",
                 "jinshe:shandong",
                 "jinshe:yongdao2",
                 "jueqing:chufang",
                 "jueqing:duanchang",
                 "jueqing:eyutan1",
                 "jueqing:eyutan2",
                 "jueqing:eyutan3",
                 "jueqing:jianshi",
                 "jueqing:ontree1",
                 "jueqing:ontree3",
                 "jueqing:undertan",
                 "jueqing:underya",
                 "jueqing:underya2",
                 "jueqing:xiangfang1",
                 "kaifeng:hh_chufang",
                 "kaifeng:hh_jianlou2",
                 "kaifeng:hh_jianlou3",
                 "kaifeng:hh_mishi",
                 "kaifeng:hh_xiaozhu",
                 "kunlun:bainiushan",
                 "kunlun:fufengshan",
                 "lanzhou:guangchang",
                 "lingjiu:jian",
                 "lingxiao:bingti",
                 "lingxiao:car",
                 "lingxiao:cook",
                 "lingxiao:didi",
                 "lingxiao:gate",
                 "lingxiao:juegu",
                 "lingxiao:meiroad1",
                 "lingxiao:meiroad2",
                 "lingxiao:meiroad3",
                 "lingxiao:qianyuan",
                 "lingxiao:shanya",
                 "lingxiao:water",
                 "lingxiao:wave",
                 "lingzhou:yipinjieyin",
                 "luoyang:miaoyuan",
                 "meizhuang:didao3",
                 "meizhuang:gate",
                 "meizhuang:laofang",
                 "meizhuang:mishi",
                 "meizhuang:neitang",
                 "meizhuang:tianjing",
                 "mingjiao:didao1",
                 "mingjiao:didao2",
                 "mingjiao:gudi1",
                 "mingjiao:gudi2",
                 "mingjiao:gudi3",
                 "mingjiao:gudi5",
                 "mingjiao:jmqshenmu",
                 "mingjiao:mishi",
                 "mingjiao:rjqmenlou3",
                 "mingjiao:shandong",
                 "mingjiao:tohsq3",
                 "mingjiao:xuantianshi",
                 "motianya:mtyadi",
                 "quanzhen:baishulin4",
                 "quanzhen:chanfang3",
                 "quanzhen:diziju",
                 "quanzhen:fu_woshi",
                 "quanzhen:liangong",
                 "quanzhen:shantang",
                 "quanzhou:chiqian",
                 "quanzhou:haigang",
                 "quanzhou:penghu",
                 "register:prison",
                 "register:yanluodian",
                 "room:houyuan",
                 "room:huayuan",
                 "room:qianting",
                 "room:shufang",
                 "room:zoudao",
                 "shaolin:bagua",
                 "shaolin:beilin2",
                 "shaolin:beilin3",
                 "shaolin:damodong",
                 "shaolin:dxbdian",
                 "shaolin:guangchang1",
                 "shaolin:gulou7",
                 "shaolin:putiyuan",
                 "shaolin:shang_chufang",
                 "shaolin:shang_lianwue",
                 "shaolin:shang_lianwuw",
                 "shaolin:smdian",
                 "shaolin:zhonglou1",
                 "shaolin:zhonglou7",
                 "shaolin:zhushe",
                 "shenfeng:bridge1",
                 "shenfeng:bridge2",
                 "shenfeng:feicui1",
                 "shenfeng:feicui2",
                 "shenfeng:shanjiao",
                 "shenfeng:shenfeng",
                 "shenfeng:shishi",
                 "shenfeng:yongdao1",
                 "shenfeng:yongdao3",
                 "shenfeng:yushi",
                 "shenlong:haitan",
                 "shenlong:lin1",
                 "sky:sky1",
                 "sky:sky2",
                 "sky:sky3",
                 "sky:sky4",
                 "sky:sky5",
                 "taishan:shijin",
                 "taohua:chufang",
                 "taohua:damen",
                 "taohua:haitan",
                 "taohua:mudi",
                 "tianlongsi:munitang",
                 "tiezhang:hhyuan_3",
                 "tiezhang:lgfang",
                 "tiezhang:mishi",
                 "tiezhang:mzfeng",
                 "tiezhang:shishi",
                 "tiezhang:wmfeng",
                 "tulong:boat2",
                 "tulong:boat3",
                 "tulong:haigang",
                 "tulong:road1",
                 "village:temple1",
                 "wanjiegu:backyard",
                 "wanjiegu:entrance",
                 "wanjiegu:grassland",
                 "wanjiegu:tree_hole",
                 "wudang:cangjingge",
                 "wudang:guangchang",
                 "wudang:gyroad2",
                 "wudang:nanyangong",
                 "wudang:shizhu",
                 "wudang:wdroad5",
                 "wudu:dijiao",
                 "wudu:dongxue",
                 "wudu:huating2",
                 "wudu:huating3",
                 "wudu:huxue2",
                 "wudu:liandu",
                 "wudu:minju10",
                 "wudu:minju7",
                 "wudu:mishi",
                 "wudu:nanyuan",
                 "wudu:wandu3",
                 "wuguan:guofu_caidi1",
                 "wuguan:guofu_caidi2",
                 "wuguan:guofu_chaifang",
                 "wuguan:guofu_mafang",
                 "wuguan:guofu_mufang",
                 "xiakedao:chashi",
                 "xiakedao:dating",
                 "xiakedao:gudi",
                 "xiakedao:haigang",
                 "xiakedao:haitan",
                 "xiakedao:midao4",
                 "xiakedao:pubu",
                 "xiakedao:shidong10",
                 "xiakedao:shidong2",
                 "xiakedao:shidong4",
                 "xiakedao:shidong7",
                 "xiakedao:wangyun",
                 "xiakedao:xiaowu",
                 "xiakedao:yadi",
                 "xiangyang:juyichufang",
                 "xiaoyao:shantang",
                 "xiyu:houdong",
                 "xiyu:silk3",
                 "xiyu:tianroad3",
                 "xiyu:tianroad4",
                 "xuedao:sroad8",
                 "xueshan:chanshi",
                 "yanziwu:huanshi",
                 "yanziwu:lanyue",
                 "yanziwu:tingyu",
                 "yanziwu:xiaoting",
                 "zhongzhou:miaojia_chufang",
                 "zhongzhou:miaojia_houyuan",
                 "zhongzhou:miaojia_shufang"
               ]

      assert RoomActionHandlers.registered?("huashan:lianhua", "do_tiao")
      assert RoomActionHandlers.registered?("emei:shierpan3", "do_clap")
      assert RoomActionHandlers.registered?("hangzhou:liuzhuang", "do_knock")
      assert RoomActionHandlers.registered?("huanggong:inwell", "do_reach")
      assert RoomActionHandlers.registered?("baituo:neishi", "do_move")
      assert RoomActionHandlers.registered?("chengdu:guangchang", "do_drink")
      assert RoomActionHandlers.registered?("register:prison", "do_drop")
      assert RoomActionHandlers.registered?("lingxiao:juegu", "do_pan")
      assert RoomActionHandlers.registered?("hengyang:furong1", "do_climb")
      assert RoomActionHandlers.registered?("changan:kzsleep", "do_bed")
      assert RoomActionHandlers.registered?("xiakedao:xiaowu", "do_move")
      assert RoomActionHandlers.registered?("mingjiao:gudi3", "do_enter")
      assert RoomActionHandlers.registered?("gumu:taiyi1", "do_jump")
      assert RoomActionHandlers.registered?("gumu:taiyi2", "do_climb")
      assert RoomActionHandlers.registered?("emei:hcawest", "do_jump")
      assert RoomActionHandlers.registered?("emei:xiaoshulin1", "do_jump")
      assert RoomActionHandlers.registered?("emei:ssyb", "do_climb")
      assert RoomActionHandlers.registered?("wudu:minju7", "do_enter")
      assert RoomActionHandlers.registered?("mingjiao:tohsq3", "do_jump")
      assert RoomActionHandlers.registered?("wudu:dijiao", "do_move")
      assert RoomActionHandlers.registered?("wudu:minju10", "do_move")
      # P5-4h：首个覆盖全局命令（get）的移植，另一 verb 为新增
      assert RoomActionHandlers.registered?("shaolin:putiyuan", "do_get")
      assert RoomActionHandlers.registered?("shaolin:putiyuan", "do_xian")
      # P5-4ae：动态出口消费端首批
      assert RoomActionHandlers.registered?("changan:xunbufang", "do_open")
      assert RoomActionHandlers.registered?("guanwai:xiuxishi", "do_open")
      assert RoomActionHandlers.registered?("huashan:xiuxishi", "do_open")
      assert RoomActionHandlers.registered?("lingxiao:shanya", "do_open")
      assert RoomActionHandlers.registered?("foshan:pm_restroom", "do_open")
      assert RoomActionHandlers.registered?("foshan:pm_restroom", "do_look")
      assert RoomActionHandlers.registered?("foshan:pmc", "do_look")
      assert RoomActionHandlers.registered?("meizhuang:didao3", "do_open")
      # 剑冢埋剑谜题（P5-4i）
      assert RoomActionHandlers.registered?("huashan:jianzhong", "do_move")
      assert RoomActionHandlers.registered?("huashan:jianzhong", "do_pick")
      assert RoomActionHandlers.registered?("huashan:jianzhong", "do_jump")
      # 峨眉深潭「四处张望」（P5-4ag）
      assert RoomActionHandlers.registered?("emei:st0", "do_wang")
      assert RoomActionHandlers.registered?("emei:st1", "do_wang")
      assert RoomActionHandlers.registered?("emei:st2", "do_wang")
      # 砸墙/砸门一批（P5-4ah）
      assert RoomActionHandlers.registered?("beijing:zhuang3", "do_break")
      assert RoomActionHandlers.registered?("chengdu:eastroad3", "do_break")
      assert RoomActionHandlers.registered?("fuzhou:houyuan", "do_break")
      assert RoomActionHandlers.registered?("fuzhou:laozhai", "do_break")
      assert RoomActionHandlers.registered?("huashan:sgyhole1", "do_break")
      assert RoomActionHandlers.registered?("jinshe:shanbi", "do_break")
      assert RoomActionHandlers.registered?("jinshe:shandong", "do_think")
      assert RoomActionHandlers.registered?("jinshe:shandong", "do_pull")
      assert RoomActionHandlers.registered?("lingxiao:wave", "do_break")
      assert RoomActionHandlers.registered?("mingjiao:shandong", "do_break")
      assert RoomActionHandlers.registered?("xiakedao:midao4", "do_break")
      assert RoomActionHandlers.registered?("shenfeng:yongdao3", "do_break")
      assert RoomActionHandlers.registered?("yanziwu:tingyu", "do_break")
      assert RoomActionHandlers.registered?("tulong:boat2", "do_break")
      # 推门/推石壁/推草丛/推大床一批（P5-4aj）
      assert RoomActionHandlers.registered?("guanwai:jingxiu", "do_push")
      assert RoomActionHandlers.registered?("huashan:xiaolu2", "do_push")
      assert RoomActionHandlers.registered?("hengyang:liufugate", "do_push")
      assert RoomActionHandlers.registered?("lingxiao:didi", "do_push")
      assert RoomActionHandlers.registered?("wanjiegu:entrance", "do_push")
      assert RoomActionHandlers.registered?("xiakedao:dating", "do_push")
      assert RoomActionHandlers.registered?("xiakedao:yadi", "do_push")
      assert RoomActionHandlers.registered?("changan:qunyuys8", "do_push")
      # do_open 收尾（P5-4ak）
      assert RoomActionHandlers.registered?("hangzhou:loveroom", "do_open")
      assert RoomActionHandlers.registered?("hangzhou:loveroom", "do_order")
      assert RoomActionHandlers.registered?("meizhuang:tianjing", "do_open")
      # 揽月居暗语谜题（P5-6 收尾）
      assert RoomActionHandlers.registered?("yanziwu:lanyue", "do_knock")
      assert RoomActionHandlers.registered?("yanziwu:lanyue", "do_say")
      # 敲门/拉柜开门一批（P5-4al）
      assert RoomActionHandlers.registered?("shaolin:guangchang1", "do_knock")
      assert RoomActionHandlers.registered?("shaolin:zhonglou7", "do_knock")
      assert RoomActionHandlers.registered?("wanjiegu:grassland", "do_knock")
      assert RoomActionHandlers.registered?("meizhuang:gate", "do_knock")
      assert RoomActionHandlers.registered?("quanzhen:diziju", "do_pull")
      assert RoomActionHandlers.registered?("quanzhen:fu_woshi", "do_pull")
      assert RoomActionHandlers.registered?("wanjiegu:tree_hole", "do_pull")
      # 触发器型一批（P5-4am）
      assert RoomActionHandlers.registered?("heimuya:huoting", "do_circle")
      assert RoomActionHandlers.registered?("shenlong:lin1", "do_kan")
      assert RoomActionHandlers.registered?("xiakedao:gudi", "do_mai")
      assert RoomActionHandlers.registered?("beijing:aofu_shufang", "do_turn")
      assert RoomActionHandlers.registered?("xueshan:chanshi", "do_turn")
      assert RoomActionHandlers.registered?("jingzhou:houyuan", "do_unlock")
      assert RoomActionHandlers.registered?("hengyang:inhole2", "do_use")
      assert RoomActionHandlers.registered?("gumu:mishi1", "do_ci")
      assert RoomActionHandlers.registered?("gumu:mishi1", "do_zhan")
      # 移像/推石/推桌一批（P5-4an）
      assert RoomActionHandlers.registered?("emei:hcadadian", "do_move")
      assert RoomActionHandlers.registered?("gumu:mumen", "do_move")
      assert RoomActionHandlers.registered?("jingzhou:luan2", "do_move")
      assert RoomActionHandlers.registered?("tiezhang:wmfeng", "do_move")
      assert RoomActionHandlers.registered?("jinshe:yongdao2", "do_move")
      assert RoomActionHandlers.registered?("kaifeng:hh_xiaozhu", "do_move")
      assert RoomActionHandlers.registered?("shaolin:beilin2", "do_move")
      assert RoomActionHandlers.registered?("shenfeng:yushi", "do_move")
      assert RoomActionHandlers.registered?("wudang:nanyangong", "do_move")
      assert RoomActionHandlers.registered?("wudu:huating2", "do_move")
      assert RoomActionHandlers.registered?("hengyang:outzigai1", "do_push")
      # 神峰清沙 + 推门（P5-4ap）
      assert RoomActionHandlers.registered?("shenfeng:shenfeng", "do_move")
      assert RoomActionHandlers.registered?("shenfeng:shenfeng", "do_push")
      # 盘龙居前庭<->走道双向木门（P5-4ap）
      assert RoomActionHandlers.registered?("room:qianting", "do_push")
      assert RoomActionHandlers.registered?("room:zoudao", "do_push")
      # 地形穿越类一批（P5-4aq-A）：11 间房共用 TerrainMove
      assert RoomActionHandlers.registered?("hengyang:outzhushendong", "do_climb")
      assert RoomActionHandlers.registered?("hengyang:outzigai", "do_climb")
      assert RoomActionHandlers.registered?("hengyang:outzigai", "do_tiao")
      assert RoomActionHandlers.registered?("hengyang:shuiliandong", "do_tiao")
      assert RoomActionHandlers.registered?("hengyang:xuanyadi", "do_climb")
      assert RoomActionHandlers.registered?("jueqing:eyutan1", "do_cross")
      assert RoomActionHandlers.registered?("jueqing:eyutan2", "do_swim")
      assert RoomActionHandlers.registered?("jueqing:eyutan3", "do_cross")
      assert RoomActionHandlers.registered?("jueqing:ontree1", "do_jump")
      assert RoomActionHandlers.registered?("jueqing:ontree3", "do_climb")
      assert RoomActionHandlers.registered?("jueqing:undertan", "do_climb")
      assert RoomActionHandlers.registered?("jueqing:underya2", "do_jump")
      # 绝情谷「硬房」消费端（P5-4aq-B）：duanchang/underya/xiangfang1/jianshi 四房
      assert RoomActionHandlers.registered?("jueqing:duanchang", "do_jump")
      assert RoomActionHandlers.registered?("jueqing:underya", "do_bao")
      assert RoomActionHandlers.registered?("jueqing:underya", "do_climb")
      assert RoomActionHandlers.registered?("jueqing:underya", "do_jump")
      assert RoomActionHandlers.registered?("jueqing:xiangfang1", "do_turn")
      assert RoomActionHandlers.registered?("jueqing:xiangfang1", "do_jump")
      assert RoomActionHandlers.registered?("jueqing:jianshi", "do_pull")
      assert RoomActionHandlers.registered?("jueqing:jianshi", "do_pick")
      assert RoomActionHandlers.registered?("jueqing:chufang", "do_serve")
      # 拱猪四房（P5-4ad）
      assert RoomActionHandlers.registered?("city:eproom", "do_play")
      assert RoomActionHandlers.registered?("city:wproom", "do_claim")
      # 赌场（P5-9 #9 一次性场景）
      assert RoomActionHandlers.registered?("city:bet", "do_bet")
      assert RoomActionHandlers.registered?("changan:duchang", "do_bet")
      # 醉仙楼宴厅承办酒席（P5-9 #9 一次性场景）
      assert RoomActionHandlers.registered?("city:furong", "do_order")
      assert RoomActionHandlers.registered?("city:furong", "do_broadcast")
      assert RoomActionHandlers.registered?("city:meigui", "do_order")
      assert RoomActionHandlers.registered?("city:mudan", "do_order")
      refute RoomActionHandlers.registered?("huashan:lianhua", "do_move")
      refute RoomActionHandlers.registered?("baituo:neishi", "do_climb")
      # do_climb 在 hengyang:furong1、gumu:taiyi2 与 P5-4aq-A 的地形房（outzhushendong/
      # outzigai/xuanyadi/ontree3/undertan）移植，其余房间不应串
      refute RoomActionHandlers.registered?("lingxiao:juegu", "do_climb")
      refute RoomActionHandlers.registered?("gumu:taiyi1", "do_climb")
      # city:guangchang 的 climb/enter 房间动作已移植
      assert RoomActionHandlers.registered?("city:guangchang", "do_climb")
      assert RoomActionHandlers.registered?("city:guangchang", "do_enter")
      # 村庄：玄坛庙 do_enter("hole") 已移植
      assert RoomActionHandlers.registered?("village:temple1", "do_enter")
      # 高昌：大殿 do_think、大门 do_turn
      assert RoomActionHandlers.registered?("gaochang:dadian", "do_think")
      assert RoomActionHandlers.registered?("gaochang:entrance", "do_turn")
      # #31 天界云梯 do_move
      for room <- ~w(sky:sky1 sky:sky2 sky:sky3 sky:sky4 sky:sky5) do
        assert RoomActionHandlers.registered?(room, "do_move")
      end
    end
  end
end
