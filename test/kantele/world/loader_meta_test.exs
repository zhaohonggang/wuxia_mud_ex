defmodule Kantele.World.LoaderMetaTest do
  use ExUnit.Case, async: true

  @moduletag :world_data

  # 本模块有一批断言针对 `test:` 区的夹具 NPC 与房间（xiaoer / furen /
  # duke / menwei / shouwei / wudunru / jiang / huangyi，以及 test:cave /
  # test:kedian / test:bet / test:liandan_lin1），所以必须显式把夹具目录挂上。
  # 正式加载（应用启动、审计脚本 seeds）不挂夹具，那两个区不参与真实世界统计。
  defp load_world, do: Kantele.World.Loader.load_fixture_world()

  test "食物物品解析 weight/unit/food 等通用字段" do
    world = load_world()

    # 按 id 精确取，避免同名物品（如各区的「包子」）随转换集合变化而遮蔽
    baozi = Enum.find(world.items, &(&1.id == "liuxi:baozi"))
    assert baozi != nil
    assert baozi.meta.value == 15
    assert baozi.meta.weight == 80
    assert baozi.meta.unit == "个"
    assert baozi.meta.material == "food"
    assert baozi.meta.food == 20
    assert baozi.meta.book == nil
    assert baozi.meta.medicine == nil
  end

  test "秘籍物品解析 book 五元组" do
    world = load_world()

    jianpu = Enum.find(world.items, &(&1.id == "liuxi:jianpu"))
    assert jianpu != nil
    assert jianpu.meta.weight == 50
    assert jianpu.meta.unit == "本"

    book = jianpu.meta.book
    assert %Kantele.World.Item.Meta.Book{} = book
    assert book.skill == "sword"
    assert book.min_skill == 0
    assert book.max_skill == 30
    assert book.exp_required == 0
    assert book.jing_cost == 20
    assert book.difficulty == 20
  end

  test "无 meta 块的旧字段物品不受影响" do
    world = load_world()

    changjian = Enum.find(world.items, &(&1.id == "liuxi:changjian"))
    assert changjian.meta.damage == 22
    assert changjian.meta.skill_type == "sword"
    # 未配置的新字段保持默认空值
    assert changjian.meta.weight == nil
    assert changjian.meta.food == nil
  end

  # ---- 书籍 meta.book 覆盖（2026-12-01 批量补全回归锚点）----
  #
  # `book` 必须写在 `meta = {}` 内，否则 loader 静默忽略（顶层 book 不生效）。
  test "clone_lib 书籍的 meta.book 已正确解析（skill/区间/消耗）" do
    world = load_world()

    # 医书：LPC clone/book/mbook3.c → medical 45/40/50-79
    mbook3 = Enum.find(world.items, &(&1.id == "clone_lib:mbook3"))
    assert mbook3 != nil
    assert %Kantele.World.Item.Meta.Book{} = mbook3.meta.book
    assert mbook3.meta.book.skill == "medical"
    assert mbook3.meta.book.jing_cost == 45
    assert mbook3.meta.book.difficulty == 40
    assert mbook3.meta.book.min_skill == 50
    assert mbook3.meta.book.max_skill == 79

    # 药王神篇（yaowang-miaoshu）：顶层 book 已迁入 meta
    yaowang = Enum.find(world.items, &(&1.id == "clone_lib:yaowang"))
    assert yaowang.meta.book.skill == "yaowang-miaoshu"
    assert yaowang.meta.book.min_skill == 30
    assert yaowang.meta.book.max_skill == 200

    # 辟邪剑谱：exp_required 10000，max_skill 100
    pixie = Enum.find(world.items, &(&1.id == "clone_lib:pixie_book"))
    assert pixie.meta.book.skill == "pixie-sword"
    assert pixie.meta.book.exp_required == 10000
    assert pixie.meta.book.max_skill == 100
  end

  test "石板 book.skills 候选列表解析（LPC skills[random(5)]）" do
    world = load_world()

    stone = Enum.find(world.items, &(&1.id == "clone_lib:book_stone"))
    assert stone != nil
    assert %Kantele.World.Item.Meta.Book{} = stone.meta.book
    assert stone.meta.book.skill == nil
    skills = stone.meta.book.skills
    assert is_list(skills)
    assert length(skills) == 5
    assert Enum.map(skills, & &1.skill) == ~w(finger claw strike cuff hand)
  end

  # Task #1413：clone/gift 四颗宝石（LPC questd.c 完成 50 个任务的里程碑奖励）
  test "四颗 gift 宝石解析为头部护具（armor_type=head, armor_prop.per）" do
    world = load_world()

    for {key, unit} <- [{"cagate", "片"}, {"ccrystal", "片"}, {"cdiamond", "粒"}, {"cjade", "片"}] do
      item = Enum.find(world.items, &(&1.id == "clone_lib:" <> key))
      assert item != nil, "缺少 clone_lib:#{key}"
      assert item.meta.unit == unit
      assert item.meta.weight == 25
      assert item.meta.value == 20000
      assert item.meta.armor_type == "head"
      assert item.meta.armor_prop == %{per: 3}
    end
  end

  # Task #1412：补齐的 20 本 LPC 秘籍（含 lbook5 的随机标题候选）
  test "补齐的秘籍 meta.book 解析（18muou / lbook5 随机标题）" do
    world = load_world()

    muou = Enum.find(world.items, &(&1.id == "clone_lib:18muou"))
    assert muou != nil
    assert muou.meta.book.skill == "luohan-fumogong"
    assert muou.meta.book.exp_required == 500_000
    assert muou.meta.book.max_skill == 179

    lbook5 = Enum.find(world.items, &(&1.id == "clone_lib:lbook5"))
    assert lbook5 != nil
    assert lbook5.meta.book.skill == nil
    assert Enum.map(lbook5.meta.book.skills, & &1.skill) == List.duplicate("literate", 4)
  end

  # Task #1415：lbook5 静态落位到高昌地下室 + 宣纸 can_draw 元数据
  test "lbook5 房间落位与 paper can_draw 元数据解析" do
    world = load_world()

    mishi2 = Enum.find(world.rooms, &(&1.id == "gaochang:mishi2"))
    assert mishi2 != nil

    item_ids =
      mishi2
      |> Map.get(:item_instances, [])
      |> Enum.map(& &1.item_id)

    assert "clone_lib:lbook5" in item_ids

    paper = Enum.find(world.items, &(&1.id == "room:paper"))
    assert paper != nil
    assert paper.meta.can_draw == true
  end

  # Task #1411：四神兽 `death = { items, quest, once }` 条件掉落配置解析
  test "四神兽 death 条件掉落配置（items/quest/once）解析" do
    world = load_world()

    baihu = Enum.find(world.characters, &(&1.name == "白虎"))
    assert baihu != nil, "应能在房间角色中找到白虎"
    death = baihu.meta.death
    assert is_map(death)
    assert death.items == ["death:hugu", "death:hupi"]
    assert death.quest == "hell_quest/锁阳丹"
    assert death.once == true

    # kurong 的单件秘籍掉落不受影响（旧字段仍可用）
    kurong = Enum.find(world.characters, &(&1.name == "枯荣大师"))
    assert kurong != nil
    assert kurong.meta.death.item == "clone_lib:liumai_shenjian"
    assert kurong.meta.death.chance == 15
    assert kurong.meta.death.items == []
  end

  # ---- b6/D3 装备多槽位字段 ----

  test "armor_type/weapon_prop/armor_prop 解析与归一化" do
    world = load_world()

    changjian = Enum.find(world.items, &(&1.id == "liuxi:changjian"))
    assert changjian.meta.weapon_prop == %{attack: 3}
    assert changjian.meta.armor_type == nil

    # 按 id 精确取，不要用 name 模糊匹配：taohua 也有叫「布袍」的 bupao
    # （无 armor_type/armor_prop），模糊匹配会命中它并遮住 liuxi 这件，
    # 让本测试随已转换区域集合变化而flaky。
    bupao = Enum.find(world.items, &(&1.id == "liuxi:bupao"))
    assert bupao.meta.armor_type == "cloth"
    assert bupao.meta.armor_prop == %{defense: 4}

    douli = Enum.find(world.items, &(&1.id == "liuxi:douli"))
    assert douli.meta.armor_type == "head"
    assert douli.meta.armor_prop == %{defense: 2, dodge: -1}

    yaodai = Enum.find(world.items, &(&1.id == "liuxi:yaodai"))
    assert yaodai.meta.armor_type == "waist"
    assert yaodai.meta.armor_prop == %{dodge: 3}
  end

  test "铁铺房间摆放了斗笠与束腰带实例" do
    zone =
      world_zones()
      |> Enum.find(&(&1.id == "liuxi"))

    tiepupu = Enum.find(zone.rooms, &(&1.id == "liuxi:tiepupu"))
    instances = Map.get(tiepupu, :item_instances, [])
    item_ids = Enum.map(instances, & &1.item_id)

    assert "liuxi:douli" in item_ids
    assert "liuxi:yaodai" in item_ids
  end

  test "normalize_armor_type：body 别名、白名单外拒绝" do
    alias Kantele.World.Item.Meta

    assert Meta.normalize_armor_type("body") == "cloth"
    assert Meta.normalize_armor_type("HEAD") == "head"
    assert Meta.normalize_armor_type(" cloth ") == "cloth"
    assert Meta.normalize_armor_type("tail") == nil
    assert Meta.normalize_armor_type(42) == nil
    assert Meta.normalize_armor_type(nil) == nil
  end

  test "sanitize_prop：白名单过滤与非整数值丢弃" do
    alias Kantele.World.Item.Meta

    assert Meta.sanitize_prop(%{attack: 3, dodge: -1}) == %{attack: 3, dodge: -1}
    assert Meta.sanitize_prop(%{"parry" => 5}) == %{parry: 5}
    # 白名单外键（技能类加成）丢弃
    assert Meta.sanitize_prop(%{sword: 5, attack: 2}) == %{attack: 2}
    # 非整数值丢弃
    assert Meta.sanitize_prop(%{attack: "high"}) == nil
    assert Meta.sanitize_prop(%{}) == nil
    assert Meta.sanitize_prop(nil) == nil
  end

  test "镇广场摆放了新物品实例" do
    zone =
      world_zones()
      |> Enum.find(&(&1.id == "liuxi"))

    guangchang = Enum.find(zone.rooms, &(&1.id == "liuxi:guangchang"))
    instances = Map.get(guangchang, :item_instances, [])
    assert length(instances) == 2
  end

  # ---- init()/greeting()/accept_object()（converter 抽取 → meta 落位） ----

  test "xiaoer：init/greetings/accept 三块全量解析" do
    world = load_world()
    test_zone = Enum.find(world.zones, &(&1.id == "test"))
    xiaoer = Map.fetch!(test_zone.characters, :xiaoer).meta

    assert xiaoer.init.greet_delay == 1
    assert xiaoer.init.heartbeat == 0
    assert xiaoer.init.add_actions == ["drop", "exchange", "duihuan"]

    assert length(xiaoer.greetings) == 2
    assert Enum.all?(xiaoer.greetings, &String.contains?(&1, "{respect}"))

    assert Enum.any?(xiaoer.accept, &(&1.kind == "money" && &1.min == 1000 && &1.accept))
    assert Enum.any?(xiaoer.accept, &(&1.kind == "any" && &1.accept))

    # accept 台词池：any 规则 msg 为随机台词池（对应 LPC switch(random(N))）
    any_rule = Enum.find(xiaoer.accept, &(&1.kind == "any"))
    assert any_rule.msg == ["好！好！", "不需要的东西全给我！"]
    assert msg = Enum.find(xiaoer.accept, &(&1.kind == "money")).msg
    assert msg == ["小二一哈腰，说道：多谢您老，客官请上楼歇息。"]
  end

  test "furen：item_id/item_name 规则与 any 并存" do
    world = load_world()
    test_zone = Enum.find(world.zones, &(&1.id == "test"))
    furen = Map.fetch!(test_zone.characters, :furen).meta

    assert Enum.any?(furen.accept, &(&1.kind == "item_id" && &1.id == "wu zhi rong"))
    assert Enum.any?(furen.accept, &(&1.kind == "item_name" && &1.name == "明史辑略"))
    assert Enum.any?(furen.accept, &(&1.kind == "any" && &1.accept == true))
  end

  test "worker-liu：仅 init，greetings/accept 缺席" do
    world = load_world()
    test_zone = Enum.find(world.zones, &(&1.id == "test"))
    worker = Map.fetch!(test_zone.characters, :worker_liu).meta

    assert worker.init.heartbeat == 1
    assert worker.greetings == nil
    assert worker.accept == nil
  end

  test "普通 NPC（duke）：三块均缺席" do
    world = load_world()
    test_zone = Enum.find(world.zones, &(&1.id == "test"))
    duke = Map.fetch!(test_zone.characters, :duke).meta

    assert duke.init == nil
    assert duke.greetings == nil
    assert duke.accept == nil
  end

  test "menwei：guarder meta 解析（family + msgs）" do
    world = load_world()
    test_zone = Enum.find(world.zones, &(&1.id == "test"))
    menwei = Map.fetch!(test_zone.characters, :menwei)

    assert menwei.meta.guarder != nil
    assert menwei.meta.guarder.family == "白驼山庄"
    assert menwei.meta.guarder.msgs != %{}
    assert String.contains?(menwei.meta.guarder.msgs.refuse_other, "白驼山庄重地")
  end

  test "shaolin_da_mo：达摩 11 项门槛字段从 UCL 完整解析（不简化）" do
    world = load_world()
    da_mo = Enum.find(world.characters, &(&1.name == "达摩老祖"))
    assert da_mo != nil
    gate = da_mo.meta.apprentice

    assert gate.family == "少林派"
    assert gate.permit_recruit == true
    assert gate.exact_family == true
    assert gate.require_class == "bonze"
    assert gate.exact_generation == 36
    assert gate.min_int == 35
    assert gate.max_wpk == 3
    assert gate.min_skills == %{"buddhism" => 180, "dodge" => 180, "force" => 180, "parry" => 180}
    assert gate.min_exp == 1_000_000
    assert gate.rename_prefix == "渡"
    assert gate.rename_index == 1
    assert String.contains?(gate.int_deny, "悟性仍有不足")
  end

  test "#1556 拜师保真度：拒收/出家门/class 继承字段从 UCL 完整解析" do
    world = load_world()
    find = fn name -> Enum.find(world.characters, &(&1.name == name)) end

    hong = find.("洪安通")
    assert hong != nil
    assert hong.meta.apprentice.deny_all == true
    assert hong.meta.apprentice.deny_msg == "对不起，我神龙教不对外收徒。"

    murong = find.("慕容龙城")
    assert murong != nil
    assert murong.meta.apprentice.deny_all == true
    assert murong.meta.apprentice.deny_msg == "我不收徒弟。"
    assert String.contains?(murong.meta.apprentice.deny_msg_by_family["慕容世家"], "我早就不收徒弟了")

    for name <- ["宝象", "胜谛"] do
      gate = find.(name).meta.apprentice
      assert gate != nil
      assert gate.require_class == "bonze"
      assert gate.class == nil
      assert gate.class_deny == "你不是出家人，我们血刀门是不会收留的。如果你要出家，请找善勇师弟。"
    end

    dai = find.("戴永明")
    assert dai != nil
    assert dai.meta.apprentice.class == "fighter"
  end

  test "非守卫 NPC（xiaoer/furen/duke）guarder 为 nil" do
    world = load_world()
    test_zone = Enum.find(world.zones, &(&1.id == "test"))

    assert Map.fetch!(test_zone.characters, :xiaoer).meta.guarder == nil
    assert Map.fetch!(test_zone.characters, :furen).meta.guarder == nil
    assert Map.fetch!(test_zone.characters, :duke).meta.guarder == nil
  end

  test "xiaoer2：KNOWER+dealer 结构，goods 无果路径转注释不影响加载" do
    world = load_world()
    test_zone = Enum.find(world.zones, &(&1.id == "test"))
    xiaoer2 = Map.fetch!(test_zone.characters, :xiaoer2)

    assert xiaoer2.meta.init.add_actions == ["buy", "list"]
    assert length(xiaoer2.meta.greetings) == 2

    # test 区是旧转换器的测试夹具，不在 vendor 商品补齐范围内：
    # 它的 vendor_goods 仍以注释留存，goods 为 nil
    assert xiaoer2.meta.goods == nil
  end

  # ---- 商品引用解引用（同区 / 跨区 / 悬空） ----
  #
  # 注意：解引用发生在 Loader.parse_characters，结果只写进 world.characters
  # （房间里那份 Character 副本）；world.zones[].characters 里仍是未解引用的
  # 原始 meta。断言解引用结果必须从 world.characters 取。

  # ---- 夹具区不得污染正式世界 ----

  describe "test / global 夹具区不参与真实世界" do
    test "默认加载不含这两个区" do
      zone_ids = Kantele.World.Loader.load().zones |> Enum.map(& &1.id)

      refute "test" in zone_ids
      refute "global" in zone_ids
    end

    test "挂上夹具后两个区才出现" do
      zone_ids = load_world().zones |> Enum.map(& &1.id)

      assert "test" in zone_ids
      assert "global" in zone_ids
    end

    test "真实区的同名单间不受夹具影响（各区 id 独立命名）" do
      world = load_world()
      by_id = world.rooms |> Map.new(&{&1.id, &1})

      # test:cave / test:kedian 是夹具；baituo:cave 是真实区（两者同名不同 id）
      assert Map.has_key?(by_id, "test:cave")
      assert Map.has_key?(by_id, "test:kedian")
      assert Map.has_key?(by_id, "baituo:cave")
    end
  end

  defp vendor(world, zone_id, name) do
    Enum.find(world.characters, &(&1.meta.zone_id == zone_id and &1.name == name))
  end

  test "跨区商品引用解引用成目标区物品 id" do
    world = load_world()

    # 原 LPC changan/npc/liu.c 的 vendor_goods 写的是绝对路径
    # （/d/xiyu/obj/fire、/d/item/obj/chanhs），跨区售卖是原有语义
    liu = vendor(world, "changan", "刘老实")
    assert "xiyu:fire" in liu.meta.goods
    assert "item:chanhs" in liu.meta.goods

    # 原 LPC kaifeng/npc/hanzi.c 卖的是 /d/beijing/obj/luobo 等
    hanzi = vendor(world, "kaifeng", "菜贩子")
    assert "beijing:luobo" in hanzi.meta.goods
    assert "beijing:tudou" in hanzi.meta.goods
  end

  test "同区商品引用解引用成 <区>:<名>" do
    world = load_world()

    # 原 LPC beijing/npc/caifan.c：vendor_goods 为本区 obj/luobo、obj/tudou 等
    caifan = vendor(world, "beijing", "菜贩子")
    assert "beijing:luobo" in caifan.meta.goods
    assert "beijing:tudou" in caifan.meta.goods

    # 同区引用必须原样保留顺序（vendor_list 按 goods 顺序列货）
    assert caifan.meta.goods == [
             "beijing:luobo",
             "beijing:huluobo",
             "beijing:baicai",
             "beijing:dacong",
             "beijing:tudou"
           ]
  end

  test "goods 不残留未解引用的跨区引用串" do
    world = load_world()

    dangling =
      Enum.flat_map(world.characters, fn ch ->
        case ch.meta && ch.meta.goods do
          nil -> []
          goods -> Enum.filter(goods, &String.match?(&1, ~r/^[a-z0-9_]+\.items\./))
        end
      end)

    # 跨区引用（<区>.items.<名>.id）解不出 = loader 解引用坏了，必须为空。
    # 同区悬空（items.<名>.id）是「物品尚未建」的待补清单，随商品补齐逐步减少，
    # 不用在这里钉死数量。
    assert dangling == []
  end

  # ---- engage（accept_fight/hit/kill 抽取 → meta 落位） ----

  test "shouwei：engage 三键均拒绝、台词占位、继承回退注入" do
    world = load_world()
    test_zone = Enum.find(world.zones, &(&1.id == "test"))
    shouwei = Map.fetch!(test_zone.characters, :shouwei).meta

    assert shouwei.engage != nil
    assert shouwei.engage.fight.accept == false
    assert shouwei.engage.hit.accept == false
    assert shouwei.engage.kill.accept == false
    assert shouwei.engage.fight.msg == "{npc}吓了一跳，慌忙对{name}道：“小的不敢，小的不敢！”"
  end

  test "wudunru：fight 拒绝、hit/kill 接受并反杀（retaliate）" do
    world = load_world()
    test_zone = Enum.find(world.zones, &(&1.id == "test"))
    wudunru = Map.fetch!(test_zone.characters, :wudunru).meta

    assert wudunru.engage.fight.accept == false
    assert wudunru.engage.hit.accept == true
    assert wudunru.engage.hit.retaliate == true
    assert wudunru.engage.hit.spawn == []
    assert wudunru.engage.kill.accept == true
    assert wudunru.engage.kill.retaliate == true
  end

  test "jiang：accept_fight 接受，无台词无反杀" do
    world = load_world()
    test_zone = Enum.find(world.zones, &(&1.id == "test"))
    jiang = Map.fetch!(test_zone.characters, :jiang).meta

    assert jiang.engage.fight.accept == true
    assert jiang.engage.fight.msg == nil
    assert jiang.engage.fight.retaliate == false
  end

  test "huangyi：kill 拒绝但召唤保镖 spawn" do
    world = load_world()
    test_zone = Enum.find(world.zones, &(&1.id == "test"))
    huangyi = Map.fetch!(test_zone.characters, :huangyi).meta

    assert huangyi.engage.fight.accept == false
    assert huangyi.engage.kill.accept == false
    assert huangyi.engage.kill.retaliate == false
    assert huangyi.engage.kill.spawn == ["baobiao"]
  end

  test "无 accept_* 的 NPC（duke）engage 为 nil" do
    world = load_world()
    test_zone = Enum.find(world.zones, &(&1.id == "test"))
    duke = Map.fetch!(test_zone.characters, :duke).meta

    assert duke.engage == nil
  end

  defp world_zones() do
    load_world().zones
  end

  # ---- item_desc 墙牌/菜单 + valid_leave 出口阻挡（room 数据化） ----
  #
  # 全部按 `id`（含区名）定位，不按 `key`。房间 key 在全库大量重名（432 个 key 有
  # 多个属主：`majiu` 22 个区、`kedian` 19 个、`liandan_lin1` 同时属于 beijing 和
  # test），`Enum.find` 按 key 只会拿到迭代顺序里第一个，未必是想验的那个。

  test "bet 房间：item_desc 解析 paizi 规则板" do
    world = load_world()
    bet = Enum.find(world.rooms, &(&1.id == "test:bet"))

    assert bet != nil
    assert Map.has_key?(bet.item_desc, "paizi")
    assert String.contains?(bet.item_desc["paizi"], "赌博规则")
    assert String.contains?(bet.item_desc["paizi"], "一赢三十六")
  end

  test "cave 房间：valid_leave 阻挡结构化为 exit_vetoes" do
    world = load_world()
    cave = Enum.find(world.rooms, &(&1.id == "test:cave"))

    assert cave != nil

    assert cave.exit_vetoes == [
             %{
               direction: "in",
               condition: nil,
               message: "蟒蛇盘在岩洞口，将路封了个严实。",
               all_dirs: false
             }
           ]
  end

  test "kedian 房间：两条条件阻挡都被保留" do
    world = load_world()
    kedian = Enum.find(world.rooms, &(&1.id == "test:kedian"))

    assert kedian != nil
    assert length(kedian.exit_vetoes) == 2
    assert Enum.any?(kedian.exit_vetoes, &(&1.direction == "up"))
    assert Enum.any?(kedian.exit_vetoes, &(&1.direction == "west"))
  end

  # Locate by `id`, never by `key`: room keys repeat across zones (there are 432
  # duplicated keys in the world - `majiu` in 22 zones, `chufang` in 20, `road2` in
  # 19, `liandan_lin1` in both beijing and test).  An `Enum.find` on `key` returns
  # whichever zone comes first in iteration order, which is how this test used to
  # assert against beijing:liandan_lin1 - a room that legitimately has four exits -
  # while claiming to check test:liandan_lin1's dangling ones.
  test "liandan_lin1 房间：宏继承合并属性生效（名称/描述），悬挂出口被丢弃" do
    world = load_world()

    # beijing owns a room with the same key and it has all four exits wired up, so
    # the ambiguity is real rather than theoretical.
    assert Enum.any?(world.rooms, &(&1.id == "beijing:liandan_lin1"))

    room = Enum.find(world.rooms, &(&1.id == "test:liandan_lin1"))

    assert room != nil
    assert room.name == "城西后林"
    assert room.description =~ "这是一片茂密的树林"
    assert room.description =~ "遮蔽得暗然无光"

    # LPC 源码里的四个出口（south/north/east/west）目标房间在库中均不存在，loader 全部丢弃
    for dir <- ["south", "north", "east", "west"] do
      refute Enum.any?(room.exits, &(&1.exit_name == dir)),
             "悬挂出口 #{dir} 不应被保留"
    end

    # assign_room_coords.py 为孤儿房 liandan_lin 补了 room_exits 块，并用一条 down
    # 把它接到可达区域；liandan_lin 真实存在，所以这条出口现在会被 loader 保留。
    assert [%Kalevala.World.Exit{} = down] = room.exits
    assert down.exit_name == "down"
    assert down.end_room_id == "test:liandan_lin"
    assert down.id == "test:liandan_lin1:down"
  end

  test "liandan_lin 房间：父类（inherit ROOM）也正常加载" do
    world = load_world()
    room = Enum.find(world.rooms, &(&1.id == "test:liandan_lin"))
    assert room != nil
  end

  # ---- 第十二批：物品侧 add_action 动词表（actions / read_text） ----

  # 直接调 parse_item/4（不走全量夹具世界）：UCL 顶层 `actions = [{ verb handler }]`
  # 与 `read_text` 的解析。类型错误的条目应被丢弃而不是拖垮加载（P7）。
  test "parse_item：actions 逐条解析 verb/handler，畸形条目丢弃" do
    zone = %Kantele.World.Zone{id: "test"}

    {_key, item} =
      Kantele.World.Loader.parse_item(
        zone,
        "muqin",
        %{
          name: "木琴",
          description: "一个平凡的木琴。",
          verbs: ["get"],
          actions: [
            %{verb: "play", handler: "play_qin"},
            %{verb: "", handler: "play_qin"},
            %{verb: "read"},
            "not-a-map"
          ],
          read_text: "  羽毛扇始于周昭王时。\n"
        },
        %{}
      )

    assert item.id == "test:muqin"
    assert item.meta.actions == [%{verb: "play", handler: "play_qin"}]
    assert item.meta.read_text == "  羽毛扇始于周昭王时。\n"
  end

  test "parse_item：无 actions/read_text 时取默认值（空表 / nil）" do
    zone = %Kantele.World.Zone{id: "test"}

    {_key, item} =
      Kantele.World.Loader.parse_item(
        zone,
        "changjian",
        %{
          name: "长剑",
          description: "青钢剑",
          verbs: ["get"]
        },
        %{}
      )

    assert item.meta.actions == []
    assert item.meta.read_text == nil
  end

  test "parse_item：空串 read_text 归一为 nil" do
    zone = %Kantele.World.Zone{id: "test"}

    {_key, item} =
      Kantele.World.Loader.parse_item(
        zone,
        "book",
        %{
          name: "书",
          description: "空书",
          verbs: [],
          read_text: "   "
        },
        %{}
      )

    assert item.meta.read_text == nil
  end

  # ---- R7：`verbs` 是可选键 ----
  #
  # `npc/obj/*` 下被误分类成 `characters` 的物品块（R7 改名回 `items`）带的是
  # NPC 形状的键（aliases/description/name），从来没有 `verbs`。原本
  # `parse_item/4` 对 `item_data.verbs` 是裸访问，一改名就
  # `key :verbs not found in: ...` 把整个区加载打翻（实测 78 个用例连带红）。
  # 同函数里 meta/aliases/messages/actions/read_text 全都走 Map.get 容错，
  # 唯独 verbs 漏了 —— 这里补回归。
  test "parse_item：缺 verbs 键时取空动词表，不抛 KeyError" do
    zone = %Kantele.World.Zone{id: "test"}

    {_key, item} =
      Kantele.World.Loader.parse_item(
        zone,
        "baiyunxiudan",
        %{
          name: "白云熊胆丸",
          aliases: ["baiyunxiudan wan", "wan"],
          description: "这是一颗武林人士梦寐以求的疗伤圣药。"
        },
        %{}
      )

    assert item.id == "test:baiyunxiudan"
    assert item.meta.aliases == ["baiyunxiudan wan", "wan"]
    assert item.verbs == []
  end

  # ---- P3：容器液体 `liquid`（LPC `set("liquid", ([...]))`） ----

  test "parse_item：liquid 映射解析，数值键归一为整数" do
    zone = %Kantele.World.Zone{id: "test"}

    {_key, item} =
      Kantele.World.Loader.parse_item(
        zone,
        "jiudai",
        %{
          name: "酒袋",
          description: "一个用来装米酒的大酒袋。",
          verbs: ["get"],
          meta: %{
            max_liquid: 15,
            liquid: %{type: "alcohol", name: "米酒", remaining: 15, drunk_apply: 3}
          }
        },
        %{}
      )

    assert item.meta.max_liquid == 15
    assert item.meta.liquid == %{type: "alcohol", name: "米酒", remaining: 15, drunk_apply: 3}
  end

  test "parse_item：liquid 的字符串数值被接受（elias 把 true/数字写成字符串的兜底）" do
    zone = %Kantele.World.Zone{id: "test"}

    {_key, item} =
      Kantele.World.Loader.parse_item(
        zone,
        "tea",
        %{
          name: "盖碗茶",
          description: "一碗茶。",
          verbs: [],
          meta: %{liquid: %{type: "tea", name: "茶水", remaining: "4", supply: "10"}}
        },
        %{}
      )

    assert item.meta.liquid.remaining == 4
    assert item.meta.liquid.supply == 10
  end

  test "parse_item：liquid 缺 remaining 或非 map 时归一为 nil（不拖垮加载）" do
    zone = %Kantele.World.Zone{id: "test"}

    {_key, missing} =
      Kantele.World.Loader.parse_item(
        zone,
        "a",
        %{name: "A", description: "a", verbs: [], meta: %{liquid: %{type: "water"}}},
        %{}
      )

    assert missing.meta.liquid == nil

    {_key, bad} =
      Kantele.World.Loader.parse_item(
        zone,
        "b",
        %{name: "B", description: "b", verbs: [], meta: %{liquid: "not-a-map"}},
        %{}
      )

    assert bad.meta.liquid == nil
  end

  test "parse_item：无 liquid 的物品该字段为 nil" do
    zone = %Kantele.World.Zone{id: "test"}

    {_key, item} =
      Kantele.World.Loader.parse_item(
        zone,
        "jian",
        %{name: "剑", description: "一柄剑", verbs: [], meta: %{damage: 10}},
        %{}
      )

    assert item.meta.liquid == nil
  end

  # ---- ask_handler（loader 解析进 NonPlayerMeta，AskCommand 据此分发）----

  test "ask_handler 从 UCL 解析进 NonPlayerMeta（白无常/黑无常/地藏王）" do
    # 全量加载（death 区在夹具世界之外），逐区摊平取角色
    world = Kantele.World.Loader.load()
    all_chars = world.zones |> Enum.flat_map(fn z -> Map.values(z.characters) end)

    bai = Enum.find(all_chars, &(&1.id == "death:bai"))
    hei = Enum.find(all_chars, &(&1.id == "death:hei"))
    dizang = Enum.find(all_chars, &(&1.id == "death:dizangwang"))

    assert bai != nil, "death:bai 应已加载"
    assert hei != nil, "death:hei 应已加载"
    assert dizang != nil, "death:dizangwang 应已加载"

    # 修复前 loader 不解析该字段，meta.ask_handler 恒为 nil，
    # 导致 `ask 还阳 白无常` / `ask 转世 地藏王` 穿透到事件流而静默失败。
    assert bai.meta.ask_handler == "Kantele.NPC.Wuchang"
    assert hei.meta.ask_handler == "Kantele.NPC.Wuchang"
    assert dizang.meta.ask_handler == "Kantele.NPC.Dizangwang"
  end

  # ---- P0-1 容器字段（2026-12-15 批量回填回归锚点，21 种 LPC 真容器）----
  #
  # 每种按 LPC create() 的 set_max_encumbrance / is_container() 写入 meta。
  test "真容器 21 种 meta.is_container/max_encumbrance 已正确解析" do
    world = load_world()

    expected = [
      {"clone_lib:dymo", 200},
      {"clone_lib:giftbox", 10_000},
      {"clone_lib:muding", 600},
      {"clone_lib:yanbo", 200},
      {"baituo:zhulou", 100_000},
      {"chengdu:shelf", 800_000},
      {"city:mabudai", 10_000},
      {"city:box", 100_000},
      {"city:box_npc", 5_000},
      {"jingzhou:mabudai", 10_000},
      {"suzhou:box", 5_000},
      {"emei:yaodai", 1_000},
      {"mingjiao:yaodai", 1_000},
      {"shaolin:yaodai", 1_000},
      {"kaifeng:caikuang", 8_000},
      {"tulong:shelf", 800_000},
      {"tulong:ding", 800_000},
      {"wudang:table", 8_000_000},
      {"wudu:zhulou", 15_000},
      {"wudu:zhulou2", 15_000},
      {"xiaoyao:putuan", 10_000}
    ]

    for {id, max_enc} <- expected do
      item = Enum.find(world.items, &(&1.id == id))
      assert item != nil, "#{id} 应已加载"
      assert item.meta.is_container == true, "#{id} meta.is_container 应为 true"

      assert item.meta.max_encumbrance == max_enc,
             "#{id} meta.max_encumbrance 应为 #{inspect(max_enc)}"

      assert item.meta.is_depot == false, "#{id} meta.is_depot 应为 false（无 LPC 定义）"
    end

    # 负例：非容器物品保持 is_container=false
    changjian = Enum.find(world.items, &(&1.id == "liuxi:changjian"))
    assert changjian.meta.is_container == false
    assert changjian.meta.max_encumbrance == nil
  end

  # ---- P0 wudang/guest 进香客交叉随机属性（age → combat_exp / money） ----
  #
  # LPC d/wudang/npc/guest.c create()：
  #   age = 20 + random(40)              # 20..59
  #   set("combat_exp", 150 + age * 10)
  #   add_money("silver", 3 + age / 10)  # 整除
  #
  # EX 对应：UCL 顶层 `random_attrs = {...}` 提供 base/span/per_age 规格，
  # loader 逐实例掷骰后回填进 age / stats.combat_exp / money（见
  # Loader.apply_random_attrs/1）。
  test "wudang/guest 进香客按 LPC create() 生成交叉随机属性" do
    world = Kantele.World.Loader.load()

    guests =
      Enum.filter(world.characters, fn ch ->
        ch.meta.zone_id == "wudang" and ch.name == "进香客"
      end)

    assert length(guests) > 0, "应能在世界里找到 wudang 进香客实例"

    for guest <- guests do
      stats = guest.meta.stats
      age = guest.meta.age

      assert is_integer(age) and age >= 20 and age <= 59,
             "进香客 age 应为 20 + random(40) → 20..59，实际 #{inspect(age)}"

      assert stats.combat_exp == 150 + age * 10,
             "进香客 combat_exp 应为 150 + age*10，实际 #{inspect(stats.combat_exp)} (age=#{age})"

      money = guest.meta.money || %{}
      silver = Map.get(money, "silver", 0)
      assert silver == 3 + div(age, 10),
             "进香客 silver 应为 3 + div(age, 10)，实际 #{silver} (age=#{age})"

      assert guest.meta.coins == silver * 100,
             "进香客 coins 应等于 silver * 100，实际 #{guest.meta.coins}"
    end
  end

  # ---- changan/fujiang 随机兵器 + 对应技能（LPC fujiang.c::determine_data） ----
  #
  # LPC:
  #   switch(random(5)) { case 0: weapon_file="changjian"; skill="sword"; ...
  #                       case 4: weapon_file="axe"; skill="axe"; }
  #   set_skill(skill, 120);
  #   carry_object(__DIR__"obj/" + weapon_file)->wield();
  #
  # EX 对应：UCL 顶层 `random_loadout = { options = [...] }`，loader 逐 NPC
  # 实例掷一次，选中兵器解引用后追加进 carry、技能写入 stats.skills。
  test "changan/fujiang 按 LPC determine_data() 随机配兵器与对应技能" do
    world = load_world()

    fujiangs =
      Enum.filter(world.characters, fn ch ->
        ch.meta.zone_id == "changan" and ch.name == "副将"
      end)

    assert length(fujiangs) > 0, "应能在世界里找到 changan 副将实例"

    pairs = [
      {"sword", "changan:changjian"},
      {"blade", "changan:gangdao"},
      {"staff", "changan:gangzhang"},
      {"whip", "changan:changbian"},
      {"axe", "changan:axe"}
    ]

    for fj <- fujiangs do
      skills = fj.meta.stats.skills
      carry = fj.meta.carry

      # 随身必带战甲
      assert "changan:zhanjia" in carry, "副将应携带 zhanjia，实际 carry=#{inspect(carry)}"

      # 恰好随机到五组「技能 + 兵器」之一，且二者对应
      matched =
        Enum.filter(pairs, fn {skill, weapon} ->
          Map.get(skills, skill) == 120 and weapon in carry
        end)

      assert length(matched) == 1,
             "副将应恰好命中一组 skill=120 + 对应兵器，实际 skills=#{inspect(skills)} carry=#{inspect(carry)}"

      [{skill, weapon}] = matched

      # 其余四个随机技能不应存在
      for {other_skill, _} <- pairs, other_skill != skill do
        assert Map.get(skills, other_skill) == nil,
               "副将不应同时拥有 #{other_skill}（命中 #{skill}）"
      end

      # 五个候选兵器中只带选中的那一把
      weapon_ids = Enum.map(pairs, fn {_, w} -> w end)
      carried_weapons = Enum.filter(carry, &(&1 in weapon_ids))
      assert carried_weapons == [weapon], "副将应只带一把随机兵器，实际 #{inspect(carried_weapons)}"
    end
  end

  # ---- 重复 engage 块（Elias 解析为值列表）合并 ----
  #
  # 部分 UCL 同时保留转换器产出的 `engage = {...}` 与 backfill 追加的简化块，
  # Elias 把同一 map 的重复键解析成值列表；parse_engage/1 列表子句按
  # 「先出现优先」逐键合并，不再整块丢弃。
  test "重复 engage 块合并为完整 engage 配置（tulong/chang 常金鹏）" do
    world = load_world()

    changs =
      Enum.filter(world.characters, fn ch ->
        ch.meta.zone_id == "tulong" and ch.name == "常金鹏"
      end)

    assert length(changs) > 0, "应能在世界里找到 tulong 常金鹏实例"

    for ch <- changs do
      engage = ch.meta.engage
      assert is_map(engage), "常金鹏 engage 不应为 nil"
      assert engage.fight.accept == true
      assert engage.hit.accept == true
      assert engage.kill.accept == true
      # 先出现的转换器块（带 msg/retaliate）优先
      assert engage.kill.msg =~ "他奶奶的"
      assert engage.kill.retaliate == true
    end
  end

  # ---- tulong NPC 的 ansuan_msg / damage_immune / kill 拒绝规则 ----
  #
  # LPC 覆写：chang.c::accept_ansuan（notify_fail 专属文案）、yin.c 空覆写
  # receive_damage/receive_wound、ada.c::accept_kill（notify_fail 拒绝杀人）。
  test "tulong NPC 的 ansuan_msg / damage_immune / kill 拒绝规则落位" do
    world = load_world()

    chang =
      Enum.find(world.characters, fn ch ->
        ch.meta.zone_id == "tulong" and ch.name == "常金鹏" and ch.meta.ansuan_msg
      end)

    assert chang.meta.ansuan_msg =~ "只见会场里黑压压的挤满了人"

    yin = Enum.find(world.characters, fn ch -> ch.meta.zone_id == "tulong" and ch.name == "殷素素" end)
    assert yin.meta.damage_immune == true

    ada =
      Enum.find(world.characters, fn ch ->
        ch.meta.zone_id == "tulong" and ch.name == "阿大" and ch.meta.ansuan_msg
      end)

    assert ada.meta.ansuan_msg =~ "只见楼上人影晃动"
    assert ada.meta.engage.kill.accept == false
    assert ada.meta.engage.kill.msg =~ "刹那间你只觉得下不了手"
  end
end
