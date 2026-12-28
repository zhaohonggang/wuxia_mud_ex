defmodule Kantele.World.WuduCommentsTest.FakeRoom do
  @moduledoc "房间 state / NPC 最小替身（room_id → `:global` 进程名）。"
  use GenServer

  def start_link({room_id, state, characters}) do
    GenServer.start_link(__MODULE__, {room_id, state, characters},
      name: {:global, {Kalevala.World.Room, room_id}}
    )
  end

  @impl true
  def init({room_id, state, characters}) do
    {:ok,
     %{
       data: %Kantele.World.Room{id: room_id, state: state},
       private: %{characters: characters, item_instances: []}
     }}
  end

  def set_characters(room_id, characters) do
    :sys.replace_state({:global, {Kalevala.World.Room, room_id}}, fn state ->
      put_in(state, [:private, :characters], characters)
    end)
  end
end

defmodule Kantele.World.WuduCommentsTest do
  @moduledoc """
  #65 五毒教 `wudu.comments.txt` 迁移回归测试。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kalevala.Event
  alias Kantele.Character.{Combat, PlayerMeta, Stats, Vitals}
  alias Kantele.Item.Effect.WuduPoison
  alias Kantele.World.{ItemActionHandlers, Room, RoomActionHandlers}
  alias Kantele.World.RoomActions.VisionMove
  alias Kantele.World.ItemActions.WuduQianzhumiji
  alias Kantele.World.RoomActions.Wudu.{Common, Dongxue, Vetoes, Zhulou2Seed}
  alias Kantele.World.RoomActions.Wudu.Huating3.Think, as: HuatingThink
  alias Kantele.World.RoomActions.Wudu.Huxue2.Search, as: HuxueSearch
  alias Kantele.World.RoomActions.Wudu.Liandu.Lianzhi
  alias Kantele.World.RoomActions.Wudu.Mishi.Think, as: MishiThink
  alias Kantele.World.WuduCommentsTest.FakeRoom

  @room_callbacks Kalevala.World.Room.Callbacks.Kantele.World.Room

  @rooms ~w(
    wudu:baidu1 wudu:chufang wudu:damen wudu:dongxue wudu:huxue2
    wudu:huating3 wudu:liandu wudu:mishi wudu:nanyuan wudu:qiandu1
    wudu:taohua wudu:wandu1 wudu:wandu3
  )

  setup do
    for id <- @rooms do
      start_supervised!({FakeRoom, {id, %{}, []}}, id: String.to_atom("room_" <> id))
    end

    for {id, name, meta} <- [
          {"wudu:baozi", "包子", %{aliases: ["baozi", "bao zi"]}},
          {"wudu:hulu", "葫芦", %{aliases: ["hulu", "hu lu"]}},
          {"wudu:xingjun_san", "诸葛行军散", %{aliases: ["xingjun san"]}},
          {"wudu:tongpai", "铜牌", %{aliases: ["tong pai", "tongpai"]}},
          {"wudu:fire", "火折", %{aliases: ["fire", "huo zhe"]}},
          {"wudu:huo_ba", "火把", %{aliases: ["huo ba", "huoba"]}},
          {"wudu:du_nang", "毒囊", %{aliases: ["du nang", "dunang"]}},
          {"wudu:shexin_zi", "蛇心子", %{aliases: ["shexin zi"]}},
          {"wudu:qianri_zui", "千年醉", %{aliases: ["qianri zui"]}},
          {"wudu:fugu_cao", "腐骨草", %{aliases: ["fugu cao"]}},
          {"wudu:chuanxin_lian", "穿心莲", %{aliases: ["chuanxin lian"]}},
          {"wudu:duanchang_cao", "断肠草", %{aliases: ["duanchang cao"]}},
          {"wudu:heding_hong", "鹤顶红", %{aliases: ["heding hong"]}},
          {"wudu:duanchang_san", "断肠散", %{aliases: ["duanchang san"]}},
          {"wudu:furou_gao", "腐肉膏", %{aliases: ["furou gao"]}},
          {"wudu:chixie_fen", "赤蝎粉", %{aliases: ["chixie fen"]}},
          {"wudu:kongque_dan", "孔雀胆", %{aliases: ["kongque dan"]}},
          {"wudu:jinshe_duye", "金蛇毒液", %{aliases: ["jinshe duye"]}},
          {"wudu:qianzhumiji", "千蛛万毒手秘笈", %{aliases: ["qian zhu wan du shou mi ji"]}},
          {"wudu:chuanxin", "穿心莲", %{aliases: ["chuanxin lian"]}},
          {"wudu:jiedudan", "凝冰丹", %{aliases: ["ningbing dan"]}}
        ] do
      Kantele.World.Items.put(id, %Kalevala.World.Item{
        id: id,
        name: name,
        meta: meta,
        callback_module: Kantele.World.Item
      })
    end

    :ok
  end

  # ---- 注册表与 UCL --------------------------------------------------------

  describe "注册表与 UCL" do
    test "五毒教房间动作全部注册" do
      expected = [
        {"wudu:dongxue", "do_climb"},
        {"wudu:dongxue", "do_fire"},
        {"wudu:dongxue", "do_insert"},
        {"wudu:dongxue", "do_use"},
        {"wudu:huating3", "do_think"},
        {"wudu:huxue2", "do_search"},
        {"wudu:liandu", "do_lianzhi"},
        {"wudu:mishi", "do_open"},
        {"wudu:mishi", "do_think"},
        {"wudu:nanyuan", "do_climb"},
        {"wudu:wandu3", "do_climb"}
      ]

      for {room_id, handler} <- expected do
        assert {:ok, {_mod, :run}} = RoomActionHandlers.lookup(room_id, handler),
               "缺少 #{room_id} #{handler}"
      end
    end

    test "秘笈与铜牌的物品动作已注册" do
      assert {:ok, {_m1, :run}} = ItemActionHandlers.lookup("do_du_qianzhumiji")
      assert {:ok, {_m2, :run}} = ItemActionHandlers.lookup("do_yanjiu_qianzhumiji")
      assert {:ok, {_m3, :run}} = ItemActionHandlers.lookup("do_read")
    end

    test "UCL 已移除转换器残留 valid_leave 且改为 {npc} 占位符" do
      text = File.read!("data/world/wudu.ucl")
      refute Regex.match?(~r/\(: do_valid_leave :\)/, text)
      refute String.contains?(text, "$N")
      assert String.contains?(text, "kind = \"wudu_lethal\"")
      assert String.contains?(text, "kind = \"wudu_antidote\"")
    end

    test "石碑与木牌 ASCII 描述保留换行" do
      text = File.read!("data/world/wudu.ucl")
      assert Regex.match?(~r/bei = "\\n\s+####################################\\n/, text)
      assert Regex.match?(~r/pai = "\\n\s+################################\\n/, text)
    end
  end

  # ---- valid_leave 特化 ----------------------------------------------------

  describe "Wudu.Vetoes" do
    test "baidu1 非本教弟子往南被五毒教徒拦下" do
      FakeRoom.set_characters("wudu:baidu1", [npc("jiaotu", ["jiao tu"])])
      assert {:deny, msg} = Vetoes.check(%{id: "wudu:baidu1"}, %{}, mover(), "south")
      assert msg =~ "鬼头鬼脑"
    end

    test "baidu1 本教弟子放行" do
      FakeRoom.set_characters("wudu:baidu1", [npc("jiaotu", ["jiao tu"])])
      assert :allow = Vetoes.check(%{id: "wudu:baidu1"}, %{}, mover(family: "五毒教"), "south")
    end

    test "chufang 携带包子/葫芦离房分别拦截" do
      assert {:deny, "吃完包子再走嘛！\n"} =
               Vetoes.check(
                 %{id: "wudu:chufang"},
                 %{},
                 mover(inventory: [inst("wudu:baozi")]),
                 "north"
               )

      assert {:deny, "你不能把葫芦带走！\n"} =
               Vetoes.check(
                 %{id: "wudu:chufang"},
                 %{},
                 mover(inventory: [inst("wudu:hulu")]),
                 "north"
               )

      assert :allow = Vetoes.check(%{id: "wudu:chufang"}, %{}, mover(), "north")
    end

    test "taohua 非本教、无行军散、内力不足者中瘴气并 deny 带副作用" do
      assert {:deny, msg, effects: effects} =
               Vetoes.check(%{id: "wudu:taohua"}, %{}, mover(), "southeast")

      assert msg =~ "两腿突然一软"
      assert {:damage, :qi, 50} in effects
      assert Enum.any?(effects, fn {kind, _text} -> kind == :vision end)
    end

    test "taohua 带诸葛行军散或本教弟子放行" do
      assert :allow =
               Vetoes.check(
                 %{id: "wudu:taohua"},
                 %{},
                 mover(inventory: [inst("wudu:xingjun_san")]),
                 "southeast"
               )

      assert :allow = Vetoes.check(%{id: "wudu:taohua"}, %{}, mover(family: "五毒教"), "southeast")

      assert :allow = Vetoes.check(%{id: "wudu:taohua"}, %{}, mover(), "northwest")
    end

    test "wandu1 何红药在场且非何铁手门下拦路" do
      FakeRoom.set_characters("wudu:wandu1", [npc("hehongyao", ["he hongyao"])])
      assert {:deny, msg} = Vetoes.check(%{id: "wudu:wandu1"}, %{}, mover(), "south")
      assert msg =~ "没有教主准许"
      assert :allow = Vetoes.check(%{id: "wudu:wandu1"}, %{}, mover(master: "何铁手"), "south")
    end

    test "qiandu1 非本教弟子往北被拦" do
      FakeRoom.set_characters("wudu:qiandu1", [npc("dizi", ["di zi"])])
      assert {:deny, _} = Vetoes.check(%{id: "wudu:qiandu1"}, %{}, mover(), "north")
      assert :allow = Vetoes.check(%{id: "wudu:qiandu1"}, %{}, mover(family: "五毒教"), "north")
    end

    test "Room.check_exit_vetoes/4 能透传 wudu 的副作用 deny" do
      room = %Room{id: "wudu:taohua"}

      assert {:deny, _, effects: _} =
               @room_callbacks.check_exit_vetoes(room, %{}, mover(), "southeast")
    end
  end

  # ---- 剧毒物品 / 凝冰丹 ---------------------------------------------------

  describe "WuduPoison" do
    test "lethal? / antidote? 正确识别 meta.effect.kind" do
      assert WuduPoison.lethal?(%{effect: %{kind: "wudu_lethal"}})
      refute WuduPoison.antidote?(%{effect: %{kind: "wudu_lethal"}})
      assert WuduPoison.antidote?(%{effect: %{kind: "wudu_antidote"}})
      refute WuduPoison.lethal?(%{effect: %{kind: "wudu_antidote"}})
    end

    test "吞穿心莲广播 {npc} 文案、写死因、死亡并销毁物品" do
      c = conn(room: "wudu:chufang", inventory: [inst("wudu:chuanxin")])
      item = %Kalevala.World.Item{id: "wudu:chuanxin", name: "穿心莲", meta: %{}}

      meta = %{
        effect: %{
          kind: "wudu_lethal",
          vision: "{npc}一仰脖，将穿心莲塞入了嘴中。\n",
          die_reason: "吃了穿心莲去见黑白无常了"
        }
      }

      out = WuduPoison.eat(c, c.character, inst("wudu:chuanxin"), item, meta)
      text = vision_texts(out) |> Enum.join("")
      assert text =~ "{npc}一仰脖，将穿心莲塞入了嘴中。"
      assert PlayerMeta.get_temp(current_char(out).meta, "die_reason") == "吃了穿心莲去见黑白无常了"
      refute Enum.any?(current_char(out).inventory, &(&1.id == "chuanxin-1"))
    end

    test "吞凝冰丹广播并销毁物品" do
      c = conn(room: "wudu:chufang", inventory: [inst("wudu:jiedudan")])
      item = %Kalevala.World.Item{id: "wudu:jiedudan", name: "凝冰丹", meta: %{}}
      meta = %{effect: %{kind: "wudu_antidote", vision: "{npc}仰脖吞下一粒凝冰丹。\n"}}

      out = WuduPoison.eat(c, c.character, inst("wudu:jiedudan"), item, meta)
      assert vision_texts(out) |> Enum.join("") =~ "{npc}仰脖吞下一粒凝冰丹。"
      assert current_char(out).inventory == []
    end
  end

  # ---- 洞穴 / 虎穴 / 亭中 / 密室 -------------------------------------------

  describe "房间动作" do
    test "dongxue use fire 提示需火把" do
      c = conn(room: "wudu:dongxue", inventory: [inst("wudu:fire")])
      out = Dongxue.run(c, %{verb: "use", trailing: "fire", room_id: "wudu:dongxue"})
      assert output(out) =~ "一支火折远不够"
    end

    test "dongxue fire huo ba 点燃并设置 lit 房间状态" do
      c = conn(room: "wudu:dongxue", inventory: [inst("wudu:huo_ba")])
      out = Dongxue.run(c, %{verb: "fire", trailing: "huo ba", room_id: "wudu:dongxue"})
      assert vision_texts(out) |> Enum.join("") =~ "点亮一支火把"
      assert PlayerMeta.get_temp(current_char(out).meta, "fire_huoba") == 1
      assert Room.get_state_by_id("wudu:dongxue", "lit") == 1
      assert Dongxue.lit_description() =~ "有一块石壁非常平整"
    end

    test "dongxue insert tong pai 需先点火把并吞铜牌" do
      c = conn(room: "wudu:dongxue", inventory: [inst("wudu:tongpai")])
      out = Dongxue.run(c, %{verb: "insert", trailing: "tong pai", room_id: "wudu:dongxue"})
      assert output(out) =~ "四周黑漆漆的"

      lit =
        conn(room: "wudu:dongxue", temp: %{"fire_huoba" => 1}, inventory: [inst("wudu:tongpai")])

      out2 = Dongxue.run(lit, %{verb: "insert", trailing: "tong pai", room_id: "wudu:dongxue"})
      assert vision_texts(out2) |> Enum.join("") =~ "试着将铜牌插入石壁上的小孔中"
      assert current_char(out2).inventory == []
    end

    test "dongxue climb wall 下到 wandu3，wandu3 climb wall 经 VisionMove 爬回 dongxue" do
      c = conn(room: "wudu:dongxue")
      out = Dongxue.run(c, %{verb: "climb", trailing: "wall", room_id: "wudu:dongxue"})
      assert vision_texts(out) |> Enum.join("") =~ "攀着岩壁上突出的石笋爬了下去"

      up = conn(room: "wudu:wandu3")
      out2 = VisionMove.run(up, %{verb: "climb", trailing: "wall", room_id: "wudu:wandu3"})
      assert vision_texts(out2) |> Enum.join("") =~ "攀着岩壁上突出的石笋艰难的爬了上去"
    end

    test "huxue2 search bone 首次翻出铜牌，重复只出老鼠" do
      c = conn(room: "wudu:huxue2")
      out = HuxueSearch.run(c, %{verb: "search", trailing: "bone", room_id: "wudu:huxue2"})
      assert vision_texts(out) |> Enum.join("") =~ "滚出来一面铜牌"
      assert Room.get_state_by_id("wudu:huxue2", "not_tongpai") == 1

      out2 = HuxueSearch.run(out, %{verb: "sousuo", trailing: "遗骨", room_id: "wudu:huxue2"})
      assert vision_texts(out2) |> Enum.join("") =~ "窜出来一只大老鼠"
    end

    test "huating3 think tu 剑法不足被拒，达标后扣精并提升金蜈钩法" do
      low =
        conn(room: "wudu:huating3", stats: stats(skills: %{"sword" => 10, "jinwu-goufa" => 50}))

      assert output(
               HuatingThink.run(low, %{verb: "think", trailing: "tu", room_id: "wudu:huating3"})
             ) =~
               "基本剑法火候不够"

      high =
        conn(room: "wudu:huating3", stats: stats(skills: %{"sword" => 60, "jinwu-goufa" => 60}))

      out = HuatingThink.run(high, %{verb: "think", trailing: "tu", room_id: "wudu:huating3"})
      assert output(out) =~ "有了新的领悟"
      assert Common.jing(current_char(out)) < 100
    end

    test "mishi think wall 门派 flag 与性格校验" do
      c = conn(room: "wudu:mishi")

      assert vision_texts(
               MishiThink.run(c, %{verb: "think", trailing: "wall", room_id: "wudu:mishi"})
             )
             |> Enum.join("") =~
               "还是无法看懂"

      enabled =
        conn(
          room: "wudu:mishi",
          env: %{"can_learn" => %{"qianzhu-wandushou" => 1}, "character" => "光明磊落"}
        )

      assert output(
               MishiThink.run(enabled, %{verb: "think", trailing: "wall", room_id: "wudu:mishi"})
             ) =~
               "我为人光明磊落"
    end
  end

  # ---- 炼毒 / 秘笈 / 竹篓 --------------------------------------------------

  describe "炼毒、研读与竹篓" do
    test "liandu 门派、技能、原料门控与投炉" do
      materials = [
        inst("wudu:du_nang"),
        inst("wudu:shexin_zi"),
        inst("wudu:qianri_zui")
      ]

      outsider = conn(room: "wudu:liandu", inventory: materials)

      assert output(
               Lianzhi.run(outsider, %{
                 verb: "lianzhi",
                 trailing: "heding hong",
                 room_id: "wudu:liandu"
               })
             ) =~
               "你不知道该如何下手"

      wudu =
        conn(
          room: "wudu:liandu",
          family: "五毒教",
          stats: stats(skills: %{"wudu-qishu" => 80, "poison" => 60}),
          inventory: materials
        )

      out = Lianzhi.run(wudu, %{verb: "lianzhi", trailing: "heding hong", room_id: "wudu:liandu"})
      assert vision_texts(out) |> Enum.join("") =~ "将身上的药品投入丹炉"
      assert PlayerMeta.get_temp(current_char(out).meta, "liandu/wudu") == "hedinghong"
      assert current_char(out).inventory == []
    end

    test "liandu finish 产物与技能提升" do
      c =
        conn(
          room: "wudu:liandu",
          family: "五毒教",
          stats: stats(skills: %{"wudu-qishu" => 80, "poison" => 60})
        )

      out = Lianzhi.finish(c, "hedinghong", 100)
      text = output(out) <> (vision_texts(out) |> Enum.join(""))
      assert text =~ "鹤顶红剧毒" or text =~ "炼毒失败了"
    end

    test "千蛛万毒手秘笈 du 与 yanjiu 分支" do
      c = conn(room: "wudu:mishi")

      book = %Kalevala.World.Item{
        id: "wudu:qianzhumiji",
        name: "千蛛万毒手秘笈",
        meta: %{aliases: ["miji", "book", "qianzhu miji"]}
      }

      out = WuduQianzhumiji.run(c, %{verb: "du", trailing: "miji", item: book})
      assert output(out) =~ "绝招窍门"

      res =
        WuduQianzhumiji.run(c, %{
          verb: "yanjiu",
          trailing: "suck from miji",
          item: book,
          room_id: "wudu:mishi"
        })

      assert output(res) =~ "研读" or vision_texts(res) != []
    end

    test "Zhulou2Seed 按 LPC 四档返回不同草药清单" do
      assert length(Zhulou2Seed.roll(fn _ -> 9 end)) == 10
      assert length(Zhulou2Seed.roll(fn _ -> 8 end)) == 6
      assert length(Zhulou2Seed.roll(fn _ -> 6 end)) == 3
      assert length(Zhulou2Seed.roll(fn _ -> 2 end)) == 2
      assert "clone_lib:worm_dunang" in Zhulou2Seed.roll(fn _ -> 9 end)
    end
  end

  # ---- helper ---------------------------------------------------------------

  defp conn(opts \\ []) do
    stats = Keyword.get(opts, :stats, stats())

    vitals =
      Keyword.get(opts, :vitals, %Vitals{
        qi: 300,
        max_qi: 300,
        jing: 100,
        max_jing: 100,
        max_neili: 500
      })

    family =
      if name = Keyword.get(opts, :family) do
        %{"name" => name, "master_name" => Keyword.get(opts, :master)}
      end

    meta = %PlayerMeta{
      temp: Keyword.get(opts, :temp, %{}),
      vitals: vitals,
      stats: stats,
      env: Keyword.get(opts, :env, %{"gender" => "男性", "age" => 30}),
      family: family,
      combat: %Combat{}
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:wudu_test",
        pid: nil,
        name: "张三",
        room_id: Keyword.get(opts, :room, "wudu:damen"),
        meta: meta,
        inventory: Keyword.get(opts, :inventory, [])
      },
      private: %Private{channel_changes: []},
      output: []
    }
  end

  defp stats(opts \\ []) do
    %Stats{
      str: 20,
      con: 20,
      per: 20,
      dex: 20,
      int: Keyword.get(opts, :int, 20),
      skills: Keyword.get(opts, :skills, %{"literate" => 10}),
      combat_exp: 30_000
    }
  end

  defp mover(opts \\ []) do
    meta = %PlayerMeta{
      vitals: %Vitals{max_neili: Keyword.get(opts, :max_neili, 500)},
      family: %{
        "name" => Keyword.get(opts, :family, "华山派"),
        "master_name" => Keyword.get(opts, :master, "岳不群")
      }
    }

    %Kalevala.Character{
      id: "player:wudu_test",
      name: "张三",
      meta: meta,
      inventory: Keyword.get(opts, :inventory, [])
    }
  end

  defp npc(id, aliases) do
    %Kalevala.Character{
      id: "wudu:#{id}",
      name: id,
      meta: %Kantele.Character.NonPlayerMeta{aliases: aliases}
    }
  end

  defp inst(item_id) do
    %Kalevala.World.Item.Instance{
      id: String.replace(item_id, ":", "-") <> "-1",
      item_id: item_id,
      created_at: DateTime.utc_now()
    }
  end

  defp current_char(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current_char(%{character: c}), do: c

  defp output(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp vision_texts(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.flat_map(fn
      {:publish, _chan, %Event{data: %Event.Message{text: text}}, _opts, _err} -> [text]
      {:publish, _chan, %{data: %{data: text}}, _opts, _err} -> [text]
      _ -> []
    end)
  end
end
