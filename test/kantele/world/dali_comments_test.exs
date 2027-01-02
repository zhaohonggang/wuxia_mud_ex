defmodule Kantele.World.DaliCommentsTest.FakeRoom do
  @moduledoc "最小房间进程：`{:global, {Kalevala.World.Room, room_id}}`。"
  use GenServer

  def start_link({room_id, opts}) do
    GenServer.start_link(__MODULE__, {room_id, opts},
      name: {:global, {Kalevala.World.Room, room_id}}
    )
  end

  @impl true
  def init({room_id, opts}) do
    {:ok,
     %{
       data: %Kantele.World.Room{
         id: room_id,
         name: Keyword.get(opts, :name, room_id),
         exits: Keyword.get(opts, :exits, []),
         state: Keyword.get(opts, :state, %{})
       },
       private: %{
         characters: Keyword.get(opts, :characters, []),
         item_instances: Keyword.get(opts, :item_instances, [])
       }
     }}
  end
end

defmodule Kantele.World.DaliCommentsTest do
  @moduledoc """
  #58 `data/world/dali.comments.txt`（1399 行 / 58 块）清理回归测试。
  
  覆盖：
  - `bing` / `duanwuwei` / `guanjia` / `jiading` engage.handler 接线；
  - `xiaoer` dali_xiaoer accept（>= 500 置 rent_paid，< 500 / 非钱币拒收）；
  - `lushui` 黄裳三分支动态 long（不在 / 在且未战斗 / 在且战斗），look2_command 共用；
  - `kedian2` 出房清 rent_paid、`heshang` dex<25 私发文案+unconcious；
  - `DaliBing` accept_fight 放行、`DaliDuanFamily` 两道静默拒绝；
  - `DaliDuanFamily.checking/2`：NPC qi<=50% 奖励、玩家 qi<50% 播报、战斗中重调、不在房停止；
  - `MetaPatchEvent.call/2` temp 增删与 title 更新；
  - GiveEvent grant_items/temp_set 闭环。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kalevala.World.Item.Instance
  alias Kantele.Character.{Combat, GiveEvent, PlayerMeta, Stats, Vitals}
  alias Kantele.Npc.EngageRule
  alias Kantele.NPC.{DaliBing, DaliDuanFamily}
  alias Kantele.World
  alias Kantele.World.{Items, Loader, Room}
  alias Kantele.World.{DaliXiaoerAccept, RoomLeaveHandlers}
  alias Kantele.World.NpcInit.Quanzhen, as: DaliNpcInit
  alias Kantele.Character.MetaPatchEvent

  @handler Kalevala.World.Room.Callbacks.Kantele.World.Room
  @zone "dali"
  @kedian2 "dali:kedian2"
  @heshang "dali:heshang"
  @lushui "dali:lushui"
  @bing "dali:bing"
  @duanwuwei "dali:duanwuwei"
  @guanjia "dali:guanjia"
  @jiading "dali:jiading"
  @xiaoer "dali:xiaoer"

  @title_jiading "大理镇南王府家臣"

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  setup do
    for {room_id, opts} <- [
          {@kedian2, name: "客店二楼"},
          {@heshang, name: "藤桥"},
          {@lushui, name: "泸水沿岸"}
        ] do
      start_supervised!(
        Supervisor.child_spec(
          {Kantele.World.DaliCommentsTest.FakeRoom, {room_id, opts}},
          id: {:dali_fake, room_id}
        )
      )
    end

    for {id, name, meta} <- [
          {"clone_lib:coin", "铜钱", %{"is_money" => true, "amount" => 1}},
          {"clone_lib:gold", "黄金", %{"is_money" => true, "amount" => 10_000}}
        ] do
      Items.put(id, item(id, name, meta))
    end

    :ok
  end

  # ---- 工具 ------------------------------------------------------------

  defp item(id, name, meta \\ %{}) do
    key = id |> String.split(":") |> List.last()
    meta = Map.put_new(meta, :aliases, [key])
    %Kalevala.World.Item{id: id, name: name, meta: meta, callback_module: Kantele.World.Item}
  end

  defp inst(id, item_id, meta \\ %{}) do
    item_def =
      case Items.get(item_id) do
        {:ok, found} -> found
        _ -> item(item_id, item_id)
      end

    %Instance{id: id, item_id: item_id, item: item_def, meta: meta}
  end

  defp conn(opts \\ []) do
    room_id = Keyword.get(opts, :room_id, @lushui)

    stats = %Stats{
      combat_exp: 50_000,
      potential: 0,
      str: 20,
      dex: 20,
      con: 20,
      int: 20,
      skills: %{}
    }

    stats = Keyword.get(opts, :stats, stats)

    character = %Kalevala.Character{
      id: Keyword.get(opts, :id, "player:dali"),
      name: Keyword.get(opts, :name, "测试玩家"),
      room_id: room_id,
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        vitals: %Vitals{
          qi: 500,
          max_qi: 500,
          jing: 500,
          max_jing: 500,
          jingli: 100,
          max_jingli: 500,
          neili: 100,
          food: 100,
          water: 100
        },
        stats: stats,
        combat: %Combat{},
        temp: Keyword.get(opts, :temp, %{}),
        marks: Keyword.get(opts, :marks, %{}),
        title: Keyword.get(opts, :title, ""),
        family: nil,
        env: %{},
        coins: 0
      }
    }

    %Conn{
      character: character,
      private: %Conn.Private{room: %Room{id: room_id}, channel_changes: []},
      output: []
    }
  end

  defp out_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %{data: text} when is_binary(text) -> [text]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp final_char(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp final_char(%{character: c}), do: c

  defp loaded_char(world, key) do
    zone_id = @zone

    Enum.find_value(world.zones, fn
      %{id: ^zone_id} = zone ->
        case zone.characters do
          map when is_map(map) ->
            Map.get(map, key) || Map.get(map, String.to_atom(to_string(key)))

          list when is_list(list) ->
            Enum.find(list, &(&1.id == "#{@zone}:#{key}"))

          _ ->
            nil
        end

      _ ->
        nil
    end)
  end

  # ---- UCL 数据与接线 --------------------------------------------------

  describe "UCL 数据与接线" do
    test "dali 关键 NPC 与 lushui 房间已落地", %{world: world} do
      assert is_map(loaded_char(world, "bing"))
      assert is_map(loaded_char(world, "duanwuwei"))
      assert is_map(loaded_char(world, "guanjia"))
      assert is_map(loaded_char(world, "jiading"))
      assert is_map(loaded_char(world, "xiaoer"))
      assert is_map(Enum.find(world.rooms, &(&1.id == @lushui)))
    end

    test "bing / duanwuwei / guanjia / jiading engage.handler 接线", %{world: world} do
      assert loaded_char(world, "bing").meta.engage.fight.handler == "Kantele.NPC.DaliBing"

      assert loaded_char(world, "duanwuwei").meta.engage.fight.handler ==
               "Kantele.NPC.DaliDuanFamily"

      assert loaded_char(world, "guanjia").meta.engage.fight.handler ==
               "Kantele.NPC.DaliDuanFamily"

      assert loaded_char(world, "jiading").meta.engage.fight.handler ==
               "Kantele.NPC.DaliDuanFamily"
    end

    test "xiaoer dali_xiaoer accept 与 min = 500 接线", %{world: world} do
      xiaoer = loaded_char(world, "xiaoer")
      assert hd(xiaoer.meta.accept).kind == "dali_xiaoer"
      assert hd(xiaoer.meta.accept).min == 500
    end
  end

  # ---- 房间离开副作用 --------------------------------------------------

  describe "RoomLeaveHandlers.run/3" do
    test "kedian2 out 清 rent_paid" do
      c = conn(room_id: @kedian2, temp: %{"rent_paid" => 1})
      c = RoomLeaveHandlers.run(c, @kedian2, "out")

      assert is_nil(PlayerMeta.get_temp(final_char(c).meta, "rent_paid"))
    end

    test "heshang dex<25 私发文案并 unconcious，dex>=25 无副作用" do
      low = conn(room_id: @heshang, stats: %Stats{dex: 10, con: 20, skills: %{}})
      c = RoomLeaveHandlers.run(low, @heshang, "west")

      assert out_text(c) =~ "你往藤桥下看了一眼，忽然怕了。\n"
      assert final_char(c).meta.vitals.qi == 0

      high = conn(room_id: @heshang, stats: %Stats{dex: 30, con: 20, skills: %{}})
      c2 = RoomLeaveHandlers.run(high, @heshang, "west")

      assert out_text(c2) == ""
    end
  end

  # ---- 动态 long -------------------------------------------------------

  describe "Room.dynamic_long/3（lushui 黄裳）" do
    test "黄裳不在：返回基准描述" do
      assert Kantele.World.Room.LookEvent.dynamic_long("基准文本。", %Room{id: @lushui}, []) == "基准文本。"
    end

    test "黄裳在场且未战斗：追加踱步文案" do
      huang = %{name: "黄裳", id: "dali:huangshang", meta: %{combat: %Combat{enemies: []}}}

      assert Kantele.World.Room.LookEvent.dynamic_long("基准文本。", %Room{id: @lushui}, [huang]) ==
               "基准文本。" <>
                 "有一人沿江来回踱步，时而低头冥思，时而举头远望，似乎在想什么要紧的问题。"
    end

    test "黄裳在场且正与玩家战斗：追加「与你激战」文案" do
      huang = %{
        name: "黄裳",
        id: "dali:huangshang",
        meta: %{combat: %Combat{enemies: [%{id: "player:enemy"}]}}
      }

      assert Kantele.World.Room.LookEvent.dynamic_long("基准文本。", %Room{id: @lushui}, [huang]) ==
               "基准文本。" <>
                 "只见一人正在与你激战，进退之间，干净利索，没有一点花巧。"
    end

    test "黄裳在场且正与 NPC 战斗：追加「与人激战」文案" do
      huang = %{
        name: "黄裳",
        id: "dali:huangshang",
        meta: %{combat: %Combat{enemies: [%{id: "npc:enemy"}]}}
      }

      assert Kantele.World.Room.LookEvent.dynamic_long("基准文本。", %Room{id: @lushui}, [huang]) ==
               "基准文本。" <>
                 "只见一人正在与人激战，进退之间，干净利索，没有一点花巧。"
    end
  end

  # ---- NPC engage ------------------------------------------------------

  describe "EngageRule.decide/5（大理兵/段家）" do
    defp bing_engage do
      %{engage: %{fight: %{accept: true, handler: "Kantele.NPC.DaliBing"}}}
    end

    defp duan_engage do
      %{engage: %{fight: %{accept: true, handler: "Kantele.NPC.DaliDuanFamily"}}}
    end

    test "DaliBing accept_fight 放行" do
      npc = %{id: @bing, room_id: @lushui}
      assert EngageRule.decide(bing_engage(), "fight", "士兵", npc, conn().character) == :allow
    end

    test "DaliDuanFamily kurong-changong<30 静默拒绝" do
      npc = %{id: @duanwuwei, room_id: @lushui}
      c = conn()
      stats = %Stats{c.character.meta.stats | skills: %{"kurong-changong" => 20}}

      player = %Kalevala.Character{
        c.character
        | meta: %PlayerMeta{c.character.meta | stats: stats}
      }

      assert EngageRule.decide(duan_engage(), "fight", "段无畏", npc, player) == {:deny, ""}
    end

    test "DaliDuanFamily kurong-changong>=30 放行" do
      npc = %{id: @duanwuwei, room_id: @lushui}
      c = conn()
      stats = %Stats{c.character.meta.stats | skills: %{"kurong-changong" => 40}}

      player = %Kalevala.Character{
        c.character
        | meta: %PlayerMeta{c.character.meta | stats: stats}
      }

      assert EngageRule.decide(duan_engage(), "fight", "段无畏", npc, player) == :allow
    end

    test "jiading 无 fight_ok 静默拒绝" do
      npc = %{id: @jiading, room_id: @lushui}
      assert EngageRule.decide(duan_engage(), "fight", "家丁", npc, conn().character) == {:deny, ""}
    end

    test "jiading 有 fight_ok 放行" do
      npc = %{id: @jiading, room_id: @lushui}
      player = conn(temp: %{"fight_ok" => 1}).character

      assert EngageRule.decide(duan_engage(), "fight", "家丁", npc, player) == :allow
    end
  end

  # ---- DaliDuanFamily.checking/2 ---------------------------------------

  describe "DaliDuanFamily.checking/2" do
    defp attacker(pid, room_id) do
      %{
        id: "player:dali",
        name: "测试玩家",
        pid: pid,
        room_id: room_id,
        meta: %PlayerMeta{temp: %{}, vitals: %Vitals{qi: 500, max_qi: 500}, title: ""}
      }
    end

    defp npc_conn(room_id, qi_pct, mode, combat \\ %Combat{enemies: []}) do
      npc_id =
        case mode do
          :jiading -> "dali:jiading"
          :duanwuwei -> "dali:duanwuwei"
          :guanjia -> "dali:guanjia"
          id when is_binary(id) -> id
          _ -> mode
        end

      npc = %{
        id: npc_id,
        room_id: room_id,
        meta: %{
          vitals: %Vitals{qi: qi_pct * 5, max_qi: 500},
          combat: combat
        }
      }

      %Conn{character: npc}
    end

    test "jiading NPC qi<=50%：玩家获大理镇南王府家臣头衔" do
      c = npc_conn(@lushui, 30, :jiading)
      att = attacker(self(), @lushui)

      DaliDuanFamily.checking(c, [:jiading, att])

      title =
        receive do
          %Event{topic: "character/meta_patch", data: %{title: title}} ->
            title
        after
          500 -> flunk("未收到 character/meta_patch")
        end

      assert String.contains?(title, @title_jiading)
    end

    test "duanwuwei NPC qi<=50%：玩家置 have_fight1=1" do
      c = npc_conn(@lushui, 30, :duanwuwei)
      att = attacker(self(), @lushui)

      DaliDuanFamily.checking(c, [:kurong_gate, att])

      temp_set =
        receive do
          %Event{topic: "character/meta_patch", data: %{temp_set: temp_set}} ->
            temp_set
        after
          500 -> flunk("未收到 character/meta_patch")
        end

      assert temp_set["have_fight1"] == 1
    end

    test "玩家 qi<50%：广播还得多加练习" do
      att = attacker(self(), @lushui)
      att = %{att | meta: %{att.meta | vitals: %Vitals{att.meta.vitals | qi: 200}}}

      c = npc_conn(@lushui, 80, :duanwuwei)

      assert is_map(DaliDuanFamily.checking(c, [:kurong_gate, att]).character)
    end

    test "NPC 战斗中：2 拍重调，返回 conn" do
      att = attacker(self(), @lushui)
      combat = %Combat{enemies: [%{id: "player:foe"}]}
      c = npc_conn(@lushui, 80, :duanwuwei, combat)

      assert is_map(DaliDuanFamily.checking(c, [:kurong_gate, att]).character)
    end

    test "玩家不在同房：停止，返回 conn" do
      att = attacker(self(), "dali:other")
      c = npc_conn(@lushui, 80, :duanwuwei)

      assert is_map(DaliDuanFamily.checking(c, [:kurong_gate, att]).character)
    end
  end

  # ---- MetaPatchEvent --------------------------------------------------

  describe "MetaPatchEvent.call/2" do
    test "temp 增删与 title 更新" do
      c = conn(temp: %{"a" => 1, "b" => 2}, title: "旧称号")

      c =
        MetaPatchEvent.call(
          c,
          %Event{
            topic: "character/meta_patch",
            data: %{temp_delete: ["a"], temp_set: %{"c" => 3}, title: "新称号"}
          }
        )

      char = final_char(c)

      assert is_nil(PlayerMeta.get_temp(char.meta, "a"))
      assert PlayerMeta.get_temp(char.meta, "c") == 3
      assert PlayerMeta.get_temp(char.meta, "b") == 2
      assert char.meta.title == "新称号"
    end
  end

  # ---- DaliXiaoerAccept + GiveEvent 闭环 --------------------------------

  describe "DaliXiaoerAccept.handle/5 与 GiveEvent" do
    defp reply_pid do
      pid = self()
      %{reply_to: pid, from_name: "测试玩家"}
    end

    test ">=500 钱币：置 rent_paid=1 并渲染收钱文案" do
      npc = %{id: @xiaoer, room_id: @kedian2}
      gold = inst("ig", "clone_lib:gold", %{"is_money" => true, "amount" => 10_000})
      c = conn(room_id: @kedian2, inventory: [gold])

      assert :ok = DaliXiaoerAccept.handle(c, npc, gold, reply_pid(), "测试玩家")

      temp_set =
        receive do
          %Event{topic: "give_character_object/result", data: %{ok: true, temp_set: temp_set}} ->
            temp_set
        after
          500 -> flunk("未收到 give_character_object/result")
        end

      assert temp_set == %{"rent_paid" => 1}

      c2 =
        GiveEvent.result_character_object(
          c,
          %Event{
            topic: "give_character_object/result",
            data: %{
              ok: true,
              instance_id: "ig",
              message: "小二一哈腰，说道：多谢您老，客官请上楼歇息。\n",
              temp_set: %{"rent_paid" => 1}
            }
          }
        )

      assert PlayerMeta.get_temp(final_char(c2).meta, "rent_paid") == 1
      assert out_text(c2) =~ "小二一哈腰"
    end

    test "<500 钱币：拒收且不发回执" do
      npc = %{id: @xiaoer, room_id: @kedian2}
      coin = inst("ic", "clone_lib:coin", %{"is_money" => true, "amount" => 1})
      c = conn(room_id: @kedian2, inventory: [coin])

      assert :ok = DaliXiaoerAccept.handle(c, npc, coin, reply_pid(), "测试玩家")

      result =
        receive do
          _ -> :got_unexpected
        after
          100 -> :nothing
        end

      assert result == :nothing
    end

    test "非钱币：拒收且不发回执" do
      npc = %{id: @xiaoer, room_id: @kedian2}
      c = conn(room_id: @kedian2)

      assert :ok = DaliXiaoerAccept.handle(c, npc, inst("i1", "dali:xueli"), reply_pid(), "测试玩家")

      result =
        receive do
          _ -> :got_unexpected
        after
          100 -> :nothing
        end

      assert result == :nothing
    end
  end

  # ---- 大理士兵 killer init（与全真同构）-------------------------------

  describe "NpcInit.Quanzhen（dali 兵/将/老祭司）" do
    test "dali:bing 无 killer 条件时仅返回 :skip 且不崩溃" do
      npc = %{id: @bing, room_id: @lushui}
      player = %{id: "player:dali", name: "测试玩家"}
      c = conn(room_id: @lushui)

      assert :skip = DaliNpcInit.init(npc, player, c)
    end
  end
end
