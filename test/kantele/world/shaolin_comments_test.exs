defmodule Kantele.World.ShaolinCommentsTest.FakeRoom do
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

defmodule Kantele.World.ShaolinCommentsTest do
  @moduledoc """
  #67 少林寺 `shaolin.comments.txt` 迁移回归测试。
  覆盖 `Kantele.World.RoomActions.Shaolin.Vetoes.check/4` 的各处拦阻门控。
  """

  use ExUnit.Case, async: false

  alias Kantele.Character.{Combat, PlayerMeta}
  alias Kantele.World.Items
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Shaolin.Vetoes
  alias Kantele.World.ShaolinCommentsTest.FakeRoom

  @room_callbacks Kalevala.World.Room.Callbacks.Kantele.World.Room

  @rooms ~w(
    shaolin:kedian1 shaolin:shanmen shaolin:guangchang5 shaolin:wuchang3
    shaolin:guangchang4 shaolin:qyping shaolin:shang_dating shaolin:dmyuan2
    shaolin:cjlou shaolin:fzlou1
  )

  setup do
    for id <- @rooms do
      start_supervised!({FakeRoom, {id, %{}, []}}, id: String.to_atom("room_" <> id))
    end

    for {id, name, meta} <- [
          {"shaolin:fumo dao", "伏魔杵", %{aliases: ["伏魔杵", "fumo dao"], weapon_prop: true}},
          {"shaolin:jingang zhao", "金刚杵", %{aliases: ["金刚杵", "jingang zhao"], weapon_prop: true}}
        ] do
      Items.put(id, %Kalevala.World.Item{
        id: id,
        name: name,
        meta: meta,
        callback_module: Kantele.World.Item
      })
    end

    :ok
  end

  # ---- valid_leave 特化 ----------------------------------------------------

  describe "Shaolin.Vetoes" do

    # kedian1 up：未付房钱不得上楼；付了可上楼
    test "kedian1 up 未付房钱被店小二拦住" do
      assert {:deny, msg} = Vetoes.check(%{id: "shaolin:kedian1"}, %{}, mover(), "up")
      assert msg =~ "想白住啊"
    end

    test "kedian1 up 已付房钱放行" do
      assert :allow =
               Vetoes.check(
                 %{id: "shaolin:kedian1"},
                 %{},
                 mover(temp: %{"rent_paid" => 1}),
                 "up"
               )
    end

    # shanmen eastup：虚通/虚明在场时，女性或携带兵刃者不得入山
    test "shanmen eastup 女性被虚通拦下" do
      FakeRoom.set_characters("shaolin:shanmen", [npc("xu_tong", ["xu tong"])])
      assert {:deny, msg} =
               Vetoes.check(
                 %{id: "shaolin:shanmen"},
                 %{characters: [npc("xu_tong", ["xu tong"])]},
                 mover(gender: "女性"),
                 "eastup"
               )
      assert msg =~ "女流擅入"
    end

    test "shanmen eastup 携带兵刃被虚通拦下" do
      FakeRoom.set_characters("shaolin:shanmen", [npc("xu_ming", ["xu ming"])])
      assert {:deny, msg} =
               Vetoes.check(
                 %{id: "shaolin:shanmen"},
                 %{characters: [npc("xu_ming", ["xu ming"])]},
                 mover(inventory: [inst("shaolin:fumo dao")]),
                 "eastup"
               )
      assert msg =~ "放下兵刃"
    end

    test "shanmen eastup 男性且无兵刃放行" do
      FakeRoom.set_characters("shaolin:shanmen", [npc("xu tong", ["xu tong"])])
      assert :allow =
               Vetoes.check(
                 %{id: "shaolin:shanmen"},
                 %{characters: [npc("xu tong", ["xu tong"])]},
                 mover(),
                 "eastup"
               )
    end

    test "shanmen eastup 无守卫在场放行" do
      assert :allow = Vetoes.check(%{id: "shaolin:shanmen"}, %{}, mover(), "eastup")
    end

    # guangchang5 southup / wuchang3 northup：非 luohan_winner 不得入达摩院
    test "guangchang5 southup 非 luohan_winner 被拦" do
      assert {:deny, msg} = Vetoes.check(%{id: "shaolin:guangchang5"}, %{}, mover(), "southup")
      assert msg =~ "级别不够"
    end

    test "guangchang5 southup luohan_winner 放行" do
      assert :allow =
               Vetoes.check(
                 %{id: "shaolin:guangchang5"},
                 %{},
                 mover(env: %{"luohan_winner" => true}),
                 "southup"
               )
    end

    test "wuchang3 northup 非 luohan_winner 被拦" do
      assert {:deny, msg} = Vetoes.check(%{id: "shaolin:wuchang3"}, %{}, mover(), "northup")
      assert msg =~ "级别不够"
    end

    test "wuchang3 northup luohan_winner 放行" do
      assert :allow =
               Vetoes.check(
                 %{id: "shaolin:wuchang3"},
                 %{},
                 mover(env: %{"luohan_winner" => 1}),
                 "northup"
               )
    end

    # guangchang4 northup：非少林弟子且慧空在场时不得入戒律院
    test "guangchang4 northup 非少林且慧空在场被拦" do
      assert {:deny, msg} =
               Vetoes.check(
                 %{id: "shaolin:guangchang4"},
                 %{characters: [npc("hui kong", ["慧空"])]},
                 mover(family: "丐帮"),
                 "northup"
               )
      assert msg =~ "未经许可"
    end

    test "guangchang4 northup 少林弟子放行" do
      assert :allow =
               Vetoes.check(
                 %{id: "shaolin:guangchang4"},
                 %{characters: [npc("hui kong", ["慧空"])]},
                 mover(family: "少林派"),
                 "northup"
               )
    end

    test "guangchang4 northup 无慧空在场放行" do
      assert :allow = Vetoes.check(%{id: "shaolin:guangchang4"}, %{}, mover(), "northup")
    end

    # qyping in：携带伏魔杵/金刚杵者不得进入
    test "qyping in 携带伏魔杵被拦" do
      assert {:deny, msg} =
               Vetoes.check(
                 %{id: "shaolin:qyping"},
                 %{},
                 mover(inventory: [inst("shaolin:fumo dao")]),
                 "in"
               )
      assert msg =~ "身携重宝"
    end

    test "qyping in 携带金刚杵被拦" do
      assert {:deny, _} =
               Vetoes.check(
                 %{id: "shaolin:qyping"},
                 %{},
                 mover(inventory: [inst("shaolin:jingang zhao")]),
                 "in"
               )
    end

    test "qyping in 不携带重宝放行" do
      assert :allow = Vetoes.check(%{id: "shaolin:qyping"}, %{}, mover(), "in")
    end

    # shang_dating east/north/west：非商家堡弟子且商剑鸣在场时不得进入
    test "shang_dating east 非商家堡且商剑鸣在场被拦" do
      assert {:deny, msg} =
               Vetoes.check(
                 %{id: "shaolin:shang_dating"},
                 %{characters: [npc("shang jianming", ["商剑鸣"])]},
                 mover(family: "华山派"),
                 "east"
               )
      assert msg =~ "放肆"
    end

    test "shang_dating north 商家堡弟子放行" do
      assert :allow =
               Vetoes.check(
                 %{id: "shaolin:shang_dating"},
                 %{characters: [npc("shang jianming", ["商剑鸣"])]},
                 mover(family: "商家堡"),
                 "north"
               )
    end

    test "shang_dating west 无商剑鸣在场放行" do
      assert :allow = Vetoes.check(%{id: "shaolin:shang_dating"}, %{}, mover(), "west")
    end

    # dmyuan2：未持易筋经者不得离开
    test "dmyuan2 未持易筋经被拦" do
      assert {:deny, msg} = Vetoes.check(%{id: "shaolin:dmyuan2"}, %{}, mover(), "down")
      assert msg =~ "怎敢就走"
    end

    test "dmyuan2 持易筋经放行" do
      assert :allow =
               Vetoes.check(
                 %{id: "shaolin:dmyuan2"},
                 %{},
                 mover(inventory: [inst("shaolin:xisui jing")]),
                 "down"
               )
    end

    # cjlou up：道一在场且未持手鱼者不得上二楼
    test "cjlou up 道一在场且未持手鱼被拦" do
      assert {:deny, msg} =
               Vetoes.check(
                 %{id: "shaolin:cjlou"},
                 %{characters: [npc("daoyi chanshi", ["道一禅师"]) ]},
                 mover(),
                 "up"
               )
      assert msg =~ "未经许可"
    end

    test "cjlou up 道一在场且持手鱼放行" do
      assert :allow =
               Vetoes.check(
                 %{id: "shaolin:cjlou"},
                 %{characters: [npc("daoyi chanshi", ["道一禅师"]) ]},
                 mover(inventory: [inst("shaolin:shou yu")]),
                 "up"
               )
    end

    test "cjlou up 无道一在场放行" do
      assert :allow = Vetoes.check(%{id: "shaolin:cjlou"}, %{}, mover(), "up")
    end

    # fzlou1 north：始终拒绝进入方丈室
    test "fzlou1 north 始终拒绝" do
      assert {:deny, msg} = Vetoes.check(%{id: "shaolin:fzlou1"}, %{}, mover(), "north")
      assert msg =~ "资格不够"
    end

    # catch-all：其他房间/方向放行
    test "非 shaolin 房间或未定义方向放行" do
      assert :allow = Vetoes.check(%{id: "shaolin:kedian1"}, %{}, mover(), "west")
      assert :allow = Vetoes.check(%{id: "other:room"}, %{}, mover(), "north")
    end
  end

  # ---- Room.check_exit_vetoes/4 透传 ---------------------------------------

  describe "Room.check_exit_vetoes/4" do
    test "能透传 shaolin kedian1 的 deny 拦阻" do
      room = %Room{id: "shaolin:kedian1"}

      assert {:deny, _} =
               @room_callbacks.check_exit_vetoes(room, %{}, mover(), "up")
    end
  end

  # ---- helper --------------------------------------------------------------

  defp conn(opts \\ []) do
    stats = Keyword.get(opts, :stats, stats())

    vitals =
      Keyword.get(opts, :vitals, %Kantele.Character.Vitals{
        qi: 300,
        max_qi: 300,
        jing: 100,
        max_jing: 100,
        max_neili: 500
      })

    family =
      if name = Keyword.get(opts, :family) do
        %{"name" => name, "master_name" => Keyword.get(opts, :master, "岳不群")}
      end

    meta = %PlayerMeta{
      temp: Keyword.get(opts, :temp, %{}),
      vitals: vitals,
      stats: stats,
      env: Keyword.get(opts, :env, %{"gender" => "男性", "age" => 30}),
      family: family,
      combat: %Combat{}
    }

    %Kalevala.Character{
      id: "player:shaolin_test",
      pid: nil,
      name: "张三",
      meta: meta,
      inventory: Keyword.get(opts, :inventory, [])
    }
  end

  defp mover(opts \\ []) do
    gender = Keyword.get(opts, :gender, "男性")
    meta = %PlayerMeta{
      temp: Keyword.get(opts, :temp, %{}),
      family: %{
        "name" => Keyword.get(opts, :family, "华山派"),
        "master_name" => Keyword.get(opts, :master, "岳不群")
      },
      env: Keyword.get(opts, :env, %{"gender" => gender, "age" => 30}),
      combat: %Combat{}
    }

    %Kalevala.Character{
      id: "player:shaolin_test",
      name: "张三",
      meta: meta,
      inventory: Keyword.get(opts, :inventory, [])
    }
  end

  defp npc(id, aliases) do
    %Kalevala.Character{
      id: "shaolin:#{id}",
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

  defp stats(opts \\ []) do
    %Kantele.Character.Stats{
      str: 20,
      con: 20,
      per: 20,
      dex: 20,
      int: Keyword.get(opts, :int, 20),
      skills: Keyword.get(opts, :skills, %{"literate" => 10}),
      combat_exp: 30_000
    }
  end
end
