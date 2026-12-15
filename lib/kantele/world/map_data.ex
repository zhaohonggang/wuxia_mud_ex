defmodule Kantele.World.MapData do
  @moduledoc """
  LPC `adm/daemons/mapd.c` 的全量静态数据与纯函数。
  
  地图正文保留在 `data/map/*.txt`（LPC `help/map_*` 原样复制）；颜色链严格按
  `color_filter -> mark_map -> @R/@N 替换` 复刻。
  """

  @map_short_order [
    "xiyu",
    "gaochang",
    "xingxiu",
    "guanwai",
    "city",
    "fuzhou",
    "xiangyang",
    "suzhou",
    "hangzhou",
    "quanzhou",
    "lingzhou",
    "chengdu",
    "jingzhou",
    "jiaxing",
    "nanyang",
    "foshan",
    "dali",
    "changan",
    "wugong",
    "hengyang",
    "beijing",
    "shaolin",
    "wudang",
    "emei",
    "qingcheng",
    "mingjiao",
    "quanzhen",
    "hengyang",
    "taishan",
    "huashan",
    "hengshan",
    "songshan",
    "huanghe",
    "lingjiu",
    "gumu",
    "meizhuang",
    "tianlongsi",
    "xueshan",
    "taohua",
    "baituo",
    "shenlong",
    "yanziwu",
    "village",
    "xiakedao",
    "xiaoyao",
    "wanjiegu",
    "xuedao",
    "guiyun",
    "heimuya",
    "motianya",
    "nanhai",
    "tiezhang",
    "kaifeng",
    "ruzhou",
    "zhongzhou",
    "luoyang",
    "lingxiao",
    "lanzhou",
    "wudujiao",
    "honghua",
    "kunming",
    "jueqing"
  ]
  @map_short %{
    "xiyu" => "西域",
    "gaochang" => "高昌附近",
    "xingxiu" => "星宿海",
    "guanwai" => "关外",
    "city" => "扬州",
    "fuzhou" => "福州",
    "xiangyang" => "襄阳",
    "suzhou" => "苏州",
    "hangzhou" => "杭州",
    "quanzhou" => "泉州",
    "lingzhou" => "灵州",
    "chengdu" => "成都",
    "jingzhou" => "荆州",
    "jiaxing" => "嘉兴",
    "nanyang" => "南阳",
    "foshan" => "佛山",
    "dali" => "大理",
    "changan" => "长安",
    "wugong" => "武功",
    "beijing" => "北京",
    "shaolin" => "少林",
    "wudang" => "武当",
    "emei" => "峨嵋",
    "qingcheng" => "青城",
    "mingjiao" => "昆仑山",
    "quanzhen" => "终南山",
    "hengyang" => "衡山",
    "taishan" => "泰山",
    "huashan" => "华山",
    "hengshan" => "恒山",
    "songshan" => "嵩山",
    "huanghe" => "黄河",
    "lingjiu" => "天山",
    "gumu" => "古墓",
    "meizhuang" => "梅庄",
    "tianlongsi" => "天龙寺",
    "xueshan" => "雪山",
    "taohua" => "桃花岛",
    "baituo" => "白驼山",
    "shenlong" => "神龙岛",
    "yanziwu" => "燕子坞",
    "village" => "华山村",
    "xiakedao" => "侠客岛",
    "xiaoyao" => "逍遥林",
    "wanjiegu" => "万劫谷",
    "xuedao" => "大雪山",
    "guiyun" => "归云庄",
    "heimuya" => "黑木崖",
    "motianya" => "摩天崖",
    "nanhai" => "南海之滨",
    "tiezhang" => "铁掌山",
    "kaifeng" => "开封",
    "ruzhou" => "汝州",
    "zhongzhou" => "中州",
    "luoyang" => "洛阳",
    "lingxiao" => "凌霄城",
    "lanzhou" => "兰州",
    "wudujiao" => "五毒教",
    "honghua" => "红花会",
    "kunming" => "昆明",
    "jueqing" => "绝情谷"
  }

  @map_to %{
    "xiyu" => ["map_xy"],
    "gaochang" => ["map_xy"],
    "xingxiu" => ["map_xxh"],
    "guanwai" => ["map_gw"],
    "city" => ["map_yz"],
    "fuzhou" => ["map_fz"],
    "xiangyang" => ["map_xi"],
    "suzhou" => ["map_sz"],
    "hangzhou" => ["map_hz"],
    "quanzhou" => ["map_qz"],
    "lingzhou" => ["map_lz"],
    "chengdu" => ["map_cd"],
    "jingzhou" => ["map_jz"],
    "jiaxing" => ["map_jx"],
    "nanyang" => ["map_ny"],
    "foshan" => ["map_fs"],
    "dali" => ["map_dl", "map_dls"],
    "changan" => ["map_ca"],
    "wugong" => ["map_wg"],
    "beijing" => ["map_bj"],
    "shaolin" => ["map_sl"],
    "wudang" => ["map_wd"],
    "emei" => ["map_em"],
    "qingcheng" => ["map_qc"],
    "mingjiao" => ["map_kl"],
    "quanzhen" => ["map_zn", "map_cyg"],
    "hengyang" => ["map_ss", "map_hy"],
    "taishan" => ["map_es"],
    "huashan" => ["map_ws"],
    "hengshan" => ["map_ns"],
    "songshan" => ["map_cs"],
    "huanghe" => ["map_hh"],
    "lingjiu" => ["map_ljg"],
    "gumu" => ["map_gm"],
    "meizhuang" => ["map_mz"],
    "tianlongsi" => ["map_tls"],
    "xueshan" => ["map_xss"],
    "taohua" => ["map_thd"],
    "baituo" => ["map_bts"],
    "shenlong" => ["map_sld"],
    "yanziwu" => ["map_yzw"],
    "village" => ["map_hsc"],
    "xiakedao" => ["map_xkd"],
    "xiaoyao" => ["map_xyl"],
    "wanjiegu" => ["map_wjg"],
    "xuedao" => ["map_xdm"],
    "guiyun" => ["map_gyz"],
    "heimuya" => ["map_hmy"],
    "motianya" => ["map_mty"],
    "nanhai" => ["map_nh"],
    "tiezhang" => ["map_tz"],
    "kaifeng" => ["map_kf"],
    "ruzhou" => ["map_rz"],
    "zhongzhou" => ["map_zz"],
    "luoyang" => ["map_ly"],
    "lingxiao" => ["map_lxg"],
    "lanzhou" => ["map_la"],
    "wudujiao" => ["map_wdj", "map_dls"],
    "honghua" => ["map_hhh"],
    "kunming" => ["map_km"],
    "jueqing" => ["map_jqg"]
  }

  @map_trans %{
    "beijing" => %{name: "北京", room: "/d/beijing/majiu"},
    "yangzhou" => %{name: "扬州", room: "/d/city/majiu"},
    "dali" => %{name: "大理", room: "/d/dali/majiu"},
    "foshan" => %{name: "佛山", room: "/d/foshan/majiu"},
    "fuzhou" => %{name: "福州", room: "/d/fuzhou/majiu"},
    "guanwai" => %{name: "关外", room: "/d/guanwai/majiu"},
    "hangzhou" => %{name: "杭州", room: "/d/hangzhou/majiu"},
    "lanzhou" => %{name: "兰州", room: "/d/lanzhou/majiu"},
    "lingzhou" => %{name: "灵州", room: "/d/lingzhou/majiu"},
    "luoyang" => %{name: "洛阳", room: "/d/luoyang/majiu"},
    "yongdeng" => %{name: "永登", room: "/d/huanghe/majiu"},
    "suzhou" => %{name: "苏州", room: "/d/suzhou/majiu"},
    "xiangyang" => %{name: "襄阳", room: "/d/xiangyang/majiu"},
    "yili" => %{name: "伊犁", room: "/d/xiyu/majiu"},
    "chengdu" => %{name: "成都", room: "/d/chengdu/majiu"},
    "emei" => %{name: "峨嵋山", room: "/d/emei/majiu1"},
    "emei2" => %{name: "峨嵋半山", room: "/d/emei/majiu2"},
    "quanzhou" => %{name: "泉州", room: "/d/quanzhou/majiu1"},
    "jiaxing" => %{name: "嘉兴", room: "/d/quanzhou/majiu2"},
    "jingzhou" => %{name: "荆州", room: "/d/jingzhou/majiu"},
    "nanyang" => %{name: "南阳", room: "/d/shaolin/majiu1"},
    "changan" => %{name: "长安", room: "/d/changan/majiu"},
    "wugong" => %{name: "武功镇", room: "/d/quanzhen/majiu"},
    "hengyang" => %{name: "衡阳", room: "/d/hengyang/majiu"},
    "kaifeng" => %{name: "开封", room: "/d/kaifeng/majiu"},
    "kunming" => %{name: "昆明", room: "/d/kunming/majiu"},
    "zhongzhou" => %{name: "中州", room: "/d/zhongzhou/majiu"}
  }

  @connect_info [
    {"beijing", "guanwai", 300},
    {"beijing", "lingzhou", 300},
    {"beijing", "changan", 200},
    {"beijing", "xiangyang", 180},
    {"beijing", "luoyang", 160},
    {"beijing", "nanyang", 150},
    {"beijing", "kaifeng", 160},
    {"beijing", "zhongzhou", 150},
    {"beijing", "yangzhou", 200},
    {"lingzhou", "yili", 250},
    {"lingzhou", "kaifeng", 180},
    {"lingzhou", "lanzhou", 120},
    {"lingzhou", "yongdeng", 100},
    {"lingzhou", "changan", 200},
    {"luoyang", "kaifeng", 140},
    {"luoyang", "changan", 100},
    {"luoyang", "yangzhou", 160},
    {"luoyang", "xiangyang", 100},
    {"luoyang", "zhongzhou", 120},
    {"luoyang", "wugong", 80},
    {"luoyang", "nanyang", 120},
    {"changan", "yili", 250},
    {"changan", "lanzhou", 100},
    {"changan", "wugong", 50},
    {"changan", "xiangyang", 200},
    {"changan", "nanyang", 200},
    {"changan", "kaifeng", 160},
    {"changan", "zhongzhou", 100},
    {"changan", "chengdu", 250},
    {"changan", "jingzhou", 230},
    {"changan", "yangzhou", 260},
    {"yangzhou", "nanyang", 100},
    {"yangzhou", "kaifeng", 120},
    {"yangzhou", "xiangyang", 150},
    {"yangzhou", "hengyang", 250},
    {"yangzhou", "suzhou", 80},
    {"yangzhou", "zhongzhou", 80},
    {"yangzhou", "hangzhou", 120},
    {"yangzhou", "jiaxing", 150},
    {"nanyang", "kaifeng", 50},
    {"nanyang", "zhongzhou", 120},
    {"xiangyang", "chengdu", 200},
    {"xiangyang", "jingzhou", 80},
    {"xiangyang", "dali", 400},
    {"xiangyang", "kunming", 500},
    {"xiangyang", "hengyang", 200},
    {"xiangyang", "zhongzhou", 80},
    {"chengdu", "jingzhou", 140},
    {"chengdu", "kunming", 220},
    {"chengdu", "emei", 150},
    {"chengdu", "dali", 300},
    {"dali", "jingzhou", 180},
    {"dali", "kunming", 150},
    {"emei", "kunming", 120},
    {"emei", "jingzhou", 140},
    {"emei", "emei2", 20},
    {"hengyang", "foshan", 150},
    {"suzhou", "hangzhou", 80},
    {"suzhou", "jiaxing", 120},
    {"suzhou", "quanzhou", 150},
    {"suzhou", "zhongzhou", 80},
    {"hangzhou", "jiaxing", 50},
    {"hangzhou", "quanzhou", 150},
    {"hangzhou", "fuzhou", 140},
    {"lanzhou", "yongdeng", 100},
    {"lanzhou", "yili", 160},
    {"jiaxing", "fuzhou", 130},
    {"jingzhou", "kunming", 140},
    {"fuzhou", "quanzhou", 30},
    {"kaifeng", "yongdeng", 110},
    {"kaifeng", "zhongzhou", 100}
  ]

  @outdoors_by_room Jason.decode!(
                      File.read!(Path.join(__DIR__, "../../../data/map/outdoors_by_room.json"))
                    )
  @no_map_by_room Jason.decode!(
                    File.read!(Path.join(__DIR__, "../../../data/map/no_map_by_room.json"))
                  )

  @default_map_path "data/map"
  @wht ~s({color foreground="white"})
  @hic ~s({color foreground="cyan"})
  @nor "{/color}"

  # ---- MAP_D 基础查询 ----

  def been_known(zone) when is_binary(zone), do: is_binary(Map.get(@map_short, zone))

  def query_map_short(zone) when is_binary(zone), do: Map.get(@map_short, zone) || "不详地点"

  def query_all_map_zone, do: Enum.uniq(@map_short_order)

  def zone_by_short(short) when is_binary(short) do
    Enum.find(query_all_map_zone(), fn zone -> query_map_short(zone) == short end)
  end

  def query_trans_info, do: @map_trans
  def query_trans_info(to) when is_binary(to), do: Map.get(@map_trans, to)
  def query_connect_info, do: @connect_info

  # LPC cmds/usr/recall.c：30 个 outdoors 区域名 → 世界地图 (x, y) 坐标表，
  # default 分支为 random(100)。EX 中暂无 /world/area/world Area 对象，
  # 坐标表先作为数据基础落地；recall 命令查表后优先尝试 area:world:<x>:<y>
  # 房间，找不到则回退至区域起始房间（向后兼容）。
  @recall_coord %{
    "beijing" => {69, 47},
    "changan" => {59, 63},
    "huashan" => {59, 63},
    "chengdu" => {50, 74},
    "qingcheng" => {50, 74},
    "city" => {75, 69},
    "dali" => {44, 86},
    "emei" => {50, 75},
    "foshan" => {64, 95},
    "fuzhou" => {74, 86},
    "gumu" => {58, 68},
    "quanzhen" => {58, 68},
    "guanwai" => {81, 41},
    "hangzhou" => {77, 75},
    "jiaxing" => {77, 75},
    "hengshan" => {64, 84},
    "hengyang" => {64, 84},
    "jingzhou" => {62, 75},
    "kaifeng" => {66, 61},
    "kunlun" => {33, 59},
    "mingjiao" => {33, 59},
    "kunming" => {47, 90},
    "lanzhou" => {49, 60},
    "lingjiu" => {24, 34},
    "xingxiu" => {24, 34},
    "lingzhou" => {53, 53},
    "luoyang" => {66, 62},
    "nanyang" => {64, 67},
    "ruzhou" => {64, 67},
    "quanzhou" => {73, 89},
    "shaolin" => {66, 66},
    "songshan" => {66, 66},
    "suzhou" => {76, 73},
    "taishan" => {71, 58},
    "wudang" => {61, 68},
    "wugong" => {56, 66},
    "xiangyang" => {62, 70},
    "xiyu" => {21, 36},
    "yili" => {19, 38}
  }

  def query_recall_coord(zone) when is_binary(zone), do: Map.get(@recall_coord, zone)

  # ---- MAP_D 房间元数据（EX 转换器只保留了 outdoors 布尔，具体 ID 在 JSON）----

  def room_outdoors(room, opts \\ [])

  def room_outdoors(nil, _opts), do: nil

  def room_outdoors(room, opts) when is_binary(room) do
    lookup = Keyword.get(opts, :outdoors, @outdoors_by_room)
    Map.get(lookup, room)
  end

  def room_outdoors(room, opts) when is_map(room) do
    room_id = room_id(room)

    data = Map.get(room, :data) || Map.get(room, "data") || %{}
    attrs = Map.get(room, :attrs) || Map.get(room, "attrs") || %{}

    explicit =
      Map.get(room, :outdoors) || Map.get(room, "outdoors") ||
        Map.get(data, :outdoors) || Map.get(data, "outdoors") ||
        Map.get(attrs, "outdoors_value")

    cond do
      is_binary(explicit) ->
        explicit

      is_nil(room_id) ->
        nil

      true ->
        case room_outdoors(room_id, opts) do
          value when is_binary(value) ->
            value

          nil ->
            flag = explicit || Map.get(attrs, "outdoors")
            if flag == true, do: zone_from_room_id(room_id), else: nil
        end
    end
  end

  def no_map(room, opts \\ [])

  def no_map(nil, _opts), do: nil

  def no_map(room, opts) when is_map(room) do
    room_id = room_id(room)
    lookup = Keyword.get(opts, :no_map, @no_map_by_room)
    data = Map.get(room, :data) || Map.get(room, "data") || %{}

    explicit =
      Map.get(room, :no_map) || Map.get(room, "no_map") ||
        Map.get(data, :no_map) || Map.get(data, "no_map")

    cond do
      is_binary(explicit) -> explicit
      is_nil(room_id) -> nil
      true -> Map.get(lookup, room_id)
    end
  end

  def no_map(_room, _opts), do: nil

  defp room_id(room) when is_map(room) do
    data = Map.get(room, :data) || Map.get(room, "data") || %{}
    Map.get(room, :id) || Map.get(room, "id") || Map.get(data, :id) || Map.get(data, "id")
  end

  defp zone_from_room_id(room_id) when is_binary(room_id) do
    case String.split(room_id, ":", parts: 2) do
      [zone, _] -> zone
      _ -> nil
    end
  end

  defp room_short(room) when is_map(room) do
    attrs = Map.get(room, :attrs) || Map.get(room, "attrs") || %{}
    data = Map.get(room, :data) || Map.get(room, "data") || %{}

    Map.get(room, :short) || Map.get(room, "short") ||
      Map.get(attrs, "short") || Map.get(data, :name) ||
      Map.get(data, "name") || Map.get(room, :name) || room_id(room)
  end

  defp room_short(_), do: nil

  # ---- 地图正文读取与颜色链 ----

  @doc "去掉 LPC `$XXX$` 颜色宏（对应 simul_efun filter_color/1）"
  def color_filter(text) when is_binary(text), do: Regex.replace(~r/\$[A-Z]+\$/, text, "")

  defp read_map_file(file, opts) do
    path = Keyword.get(opts, :path, @default_map_path)
    full = Path.join(path, file <> ".txt")

    if File.exists?(full) do
      full |> File.read!() |> color_filter()
    else
      "无法读取地图" <> file <> "。\n"
    end
  end

  @doc "MAP_D->query_maps/1：读原始地图并 color_filter，不标记具体地点"
  def query_maps(zone, opts \\ []) do
    case Map.get(Keyword.get(opts, :map_to, @map_to), zone) do
      nil -> "未有详细地图。\n"
      files -> files |> List.wrap() |> Enum.map(&read_map_file(&1, opts)) |> Enum.join()
    end
  end

  @doc "MAP_D->marked_map/1：按当前房间短名标记地图"
  def marked_map(room), do: marked_map(room, [])
  def marked_map(nil, _opts), do: "这里无法获得地图。\n"

  def marked_map(room, opts) do
    outdoors = room_outdoors(room, opts)

    cond do
      not is_binary(outdoors) -> "必须在室外察看所处的具体位置。\n"
      true -> marked_map_by_zone(outdoors, room_short(room), opts)
    end
  end

  defp marked_map_by_zone(zone, name, opts) do
    case Map.get(Keyword.get(opts, :map_to, @map_to), zone) do
      nil ->
        "未有详细地图。\n"

      files when is_binary(files) ->
        [files]
        |> Enum.map(&read_map_file(&1, opts))
        |> Enum.join()
        |> mark_map(name)
        |> finish(:hic)

      files when is_list(files) ->
        {result, ok?} =
          Enum.reduce_while(files, {"", false}, fn file, {_acc, _} ->
            text = read_map_file(file, opts)

            if String.starts_with?(text, "无法读取地图") do
              {:halt, {text, true}}
            else
              marked = mark_map(text, name)

              if String.contains?(marked, "@R"),
                do: {:halt, {marked, true}},
                else: {:cont, {marked, false}}
            end
          end)

        result =
          if ok? do
            result
          else
            [List.first(files)] |> Enum.map(&read_map_file(&1, opts)) |> Enum.join()
          end

        finish(result, :hic)
    end
  end

  defp finish(text, :hic), do: text |> String.replace("@R", @hic) |> String.replace("@N", @nor)
  defp finish(text, :wht), do: text |> String.replace("@R", @wht) |> String.replace("@N", @nor)

  @doc "把标记后的地图正文转换为 map view 的白字配色"
  def to_query_colors(text), do: finish(text, :wht)

  # ---- get_map_line / mark_map 逐字移植 ----

  @doc "取地图行的第 x 个可见位置起的 n 个字符；`@X` 为不占宽控制码，n=-1 取余串"
  def get_map_line(_line, _x, 0), do: ""

  def get_map_line(line, x, n) when is_binary(line) and is_integer(x) and x >= 0 do
    line |> tokenize() |> drop_width(x) |> take_width(n) |> Enum.join()
  end

  defp tokenize(line), do: line |> String.graphemes() |> do_tokenize()

  defp do_tokenize(["@", c | rest]), do: [{:control, "@" <> c} | do_tokenize(rest)]
  defp do_tokenize([g | rest]), do: [{:char, g} | do_tokenize(rest)]
  defp do_tokenize([]), do: []

  defp display_width(grapheme) do
    case String.to_charlist(grapheme) do
      [cp] when cp > 127 -> 2
      _ -> 1
    end
  end

  defp drop_width(tokens, x) when x <= 0, do: tokens
  defp drop_width([], _x), do: []

  defp drop_width([{:control, _} | rest], x), do: drop_width(rest, x)

  defp drop_width([{:char, g} | rest], x) do
    w = display_width(g)
    if w > x, do: [], else: drop_width(rest, x - w)
  end

  defp take_width(_tokens, n) when n == 0, do: []
  defp take_width([], _n), do: []

  defp take_width([{:control, c} | rest], n), do: [c | take_width(rest, n)]

  defp take_width([{:char, g} | rest], n) when n < 0, do: [g | take_width(rest, n)]

  defp take_width([{:char, g} | rest], n) do
    w = display_width(g)
    if n >= w, do: [g | take_width(rest, n - w)], else: [g]
  end

  defp char_at_col(line, col) do
    case Enum.drop_while(drop_width(tokenize(line), col), &match?({:control, _}, &1)) do
      [{:char, g} | _] -> g
      _ -> nil
    end
  end

  defp char_positions(line, char),
    do: line |> tokenize() |> do_char_positions(char, 0, []) |> Enum.reverse()

  defp do_char_positions([], _char, _col, acc), do: acc

  defp do_char_positions([{:control, _} | rest], char, col, acc),
    do: do_char_positions(rest, char, col, acc)

  defp do_char_positions([{:char, g} | rest], char, col, acc) do
    acc = if g == char, do: [col | acc], else: acc
    do_char_positions(rest, char, col + display_width(g), acc)
  end

  @doc "MAP_D->mark_map/2：横向/纵向匹配地名并插入 @R/@N 标记"
  def mark_map(map, name) when is_binary(map) and is_binary(name) do
    name_chars = String.graphemes(name)

    if name_chars == [] do
      map <> "\n"
    else
      lines = String.split(map, "\n")
      first = hd(name_chars)

      lines =
        Enum.with_index(lines)
        |> Enum.reduce(lines, fn {_line, i}, acc ->
          Enum.reduce(char_positions(line_at(acc, i), first), acc, fn x, lines ->
            mark_one(lines, i, x, name_chars)
          end)
        end)

      Enum.join(lines, "\n") <> "\n"
    end
  end

  defp line_at(lines, y), do: Enum.at(lines, y) || ""

  defp mark_one(lines, i, x, name_chars) do
    line = line_at(lines, i)

    if char_at_col(line, x) != hd(name_chars) do
      lines
    else
      first_width = hd(name_chars) |> display_width()
      rs = get_map_line(line, 0, x) <> "@B" <> get_map_line(line, x, first_width)
      match_rest(lines, name_chars, i, x, i, first_width, 1, rs)
    end
  end

  defp match_rest(lines, name, i, x, y, xd, n, rs) do
    if n >= length(name) do
      rs = rs <> "@E" <> get_map_line(line_at(lines, y), x + xd, -1)
      lines |> List.replace_at(y, rs) |> promote_markers(i, y)
    else
      ch = Enum.at(name, n)
      line = line_at(lines, y)

      cond do
        char_at_col(line, x + xd) == ch ->
          match_rest(lines, name, i, x, y, xd + display_width(ch), n + 1, rs <> ch)

        true ->
          rs2 = rs <> "@E" <> get_map_line(line, x + xd, -1)
          y2 = y + 1

          if y2 < length(lines) and char_at_col(line_at(lines, y2), x) == ch do
            lines = List.replace_at(lines, y, rs2)
            rs3 = get_map_line(line_at(lines, y2), 0, x) <> "@B" <> ch
            match_rest(lines, name, i, x, y2, display_width(ch), n + 1, rs3)
          else
            clear_markers(lines, i, y)
          end
      end
    end
  end

  defp promote_markers(lines, from, to) do
    Enum.reduce(from..to, lines, fn y, acc ->
      List.replace_at(
        acc,
        y,
        acc |> Enum.at(y) |> String.replace("@B", "@R") |> String.replace("@E", "@N")
      )
    end)
  end

  defp clear_markers(lines, from, to) do
    Enum.reduce(from..to, lines, fn y, acc ->
      List.replace_at(
        acc,
        y,
        acc |> Enum.at(y) |> String.replace("@B", "") |> String.replace("@E", "")
      )
    end)
  end
end
