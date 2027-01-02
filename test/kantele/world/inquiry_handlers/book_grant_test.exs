defmodule Kantele.World.InquiryHandlers.BookGrantTest do
  @moduledoc """
  门派秘籍发放问询处理器测试（kind = "shenlong_secret_book"）。
  
  对应 LPC `kungfu/class/shenlong/lu.c:101-119` 陆高轩 `ask_me()`。
  
  覆盖：
  - kind 注册
  - UCL 数据落地（陆高轩 inquiries + inquiry_state book_count）
  - 门派门（family_deny）
  - 库存门（book_count 剩余 0 → exhausted）
  - 发放副作用（随机手法/步法入背包 + npc/inquiry_consume 回执）
  
  谷虚道长「道德经」复用 `kind = "give_item"`，其 UCL 数据落地同步在此验证。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers
  alias Kantele.World.InquiryHandlers.BookGrant
  alias Kantele.World.Items

  setup do
    Items.put("clone_lib:shoufa", %{
      id: "clone_lib:shoufa",
      name: "神龙八式手法",
      verbs: [],
      meta: %{aliases: ["shoufa"]}
    })

    Items.put("clone_lib:bufa", %{
      id: "clone_lib:bufa",
      name: "意形步法",
      verbs: [],
      meta: %{aliases: ["bufa"]}
    })

    Items.put("clone_lib:daodejing_i", %{
      id: "clone_lib:daodejing_i",
      name: "道德经「上卷」",
      verbs: [],
      meta: %{aliases: ["daodejing i"]}
    })

    :ok
  end

  # ---------- conn / config / data 夹具 ----------

  defp conn(character) do
    %Conn{
      character: character,
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp vitals,
    do: %Kantele.Character.Vitals{
      qi: 100,
      max_qi: 100,
      jing: 100,
      max_jing: 100,
      neili: 100,
      max_neili: 100
    }

  defp shenlong_player(overrides \\ %{}) do
    %Kalevala.Character{
      id: "player:test",
      name: "测试玩家",
      room_id: "shenlong:hall",
      inventory: [],
      meta: %PlayerMeta{
        family: %{name: "神龙教", master_id: "shenlong_lu"},
        stats: %Stats{skills: %{}},
        env: %{},
        temp: %{},
        vitals: vitals()
      }
    }
    |> struct(overrides)
  end

  defp wudang_player(overrides \\ %{}) do
    %Kalevala.Character{
      id: "player:test",
      name: "测试玩家",
      room_id: "wudang:hall",
      inventory: [],
      meta: %PlayerMeta{
        family: %{name: "武当派", master_id: "wudang_guxu"},
        stats: %Stats{skills: %{}},
        env: %{},
        temp: %{},
        vitals: vitals()
      }
    }
    |> struct(overrides)
  end

  defp other_family_player do
    %Kalevala.Character{
      id: "player:test",
      name: "测试玩家",
      room_id: "shaolin:hall",
      inventory: [],
      meta: %PlayerMeta{
        family: %{name: "少林派", master_id: "shaolin_jueyuan"},
        stats: %Stats{skills: %{}},
        env: %{},
        temp: %{},
        vitals: vitals()
      }
    }
  end

  defp shenlong_data(overrides \\ %{}) do
    %{
      kind: "shenlong_secret_book",
      npc_id: "npc:shenlong_lu",
      npc_name: "陆高轩",
      npc_room_id: "shenlong:hall",
      npc_pid: nil,
      asker_id: "player:test",
      asker_name: "测试玩家",
      remaining: 1
    }
    |> Map.merge(overrides)
  end

  defp shenlong_config(overrides \\ %{}) do
    %{
      "kind" => "shenlong_secret_book",
      "family" => "神龙教",
      "items" => ["clone_lib:shoufa", "clone_lib:bufa"],
      "count" => "book_count",
      "success" => "好吧，这本「{item_name}」你拿回去好好钻研。",
      "exhausted" => "你来晚了，本教的秘籍不在此处。",
      "family_deny" => "与本教素无来往，不知此话从何谈起？",
      "vision_name" => "陆高轩",
      "vision" => "{npc}从怀中摸出一本秘籍，交给{name}。"
    }
    |> Map.merge(overrides)
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %Conn.Text{data: data} -> data
      %Conn.EventText{text: %Conn.Text{data: data}} -> data
      _ -> ""
    end)
    |> Enum.join("")
  end

  # ---------- 注册 ----------

  describe "注册" do
    test "shenlong_secret_book kind 已注册" do
      assert InquiryHandlers.lookup("shenlong_secret_book") == BookGrant
    end

    test "give_item kind 已注册（谷虚道长 道德经复用）" do
      assert InquiryHandlers.lookup("give_item") != nil
    end
  end

  # ---------- UCL 数据落地 ----------

  describe "UCL 数据落地" do
    test "陆高轩 秘籍 配置为 shenlong_secret_book，book_count=1" do
      world = Kantele.World.TestWorld.load()
      npc = Enum.find(world.characters, &(&1.name == "陆高轩"))
      assert not is_nil(npc), "陆高轩 NPC 未找到"

      inq = Map.get(npc.meta.inquiries, "秘籍")
      assert inq["kind"] == "shenlong_secret_book"
      assert inq["family"] == "神龙教"
      assert "clone_lib:shoufa" in inq["items"]
      assert "clone_lib:bufa" in inq["items"]
      assert inq["count"] == "book_count"
      assert npc.meta.inquiry_state["book_count"] == 1
    end

    test "谷虚道长 道德经 配置为 give_item，book_count=1" do
      world = Kantele.World.TestWorld.load()
      npc = Enum.find(world.characters, &(&1.name == "谷虚道长"))
      assert not is_nil(npc), "谷虚道长 NPC 未找到"

      inq = Map.get(npc.meta.inquiries, "道德经")
      assert inq["kind"] == "give_item"
      assert inq["family"] == "武当派"
      assert inq["item"] == "clone_lib:daodejing_i"
      assert inq["count"] == "book_count"
      assert npc.meta.inquiry_state["book_count"] == 1
    end
  end

  # ---------- 门控拒绝 ----------

  describe "门控拒绝" do
    test "非神龙教 → family_deny（秘籍）" do
      c = conn(other_family_player())
      c2 = BookGrant.run(c, shenlong_config(), shenlong_data())
      assert String.contains?(output_text(c2), "与本教素无来往")
    end

    test "book_count 剩余 0 → exhausted（秘籍）" do
      c = conn(shenlong_player())
      c2 = BookGrant.run(c, shenlong_config(), shenlong_data(%{remaining: 0}))
      assert String.contains?(output_text(c2), "你来晚了")
    end
  end

  # ---------- 发放副作用 ----------

  describe "发放副作用" do
    test "神龙教弟子请秘籍 → 随机手法/步法入背包 + 回 success" do
      parent = self()
      d = shenlong_data(%{npc_pid: parent})
      c = conn(shenlong_player())
      c2 = BookGrant.run(c, shenlong_config(), d)

      final_char = c2.private.update_character || c2.character
      book_ids = Enum.map(final_char.inventory, & &1.item_id)
      assert book_ids == ["clone_lib:shoufa"] or book_ids == ["clone_lib:bufa"]

      assert String.contains?(output_text(c2), "好好钻研")
    end

    test "发放后回发 npc/inquiry_consume 事件扣减 book_count" do
      parent = self()
      d = shenlong_data(%{npc_pid: parent})
      c = conn(shenlong_player())
      BookGrant.run(c, shenlong_config(), d)

      assert_received %Kalevala.Event{
        topic: "npc/inquiry_consume",
        data: %{count_key: "book_count"}
      }
    end
  end
end
