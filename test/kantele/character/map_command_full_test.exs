defmodule Kantele.Character.MapCommandFullTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.{Combat, MapCommand, PlayerMeta, Stats, Vitals}
  alias Kantele.World.MapData

  defp player(opts) do
    vitals = %Vitals{
      jing: Keyword.get(opts, :jing, 2000),
      jingli: Keyword.get(opts, :jingli, 2000),
      neili: Keyword.get(opts, :neili, 9000),
      max_neili: Keyword.get(opts, :max_neili, 10000),
      max_jingli: Keyword.get(opts, :max_jingli, 2000),
      qi: Keyword.get(opts, :qi, 5000),
      max_qi: Keyword.get(opts, :max_qi, 5000)
    }

    stats = %Stats{
      str: 20,
      dex: 20,
      con: 20,
      int: 20,
      skills: Keyword.get(opts, :skills, %{}),
      combat_exp: Keyword.get(opts, :combat_exp, 0),
      score: Keyword.get(opts, :score, 0),
      weiwang: 0
    }

    combat =
      if Keyword.get(opts, :busy, false),
        do: Combat.start_busy(Combat.new(), 2),
        else: Combat.new()

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "city:beimen"),
      attributes: Keyword.get(opts, :attributes, %{}),
      inventory: [],
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: combat,
        env: Keyword.get(opts, :env, %{})
      }
    }
  end

  defp conn(player, opts \\ []) do
    private =
      Enum.reduce(opts, build_conn(player).private, fn {key, value}, acc ->
        Map.put(acc, key, value)
      end)

    %Kalevala.Character.Conn{build_conn(player) | private: private}
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
    |> String.replace(~r/\e\[[0-9;]*m/, "")
    |> String.replace(~r/\{color[^}]*\}/, "")
    |> String.replace("{/color}", "")
  end

  defp updated(conn), do: conn.private.update_character || conn.character

  defp base_env(extra \\ %{}), do: Map.merge(%{out_family: 1, map: %{}}, extra)

  defp city_room(extra \\ %{}),
    do: Map.merge(%{id: "city:beimen", attrs: %{"short" => "北门"}, data: %{name: "北门"}}, extra)

  defp city_opts(parent \\ self()) do
    [
      map_room: city_room(),
      map_outdoors: %{"city:beimen" => "city"},
      map_rng: fn _n -> 0 end,
      map_broadcast: fn _text, _except -> send(parent, {:map_broadcast, :done}) end
    ]
  end

  describe "map here" do
    test "户外成功绘制：校验、扣精、标记、奖励、busy、广播" do
      parent = self()
      p = player(skills: %{"drawing" => 30}, env: base_env())
      c = conn(p, city_opts(parent))

      result = MapCommand.run(c, %{"arg" => "here"})
      text = output_text(result)

      assert text =~ "你精心的绘制了北门附近的地形。"
      assert text =~ "你获得了二十点经验"
      assert text =~ "十点潜能"
      refute text =~ "江湖阅历"

      assert_receive {:map_broadcast, :done}
      character = updated(result)
      assert get_in(character.meta.env, [:map, "city"]) == ["北门"]
      assert character.meta.vitals.jing == 1980
      assert character.meta.stats.combat_exp == 20
      assert character.meta.stats.score == 0
      assert Combat.busy?(character.meta.combat)
    end

    test "drawing < 30 仍先扣精且不落地图" do
      p = player(skills: %{"drawing" => 29}, env: base_env())
      c = conn(p, city_opts())

      result = MapCommand.run(c, %{"arg" => "here"})
      text = output_text(result)

      assert text =~ "你在纸上涂抹了一会儿，连自己都看不出是什么东西。"
      assert updated(result).meta.vitals.jing == 1980
      assert updated(result).meta.env[:map] == %{}
    end

    test "未出门 / 室内 / 无地图 / 已绘制 / jing 不足按顺序拒绝" do
      indoor = conn(player(env: base_env(%{out_family: nil})), city_opts())
      assert output_text(MapCommand.run(indoor, %{"arg" => "here"})) =~ "你现在还没有从师傅那里领到地图册。"

      c =
        conn(
          player(env: base_env()),
          city_opts()
          |> Keyword.put(:map_room, %{id: "city:hall"})
          |> Keyword.put(:map_outdoors, %{})
        )

      assert output_text(MapCommand.run(c, %{"arg" => "here"})) =~ "只有在户外才有必要绘制地图。"

      c = conn(player(env: base_env(%{map: %{"city" => ["北门"]}})), city_opts())
      assert output_text(MapCommand.run(c, %{"arg" => "here"})) =~ "你已经绘制过这附近的地图了"

      c = conn(player(jing: 49, skills: %{"drawing" => 30}, env: base_env()), city_opts())
      assert output_text(MapCommand.run(c, %{"arg" => "here"})) =~ "你的精神不佳"
    end

    test "no_map 房间原样输出拒绝文案" do
      msg = "这里的地形令人困惑，你无从下手绘制地图。\n"

      opts =
        city_opts()
        |> Keyword.put(:map_room, city_room(%{id: "xiyu:shamo"}))
        |> Keyword.put(:map_outdoors, %{"xiyu:shamo" => "xiyu"})
        |> Keyword.put(:map_no_map, %{"xiyu:shamo" => msg})

      c = conn(player(env: base_env()), opts)
      assert output_text(MapCommand.run(c, %{"arg" => "here"})) == msg
    end

    test "未知道具区域与虚拟房间拒绝" do
      opts = city_opts() |> Keyword.put(:map_outdoors, %{"city:beimen" => "__unknown__"})
      c = conn(player(env: base_env()), opts)
      assert output_text(MapCommand.run(c, %{"arg" => "here"})) == "你觉得这里没什么好画的。\n"

      opts = city_opts() |> Keyword.put(:map_room, city_room(%{virtual: true}))
      c = conn(player(env: base_env()), opts)
      assert output_text(MapCommand.run(c, %{"arg" => "here"})) == "这里是一处神秘的地方，你无法判断它的方位。\n"
    end

    test "map_all 与 busy 拒绝" do
      c = conn(player(env: base_env(%{map_all: 1})), city_opts())
      assert output_text(MapCommand.run(c, %{"arg" => "here"})) =~ "你已经获得了地图全集"

      c = conn(player(busy: true, env: base_env()), city_opts())
      assert output_text(MapCommand.run(c, %{"arg" => "here"})) =~ "你现在正忙，没有时间绘制地图。"
    end

    test "wizard 不 busy" do
      p = player(skills: %{"drawing" => 30}, env: base_env(), attributes: %{"wiz_level" => 1})
      result = MapCommand.run(conn(p, city_opts()), %{"arg" => "here"})
      refute Combat.busy?(updated(result).meta.combat)
    end
  end

  describe "map 查看分支" do
    test "map rumor 列出传闻主题" do
      env = base_env(%{rumor: %{"峨嵋佛光" => "x", "钱塘江潮信" => "y"}})
      result = MapCommand.run(conn(player(env: env)), %{"arg" => "rumor"})
      assert output_text(result) =~ "你目前记载了有关峨嵋佛光、钱塘江潮信的传闻。"
    end

    test "map rumor 无记录" do
      result = MapCommand.run(conn(player(env: base_env())), %{"arg" => "rumor"})
      assert output_text(result) == "你现在并没有记录任何传闻趣事。\n"
    end

    test "map list 未出门与无地图提示" do
      c = conn(player(env: %{out_family: nil, map: %{}}))
      assert output_text(MapCommand.run(c, %{"arg" => "list"})) == "你还没有出门历练，开始绘制地图呢。\n"

      c = conn(player(env: base_env(%{map: %{}})))
      assert output_text(MapCommand.run(c, %{"arg" => "list"})) == "你还没有绘制任何一个地方的地图。\n"
    end

    test "map list 输出地区与地点明细" do
      env = base_env(%{map: %{"city" => ["北门", "南门"]}})
      result = MapCommand.run(conn(player(env: env)), %{"arg" => "list"})
      assert output_text(result) =~ "目前你已经绘制了以下这些地点的地图："
      assert output_text(result) =~ "扬州(city)"
      assert output_text(result) =~ "北门|南门"
    end

    test "map all 输出地区清单" do
      env = base_env(%{map: %{"city" => ["北门"]}})
      result = MapCommand.run(conn(player(env: env)), %{"arg" => "all"})
      assert output_text(result) =~ "目前你已经绘制了以下这些地区的地图："
      assert output_text(result) =~ "扬州(city)"
    end

    test "map <中文地名> 输出标记后的区域地图" do
      env = base_env(%{map: %{"city" => ["北门"]}})
      result = MapCommand.run(conn(player(env: env)), %{"arg" => "扬州"})
      assert output_text(result) =~ "扬州的地图信息："
      assert output_text(result) =~ "北门"
    end

    test "map view 使用当前房间 outdoors 标记地图" do
      env = base_env(%{map: %{"city" => ["北门"]}})
      result = MapCommand.run(conn(player(env: env), city_opts()), %{"arg" => "view"})
      assert output_text(result) =~ "北门"
    end

    test "未知参数按 LPC 提示，不再回落区域小地图" do
      result = MapCommand.run(conn(player(env: base_env())), %{"arg" => "未知景观"})
      assert output_text(result) == "你的地图册中并没有有关 未知景观 的信息啊！\n"
      refute Enum.any?(result.events, &(&1.topic == "zone-map/look"))
    end

    test "map <珍闻> 保留 EVENT_D 记载查询" do
      env = base_env(%{rumor: %{"峨嵋佛光" => "佛光详情\n"}})
      result = MapCommand.run(conn(player(env: env)), %{"arg" => "峨嵋佛光"})
      assert output_text(result) =~ "你翻到地图册的后面，仔细阅读有关『峨嵋佛光』的记载。"
      assert output_text(result) =~ "佛光详情"
    end
  end

  test "MAP_D 地图资源完整可见" do
    assert MapData.been_known("jueqing")
    assert MapData.query_map_short("hengyang") == "衡山"
    assert File.exists?("data/map/map_yz.txt")
    assert File.exists?("data/map/no_map_by_room.json")
  end
end
