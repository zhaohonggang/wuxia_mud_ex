defmodule Kantele.World.QuarrysDataTest do
  @moduledoc """
  数据回归守卫：LPC `set("quarrys", ([...]))` 与 `/clone/beast/*.c` 蛇类模板。

  ## 为什么需要它

  这两块数据此前在 UCL 迁移里整组丢失（`tmp/lost_key_triage.json` 记录了 14 个
  房间的 `quarrys`；`clone/beast/*` 的 11 个模板从未落盘），导致
  `wushe-qu`「舞蛇曲」的生产路径永远走 LPC 的失败分支。回填后本测试锁住：

  1. 14 个房间的 `state.quarrys` 权重表与 LPC 逐字一致；
  2. `clone_lib.ucl` 的 11 个蛇类模板都在、都带 `is_snake` 标记与 `power`。

  数据一旦被误删/改权重，这里立刻红，不用等集成测试。
  """

  use ExUnit.Case, async: true

  alias Kantele.World.Loader
  alias Kantele.World.Zone

  # LPC 源 → 期望权重表（逐字抄自 `set("quarrys", ([...]))`）
  @expected %{
    {"baituo.ucl", :cao1} => %{
      "caihuashe" => 100_000,
      "dushe" => 50_000,
      "jinshe" => 40_000,
      "qingshe" => 40_000,
      "yanjingshe" => 5_000,
      "mangshe" => 3_000
    },
    {"baituo.ucl", :cao2} => %{
      "caihuashe" => 100_000,
      "dushe" => 50_000,
      "jinshe" => 40_000,
      "qingshe" => 40_000,
      "yanjingshe" => 5_000,
      "mangshe" => 3_000
    },
    {"baituo.ucl", :caoping} => %{
      "caihuashe" => 100_000,
      "dushe" => 20_000,
      "jinshe" => 20_000,
      "qingshe" => 20_000
    },
    {"baituo.ucl", :shulin} => %{
      "tu" => 100_000,
      "ji" => 80_000,
      "pao" => 50_000,
      "caihuashe" => 50_000,
      "dushe" => 20_000,
      "hu" => 5_000,
      "bao" => 2_000,
      "laohu" => 2_000
    },
    {"baituo.ucl", :shulin1} => %{
      "tu" => 100_000,
      "ji" => 80_000,
      "pao" => 50_000,
      "caihuashe" => 50_000,
      "dushe" => 20_000,
      "hu" => 5_000,
      "bao" => 2_000,
      "laohu" => 2_000
    },
    {"baituo.ucl", :zhulin} => %{
      "caihuashe" => 100_000,
      "dushe" => 50_000,
      "jinshe" => 40_000,
      "qingshe" => 40_000,
      "yanjingshe" => 5_000,
      "mangshe" => 3_000
    },
    {"city.ucl", :jiaowai1} => %{
      "caihuashe" => 100_000,
      "dushe" => 50_000,
      "lang" => 20_000
    },
    {"hengyang.ucl", :shulin1} => %{
      "tu" => 100_000,
      "ji" => 80_000,
      "jizi" => 50_000,
      "dushe" => 20_000,
      "hu" => 5_000
    },
    {"huanghe.ucl", :shulin2} => %{
      "tu" => 100_000,
      "ji" => 80_000,
      "pao" => 50_000,
      "caihuashe" => 50_000,
      "dushe" => 20_000,
      "hu" => 5_000,
      "bao" => 2_000,
      "laohu" => 2_000
    },
    {"huanghe.ucl", :shulin4} => %{
      "tu" => 100_000,
      "ji" => 80_000,
      "pao" => 50_000,
      "caihuashe" => 50_000,
      "dushe" => 20_000,
      "hu" => 5_000,
      "bao" => 2_000,
      "laohu" => 2_000
    },
    {"shenfeng.ucl", :huijiang1} => %{
      "gou" => 100_000,
      "lang" => 80_000,
      "lang2" => 50_000
    },
    {"shenfeng.ucl", :huijiang2} => %{
      "yang" => 100_000,
      "gou" => 100_000,
      "lang" => 80_000,
      "lang2" => 50_000
    },
    {"shenfeng.ucl", :huijiang5} => %{
      "yang" => 50_000,
      "lang" => 30_000,
      "ying" => 10_000
    },
    {"shenfeng.ucl", :xiaojing1} => %{
      "lang2" => 200_000,
      "lang" => 100_000
    }
  }

  # LPC `/clone/beast/*.c` 的 11 个模板 → {中文名, power, snake_poison/level}
  # caihuashe / mangshe 无 set("snake_poison")，等级取 snake.c setup() 缺省 30。
  @beasts %{
    "caihuashe" => {"菜花蛇", 8, 30},
    "dushe" => {"毒蛇", 12, 80},
    "fushe" => {"腹蛇", 22, 120},
    "jinshe" => {"金环蛇", 10, 40},
    "jinshewang" => {"金蛇", 200, 300},
    "mangshe" => {"蟒蛇", 45, 30},
    "qingshe" => {"竹叶青蛇", 10, 45},
    "wangshe" => {"眼镜王蛇", 35, 200},
    "wubushe" => {"五步蛇", 20, 50},
    "xuanmang" => {"玄冰赤蟒", 300, 300},
    "yanjingshe" => {"眼镜蛇", 28, 150}
  }

  defp parsed(file), do: "data/world/#{file}" |> File.read!() |> Elias.parse()

  defp zone(id), do: %Zone{id: id, name: id}

  describe "14 个房间的 state.quarrys" do
    test "权重表与 LPC 逐字一致" do
      for {{file, key}, expected} <- @expected do
        data = parsed(file)
        room_data = Map.fetch!(data.rooms, key)

        {_key, room} = Loader.parse_room(zone(Path.rootname(file)), key, room_data, data)

        assert room.state["quarrys"] == expected,
               "#{file} #{key} 的 quarrys 与 LPC 不一致：#{inspect(room.state["quarrys"])}"
      end
    end
  end

  describe "clone_lib 的 11 个蛇类模板" do
    test "全部存在，带 is_snake 标记 / power / snake_poison 等级" do
      data = parsed("clone_lib.ucl")

      for {key, {name, power, poison_level}} <- @beasts do
        character_data = Map.fetch!(data.characters, String.to_atom(key))

        {_key, character} =
          Loader.parse_character(zone("clone_lib"), String.to_atom(key), character_data, %{})

        assert character.id == "clone_lib:#{key}"
        assert character.name == name
        assert character.meta.power == power
        assert character.meta.env["is_snake"] == 1
        assert character.meta.env["snake_poison/level"] == poison_level
      end
    end

    test "模板区不写 room_characters —— 不会被世界启动流程实例化" do
      data = parsed("clone_lib.ucl")

      refute Map.get(data, :room_characters, [])
             |> Enum.any?(fn {_k, rc} ->
               Enum.any?(rc.characters, fn ref -> ref.id =~ "characters.dushe" end)
             end)
    end
  end
end
