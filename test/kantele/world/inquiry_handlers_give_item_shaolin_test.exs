defmodule Kantele.World.InquiryHandlers.GiveItemShaolinTest do
  @moduledoc """
  `Kantele.World.InquiryHandlers.GiveItem` 的 #1045 少林门控：
  道象 bonze_drug 条件 / 清乐 guilty 戒律 / min_int 资质 / generation_skill 辈分动态门槛。

  测试 `run/3` 通过 `gate_denial/3` 校验新增配置键。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.GiveItem
  alias Kantele.World.Items
  alias Kantele.World.Loader

  setup_all do
    world = Loader.load()

    case Items.start_link(name: Items) do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> :ok
    end

    for id <- ["shaolin:allow_letter", "shaolin:damo_ling", "shaolin:jinchuang_yao"] do
      item = Enum.find(world.items, &(&1.id == id)) || raise "#{id} not found"
      Items.put(id, item)
    end

    npc = Enum.find(world.characters, &(&1.name == "道果禅师")) || raise("道果 not found")
    qing_le = Enum.find(world.characters, &(&1.name == "清乐比丘")) || raise("清乐 not found")
    dao_xiang = Enum.find(world.characters, &(&1.name == "道象禅师")) || raise("道象 not found")

    %{
      world: world,
      daoguo: npc.meta.inquiries,
      qing_le: qing_le.meta.inquiries,
      dao_xiang: dao_xiang.meta.inquiries
    }
  end

  defp conn(opts \\ []) do
    family = Keyword.get(opts, :family, %{name: "少林派", generation: 35})
    guilty = Keyword.get(opts, :guilty, 0)
    temp = Keyword.get(opts, :temp, %{})
    conditions = Keyword.get(opts, :conditions, %{})

    meta = %PlayerMeta{
      vitals: %Vitals{qi: 100},
      stats: %Stats{combat_exp: 2_000_000, shen: 0, skills: %{}},
      family: family,
      guilty: guilty,
      temp: temp
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "shaolin:qingjing",
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{"conditions" => conditions}
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %Kalevala.Character.Conn.Text{data: data} -> data
      %Kalevala.Character.Conn.EventText{text: %Kalevala.Character.Conn.Text{data: data}} -> data
      _ -> ""
    end)
    |> Enum.join()
  end

  defp channel_texts(conn) do
    (conn.private.channel_changes || [])
    |> Enum.map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  defp base_config do
    %{
      "kind" => "give_item",
      "item" => "shaolin:jinchuang_yao",
      "match" => "jinchuang_yao",
      "unique" => true,
      "family" => "少林派",
      "vision_name" => "道象",
      "count" => "jin_count"
    }
  end

  defp base_data do
    %{
      asker_id: "player:test",
      npc_id: "shaolin:dao_xiang2",
      npc_name: "道象",
      npc_room_id: "shaolin:qingjing"
    }
  end

  describe "bonze_drug 门控（道象 金创药）" do
    test "条件 bonze_drug > 0：返回 bonze_drug_deny 文案" do
      conn0 = conn(conditions: %{"bonze_drug" => 5})
      config = Map.put(base_config(), "bonze_drug", true)
      config = Map.put(config, "bonze_drug_deny", "你刚服过金创药，药力尚未耗尽，暂时不必再服。")
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      assert output_text(result) =~ "你刚服过金创药"
    end

    test "条件 bonze_drug = 0：不拒绝，继续门控" do
      conn0 = conn(conditions: %{"bonze_drug" => 0})
      config = Map.put(base_config(), "bonze_drug", true)
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      # bonze_drug=0 不拒，物品未注册不发放，也不应返回 bonze_drug_deny
      refute output_text(result) =~ "药力尚未耗尽"
    end

    test "未配置 bonze_drug：不校验条件门控" do
      conn0 = conn(conditions: %{"bonze_drug" => 5})
      # 无 bonze_drug 键
      config = base_config()
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      refute output_text(result) =~ "药力尚未耗尽"
    end
  end

  describe "guilty 门控（清乐 手谕）" do
    test "meta.guilty > 0：返回 guilty_deny 文案" do
      conn0 = conn(guilty: 2)
      config = Map.put(base_config(), "item", "shaolin:allow_letter")
      config = Map.put(config, "guilty_deny", "你累犯数戒，身带重罪，我如何能给你这手谕！")
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      assert output_text(result) =~ "累犯数戒"
    end

    test "meta.guilty = 0：不拒绝，继续门控" do
      conn0 = conn(guilty: 0)
      config = Map.put(base_config(), "item", "shaolin:allow_letter")
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      refute output_text(result) =~ "累犯数戒"
    end
  end

  describe "min_int 门控（清乐 手谕）" do
    test "Stats.int < min_int：返回 min_int_deny 文案" do
      conn0 = conn()
      config = Map.put(base_config(), "item", "shaolin:allow_letter")
      config = Map.put(config, "min_int", 30)
      config = Map.put(config, "min_int_deny", "资质不够，不能进入藏经楼。")
      # 覆盖 stats，使 int < 30
      character = %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "shaolin:qingjing",
        meta: %PlayerMeta{
          vitals: %Vitals{qi: 100},
          stats: %Stats{combat_exp: 2_000_000, shen: 0, int: 10, skills: %{}},
          family: %{name: "少林派", generation: 35},
          guilty: 0,
          temp: %{}
        }
      }

      conn0 = %{
        conn0
        | character: character,
          private: %Conn.Private{channel_changes: []},
          output: [],
          session: %{}
      }

      data = base_data()

      result = GiveItem.run(conn0, config, data)

      assert output_text(result) =~ "资质不够"
    end

    test "Stats.int >= min_int：不拒绝，继续门控" do
      conn0 = conn()

      character = %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "shaolin:qingjing",
        meta: %PlayerMeta{
          vitals: %Vitals{qi: 100},
          stats: %Stats{combat_exp: 2_000_000, shen: 0, int: 35, skills: %{}},
          family: %{name: "少林派", generation: 35},
          guilty: 0,
          temp: %{}
        }
      }

      conn0 = %{
        conn0
        | character: character,
          private: %Conn.Private{channel_changes: []},
          output: [],
          session: %{}
      }

      config = Map.put(base_config(), "item", "shaolin:allow_letter")
      config = Map.put(config, "min_int", 30)
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      refute output_text(result) =~ "资质不够"
    end
  end

  describe "generation_skill 门控（清乐 达摩令）" do
    test "辈分动态阈值未达标：返回 generation_skill_deny 文案" do
      # generation=35 → threshold=(41-35)*20+30 = 150
      # skill level 100 < 150 → 拒
      conn0 = conn(family: %{name: "少林派", generation: 35})
      config = Map.put(base_config(), "item", "shaolin:damo_ling")

      config =
        Map.put(config, "generation_skill_levels", %{
          "buddhism" => 0,
          "dodge" => 0,
          "shaolin_shenfa" => 0,
          "force" => 0,
          "parry" => 0
        })

      config = Map.put(config, "generation_skill_deny", "你{skill}的功力不够，不能领取达摩令。")
      # 覆盖 stats，使 skills 全为 0
      character = %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "shaolin:qingjing",
        meta: %PlayerMeta{
          vitals: %Vitals{qi: 100},
          stats: %Stats{
            combat_exp: 2_000_000,
            shen: 0,
            int: 35,
            skills: %{
              "buddhism" => 100,
              "dodge" => 100,
              "shaolin_shenfa" => 100,
              "force" => 100,
              "parry" => 100
            }
          },
          family: %{name: "少林派", generation: 35},
          guilty: 0,
          temp: %{}
        }
      }

      conn0 = %{
        conn0
        | character: character,
          private: %Conn.Private{channel_changes: []},
          output: [],
          session: %{}
      }

      data = base_data()

      result = GiveItem.run(conn0, config, data)

      assert output_text(result) =~ "功力不够"
      assert output_text(result) =~ "达摩令"
    end

    test "辈分动态阈值已达标：不拒绝，继续门控" do
      # generation=35 → threshold=150
      # skill level 200 >= 150 → 通过
      conn0 = conn(family: %{name: "少林派", generation: 35})
      config = Map.put(base_config(), "item", "shaolin:damo_ling")

      config =
        Map.put(config, "generation_skill_levels", %{
          "buddhism" => 0,
          "dodge" => 0,
          "shaolin_shenfa" => 0,
          "force" => 0,
          "parry" => 0
        })

      character = %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "shaolin:qingjing",
        meta: %PlayerMeta{
          vitals: %Vitals{qi: 100},
          stats: %Stats{
            combat_exp: 2_000_000,
            shen: 0,
            int: 35,
            skills: %{
              "buddhism" => 200,
              "dodge" => 200,
              "shaolin_shenfa" => 200,
              "force" => 200,
              "parry" => 200
            }
          },
          family: %{name: "少林派", generation: 35},
          guilty: 0,
          temp: %{}
        }
      }

      conn0 = %{
        conn0
        | character: character,
          private: %Conn.Private{channel_changes: []},
          output: [],
          session: %{}
      }

      data = base_data()

      result = GiveItem.run(conn0, config, data)

      refute output_text(result) =~ "功力不够"
    end

    test "未配置 generation_skill_levels：不校验辈分门控" do
      conn0 = conn(family: %{name: "少林派", generation: 1})
      # 无 generation_skill_levels
      config = base_config()
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      refute output_text(result) =~ "功力不够"
    end
  end

  describe "#1045 UCL 数据保真" do
    test "道果三个问询都配置真实 follow 所需字段", ctx do
      for key <- ["修木人", "修理", "木人"] do
        inquiry = Map.get(ctx.daoguo, key) || raise("#{key} inquiry not found")

        assert inquiry["kind"] == "npc_reply"
        assert inquiry["family"] == "少林派"
        assert inquiry["family_deny"] == "与本派素无来往，不知此话从何谈起？"
        assert inquiry["vision_name"] == "道果禅师"
        assert inquiry["npc_say"] == "木人打坏了是吧？ 好吧，我跟你去看看。"
        assert inquiry["reply"] == "我们走罢！{nl}"
      end
    end

    test "清乐手谕五技 100 + 佛法 150 二次门，达摩令无 guilty/min_int 且按 check_skill 顺序渲染", ctx do
      letter = Map.get(ctx.qing_le, "手谕") || raise("手谕 inquiry not found")
      damo = Map.get(ctx.qing_le, "达摩令") || raise("达摩令 inquiry not found")

      assert letter["min_skill_levels"] == %{
               "buddhism" => 100,
               "dodge" => 100,
               "shaolin_shenfa" => 100,
               "force" => 100,
               "parry" => 100
             }

      assert letter["min_skill_levels_secondary"] == %{buddhism: 150}
      assert letter["min_skill_deny_secondary"] == "{respect}想学习上乘武功，先要以高深佛法化解它们的戾气，否则后悔无及。"
      assert letter["give_vision"] == "$N获得一封手谕。{nl}"
      assert letter["vision_actor"] == "player"

      refute Map.has_key?(damo, "guilty_deny")
      refute Map.has_key?(damo, "min_int")

      assert damo["generation_skill_order"] == [
               "buddhism",
               "dodge",
               "shaolin_shenfa",
               "force",
               "parry"
             ]

      assert damo["generation_skill_names"] == %{
               buddhism: "禅宗心法",
               dodge: "基本轻功",
               shaolin_shenfa: "少林身法",
               force: "基本内功",
               parry: "基本招架"
             }

      assert damo["generation_skill_deny"] == "{respect}你{skill}的功力不够，不能领取达摩令。"
    end

    test "道象金创药逐字 bonze_drug 拒绝 + 玩家视角获得广播", ctx do
      drug = Map.get(ctx.dao_xiang, "金创药") || raise("金创药 inquiry not found")

      assert drug["bonze_drug"] in [true, "true"]

      assert drug["bonze_drug_deny"] ==
               "{respect}你是不是刚吃过药，怎麽又来要了？ 灵药多吃有害无宜，过段时间再来吧。"

      assert drug["give_vision"] == "$N获得一包金创药。{nl}"
      assert drug["vision_actor"] == "player"
    end
  end

  describe "#1045 引擎门控与广播" do
    test "min_skill_levels_secondary：五技 100 达标但佛法 120 时走二次门拒绝" do
      config = Map.put(base_config(), "item", "shaolin:allow_letter")
      config = Map.put(config, "min_skill_levels", %{"buddhism" => 100, "dodge" => 100})
      config = Map.put(config, "min_skill_deny", "{respect}功力不够，不够资格领取手谕。")
      config = Map.put(config, "min_skill_levels_secondary", %{"buddhism" => 150})

      config =
        Map.put(
          config,
          "min_skill_deny_secondary",
          "{respect}想学习上乘武功，先要以高深佛法化解它们的戾气，否则后悔无及。"
        )

      conn0 = conn()

      character = %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "shaolin:qingjing",
        meta: %PlayerMeta{
          vitals: %Vitals{qi: 100},
          stats: %Stats{
            combat_exp: 2_000_000,
            shen: 0,
            skills: %{"buddhism" => 120, "dodge" => 150}
          },
          family: %{name: "少林派", generation: 35},
          guilty: 0,
          temp: %{}
        }
      }

      conn0 = %{
        conn0
        | character: character,
          private: %Conn.Private{channel_changes: []},
          output: [],
          session: %{}
      }

      result = GiveItem.run(conn0, config, base_data())

      assert output_text(result) =~ "想学习上乘武功，先要以高深佛法化解它们的戾气"
      refute output_text(result) =~ "功力不够，不够资格领取手谕。"
    end

    test "generation_skill_deny 的 {skill} 按 LPC to_chinese 映射渲染" do
      config = Map.put(base_config(), "item", "shaolin:damo_ling")
      config = Map.put(config, "generation_skill_levels", %{"buddhism" => 0, "dodge" => 0})
      config = Map.put(config, "generation_skill_order", ["buddhism", "dodge"])

      config =
        Map.put(config, "generation_skill_names", %{"buddhism" => "禅宗心法", "dodge" => "基本轻功"})

      config = Map.put(config, "generation_skill_deny", "{respect}你{skill}的功力不够，不能领取达摩令。")

      conn0 = conn()

      character = %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "shaolin:qingjing",
        meta: %PlayerMeta{
          vitals: %Vitals{qi: 100},
          stats: %Stats{
            combat_exp: 2_000_000,
            shen: 0,
            skills: %{"buddhism" => 100, "dodge" => 200}
          },
          family: %{name: "少林派", generation: 35},
          guilty: 0,
          temp: %{}
        }
      }

      conn0 = %{
        conn0
        | character: character,
          private: %Conn.Private{channel_changes: []},
          output: [],
          session: %{}
      }

      result = GiveItem.run(conn0, config, base_data())

      assert output_text(result) =~ "你禅宗心法的功力不够，不能领取达摩令。"
    end

    test "vision_actor = player 时 give_vision 的 $N 留给 VisionView 渲染" do
      config = Map.put(base_config(), "item", "shaolin:jinchuang_yao")
      config = Map.put(config, "count", nil)
      config = Map.put(config, "give_vision", "$N获得一包金创药。{nl}")
      config = Map.put(config, "vision_actor", "player")

      result = GiveItem.run(conn(), config, base_data())

      assert channel_texts(result) =~ "{npc}获得一包金创药。"
      refute channel_texts(result) =~ "道象获得一包金创药。"
      assert channel_texts(result) =~ "{npc}获得一包金创药。\n"
      refute channel_texts(result) =~ "{nl}"
    end
  end
end
