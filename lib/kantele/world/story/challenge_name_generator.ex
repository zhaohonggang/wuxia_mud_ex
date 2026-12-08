defmodule Kantele.World.Story.ChallengeNameGenerator do
  @moduledoc """
  生成类挑战者姓名生成器（对应 LPC `include/npc/{japanese,indian,european}.c`）。

  LPC `NPC_D->create_challenger()`（npcd.c:393-424）按国籍调用不同姓名函数：
  - 日本   → generate_jp_name()  （include/npc/japanese.c）
  - 天竺   → generate_in_name()  （include/npc/indian.c）
  - 英吉利 → generate_e_name()    （include/npc/european.c）
  - 法兰西/西班牙/葡萄牙/比利时/荷兰 → generate_e_name()（同 european.c）

  所有函数均接受可选 `rng`（默认 `:rand.uniform/1`），便于测试确定性输出。
  """

  # ---- 日本姓名池（include/npc/japanese.c）----

  @jp_sname %{
    "白木" => "baimu",
    "北条" => "beitiao",
    "川岛" => "chuandao",
    "村正" => "cunzheng",
    "东" => "dong",
    "东条" => "dongtiao",
    "丰臣" => "fengchen",
    "服部" => "fubu",
    "高桥" => "gaoqiao",
    "黑田" => "heitian",
    "酒井" => "jiujing",
    "濑川" => "laichuan",
    "毛利" => "maoli",
    "木下" => "muxia",
    "青木" => "qingmu",
    "齐藤" => "qiteng",
    "松下" => "songxia",
    "山本" => "shanben",
    "手冢" => "shouzhong",
    "田中" => "tianzhong",
    "藤泽" => "tengze",
    "土肥" => "tufei",
    "武宫" => "wugong",
    "小山" => "xiaoshan",
    "小林" => "xiaolin",
    "小渊" => "xiaoyuan",
    "细川" => "xichuan",
    "依田" => "yitian",
    "织田" => "zhitian",
    "阵内" => "zhennei",
    "中田" => "zhongtian",
    "竹中" => "zhuzhong",
    "最上" => "zuishang"
  }

  @jp_pname %{
    "an" => "安",
    "ao" => "傲敖",
    "bang" => "邦",
    "bei" => "北倍贝备",
    "biao" => "标",
    "cao" => "草",
    "cang" => "苍仓",
    "chang" => "昌",
    "chi" => "迟驰",
    "ci" => "此慈",
    "dong" => "东",
    "fa" => "法",
    "fan" => "凡蕃",
    "fang" => "访",
    "feng" => "风丰奉枫",
    "fu" => "夫符",
    "gao" => "高",
    "hao" => "昊",
    "hong" => "宏",
    "hui" => "惠",
    "ji" => "极基记纪季继吉绩稷奇",
    "jian" => "渐剑见",
    "ke" => "科",
    "lang" => "朗琅",
    "li" => "历利立力",
    "lin" => "临",
    "mao" => "瑁",
    "nan" => "南",
    "qian" => "谦千",
    "qin" => "钦",
    "qing" => "庆",
    "ran" => "然",
    "ren" => "仁刃壬仞",
    "shang" => "上",
    "shen" => "审神申慎",
    "shi" => "师史石时十世士适",
    "si" => "思斯司",
    "tian" => "天田忝",
    "wan" => "万",
    "wei" => "卫微伟维威",
    "wu" => "物务武午",
    "xi" => "席洗夕",
    "xiao" => "萧霄",
    "xiong" => "雄",
    "yang" => "洋阳央",
    "yi" => "易亦伊夷义宜仪译逸奕弈懿",
    "yin" => "因引",
    "ying" => "映英影",
    "you" => "右酉",
    "yu" => "渔语预",
    "zhi" => "制知智志直治",
    "zhong" => "中",
    "zhou" => "周州舟",
    "zhu" => "竹足",
    "zhuo" => "卓擢",
    "zi" => "子",
    "zong" => "宗",
    "zuo" => "左"
  }

  @jp_number %{
    "tai" => "太",
    "ci" => "次",
    "san" => "三",
    "si" => "四",
    "wu" => "五"
  }

  # ---- 印度姓名池（include/npc/indian.c）----

  @ma_sname_i %{
    "萨" => "sa",
    "拉" => "la",
    "阿" => "a",
    "乌" => "wu",
    "阿比" => "abi",
    "亚比" => "yabi",
    "尤利" => "youli",
    "戡挞" => "kanda",
    "思戈" => "sige",
    "亨达" => "hengda",
    "腾格" => "tengge",
    "佛答" => "foda",
    "西戈" => "sige",
    "沙戈" => "shage",
    "帕鲁" => "palu",
    "科纳" => "kena",
    "摩利" => "moli",
    "干亚" => "ganya",
    "玛曼可" => "mamanke",
    "斯坎挞" => "sikanda",
    "玛斯鲁" => "masilu",
    "曼克雅" => "mankeya"
  }

  @ma_pname_i %{
    "牟禄" => "molu",
    "摩克" => "moke",
    "曼都" => "mandu",
    "尤拿" => "youna",
    "占科" => "zhanke",
    "尚柯" => "shangke",
    "法特" => "fate",
    "休利" => "xiuli",
    "昊戈" => "haoge",
    "达姆" => "damu",
    "利姆" => "limu",
    "斯穆" => "simu",
    "罕特" => "hante",
    "罕么" => "hanme",
    "塔姆" => "tamu",
    "恩姆" => "enmu",
    "海穆" => "haimu",
    "甘姆" => "ganmu",
    "斯玛特" => "simate",
    "翰南利" => "hannali",
    "西曼达" => "simanda",
    "亚利达" => "yalida",
    "斯曼卡" => "simanka",
    "菲穆达" => "feimuda"
  }

  # ---- 欧洲姓名池（include/npc/european.c，供英吉利及五国共用）----

  @e_gname %{
    "罗伯特" => "robert",
    "戴维得" => "david",
    "罗德" => "rod",
    "阿贝尔" => "abel",
    "肯尼" => "kenny",
    "丹尼尔" => "daniel",
    "大卫" => "dave",
    "戴维恩" => "devin",
    "道恩" => "don",
    "怀特" => "white",
    "布鲁克" => "brook",
    "巴克" => "buck",
    "查里斯" => "charles",
    "克里斯特" => "christ",
    "克里斯托尔" => "christopher",
    "克里弗德" => "clifford",
    "克拉克" => "clark",
    "埃里维斯" => "elvis",
    "弗德" => "ford",
    "哈里" => "harry",
    "希曼" => "hyman",
    "杰克" => "jack",
    "杰夫" => "jeff",
    "约翰" => "john",
    "朱里安" => "julian",
    "兰伯特" => "lambert",
    "迈克斯" => "max",
    "迈克尔" => "michael",
    "威廉" => "william",
    "菲利浦" => "philip"
  }

  @e_sname %{
    "皮克克" => "pycock",
    "阿伯特" => "abbot",
    "艾思比特" => "aisbett",
    "里格特索思" => "rigoutsos",
    "维斯" => "weiss",
    "布拉蒂" => "brady",
    "拉斯特曼" => "lustman",
    "比恩弗德" => "binford",
    "巴纳蒂" => "barnard",
    "兰伯" => "lamb",
    "布鲁斯蒂恩" => "blostein",
    "费思格勒" => "fischler",
    "艾格特" => "eggert",
    "弗格拉斯" => "faugeras",
    "艾丁格" => "ettinger",
    "格林姆逊" => "grimson",
    "伍德斯" => "woods",
    "汉森" => "hansen",
    "汉贝尔" => "hampel",
    "哈拉里克" => "haralick",
    "内瓦蒂亚" => "nevatia",
    "塞吉维克" => "sedgewick",
    "威格斯勒" => "wechsler",
    "沃尔夫" => "wolff"
  }

  # ---- public API ----

  @doc """
  LPC `generate_jp_name()` 的 Elixir 移植。

  算法：
  1. 从 jp_sname 随机取姓氏；
  2. `select_a(jp_pname, 姓拼音)` 取名字首字；
  3. random(2) 为真：再 `select_a(jp_pname)` 取名字尾字；
     为假：`select_a(jp_number)` 取称呼，random(3) 为真则 `首字+尾字+"郎"`，
           否则 `首字+=尾字`；尾字清空；
  4. random(2)：case 0 姓+首+尾，case 1 姓+首。
  """
  def generate_jp_name(rng \\ &:rand.uniform/1) do
    ks = Map.keys(@jp_sname)
    sname = Enum.at(ks, rng.(length(ks)) - 1)
    sid = @jp_sname[sname]

    {_id1, g1} = select_a(@jp_pname, sid, rng)

    {g1_final, g2} =
      cond do
        rng.(2) == 1 ->
          {g2, _id2} = select_a(@jp_pname, sid, rng)
          {g1, g2}

        true ->
          {g2, _id2} = select_a(@jp_number, sid, rng)

          cond do
            rng.(3) == 1 ->
              {g2 <> "郎", ""}

            true ->
              {g1 <> g2, ""}
          end
      end

    name_part = if rng.(2) == 1, do: g1_final <> g2, else: g1_final

    sname <> name_part
  end

  @doc """
  LPC `generate_in_name()` 的 Elixir 移植。

  从 ma_sname_i 随机取姓氏，从 ma_pname_i 均匀随机取名字，拼接。
  """
  def generate_in_name(rng \\ &:rand.uniform/1) do
    ks = Map.keys(@ma_sname_i)
    kp = Map.keys(@ma_pname_i)
    sname = Enum.at(ks, rng.(length(ks)) - 1)
    pname = Enum.at(kp, rng.(length(kp)) - 1)
    sname <> pname
  end

  @doc """
  LPC `generate_e_name()` 的 Elixir 移植。

  从 e_gname 随机取名，从 e_sname 均匀随机取姓，中间以 "·" 连接。
  供英吉利、法兰西、西班牙、葡萄牙、比利时、荷兰共用。
  """
  def generate_e_name(rng \\ &:rand.uniform/1) do
    gkeys = Map.keys(@e_gname)
    skeys = Map.keys(@e_sname)
    given = Enum.at(gkeys, rng.(length(gkeys)) - 1)
    surname = Enum.at(skeys, rng.(length(skeys)) - 1)
    given <> "·" <> surname
  end

  # 按国籍派发
  @doc "按 LPC npcd.c::create_npc 的 nation→姓名函数映射派发"
  def generate_name(nation, rng \\ &:rand.uniform/1)

  def generate_name("日本", rng), do: generate_jp_name(rng)
  def generate_name("天竺", rng), do: generate_in_name(rng)
  def generate_name("英吉利", rng), do: generate_e_name(rng)

  def generate_name(nation, rng)
      when nation in ["法兰西", "西班牙", "葡萄牙", "比利时", "荷兰"],
      do: generate_e_name(rng)

  def generate_name(_nation, _rng), do: nil

  # ---- 内部：LPC select_a(mapping, except) ----

  # 按 value 字符长度加权随机选 key，排除 except 中包含的 key，
  # 从选中 value 的偶数下标取一个字符。返回 {key, char}。
  defp select_a(mapping, except, rng) do
    keys = Map.keys(mapping)

    total =
      keys
      |> Enum.map(fn k -> String.length(mapping[k]) end)
      |> Enum.sum()

    {selected_key, offset} = pick_key(keys, mapping, total, rng, except)

    chars = String.graphemes(mapping[selected_key])
    even_idx = :erlang.band(offset, 0xFFFE)
    char = Enum.at(chars, max(even_idx, 0)) || ""

    {selected_key, char}
  end

  # 按字符长度分段抽 key；若被 except 排除则重抽。
  defp pick_key(keys, mapping, total, rng, except) do
    # LPC random(total) → 0..total-1
    r = rng.(total) - 1

    {selected, offset, _remaining} =
      Enum.reduce(keys, {nil, 0, r}, fn k, {sel, off, rem} ->
        if is_nil(sel) do
          len = String.length(mapping[k])

          if rem < len do
            {k, rem, rem}
          else
            {sel, off, rem - len}
          end
        else
          {sel, off, rem}
        end
      end)

    cond do
      is_nil(selected) ->
        # 不应发生（r 在 0..total-1），作为 fallback 取首个
        {hd(keys), 0}

      except != "" and String.contains?(except, selected) ->
        pick_key(keys, mapping, total, rng, except)

      true ->
        {selected, offset}
    end
  end
end
