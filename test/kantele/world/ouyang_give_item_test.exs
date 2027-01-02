defmodule Kantele.World.OuyangGiveItemTest do
  @moduledoc """
  GAP #961：欧阳锋 `ask_zhang` / 欧阳克 `ask_shenshe` 的
  `is_good()` 前置、master-id 持有者遍历与 900 秒冷却。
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
    world = Kantele.World.TestWorld.load()

    case Items.start_link(name: Items) do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> :ok
    end

    for id <- ["baituo:lingshezhang", "baituo:shenshe"] do
      item = Enum.find(world.items, &(&1.id == id)) || raise "#{id} not found"
      Items.put(id, item)
    end

    feng = Enum.find(world.characters, &(&1.name == "欧阳锋")) || raise "欧阳锋 not found"
    ke = Enum.find(world.characters, &(&1.name == "欧阳克")) || raise "欧阳克 not found"

    %{
      lingshe: feng.meta.inquiries["灵蛇杖"] || raise("灵蛇杖 inquiry not found"),
      shenshe: ke.meta.inquiries["引路神蛇"] || raise("引路神蛇 inquiry not found")
    }
  end

  defp conn(opts \\ []) do
    meta = %PlayerMeta{
      vitals: Vitals.new(),
      stats: %Stats{
        shen: Keyword.get(opts, :shen, -70_000),
        skills: %{}
      },
      family: %{
        name: Keyword.get(opts, :family, "欧阳世家"),
        master_id: Keyword.get(opts, :master_id, "npc:ouyangfeng")
      },
      temp: Keyword.get(opts, :temp, %{})
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "baituo:dating",
        inventory: [],
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp data(owner \\ nil) do
    base = %{
      asker_id: "player:test",
      asker_name: "测试玩家",
      npc_id: "npc:ouyangfeng",
      npc_name: "欧阳锋",
      npc_pid: self(),
      npc_room_id: "baituo:dating",
      remaining: 5
    }

    if is_nil(owner), do: base, else: Map.put(base, :owner, owner)
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %Conn.Text{data: data} -> data
      %Conn.EventText{text: %Conn.Text{data: data}} -> data
      _ -> ""
    end)
    |> Enum.join()
  end

  defp channel_texts(conn) do
    conn.private.channel_changes
    |> Enum.map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  describe "ask_zhang is_good 前置" do
    test "本门弟子行侠仗义 → 家族专属怒斥", %{lingshe: cfg} do
      result = GiveItem.run(conn(shen: 1000, family: "欧阳世家"), cfg, data())

      assert channel_texts(result) =~ "你身为世家弟子，反而去学什么侠义"
      assert output_text(result) == ""
    end

    test "外人行侠仗义 → 窥测灵蛇杖怒斥", %{lingshe: cfg} do
      result = GiveItem.run(conn(shen: 1000, family: "武当派"), cfg, data())

      assert channel_texts(result) =~ "居然敢窥测灵蛇杖"
      assert output_text(result) == ""
    end
  end

  describe "ask_zhang 持有者遍历" do
    test "自己持有", %{lingshe: cfg} do
      owner = %{kind: :asker, name: "测试玩家"}
      result = GiveItem.run(conn(), cfg, data(owner))

      assert output_text(result) =~ "灵蛇杖不是在你的手中么，怎么反而来找我呢？"
    end

    test "非角色持有（借出/容器）", %{lingshe: cfg} do
      owner = %{kind: :object, name: "木箱"}
      result = GiveItem.run(conn(), cfg, data(owner))

      assert output_text(result) =~ "我已经把灵蛇杖借出去了。"
    end

    test "师父的弟子持有 → 指路文案", %{lingshe: cfg} do
      owner = %{
        kind: :character,
        name: "欧阳克",
        family: "欧阳世家",
        master_id: "npc:ouyangfeng"
      }

      result = GiveItem.run(conn(), cfg, data(owner))
      assert output_text(result) =~ "灵蛇杖现在在欧阳克手中，你要想用就去找他吧。"
    end

    test "同门但非本师弟子 → 取回文案", %{lingshe: cfg} do
      owner = %{
        kind: :character,
        name: "欧阳克",
        family: "欧阳世家",
        master_id: "npc:other"
      }

      result = GiveItem.run(conn(), cfg, data(owner))
      assert output_text(result) =~ "灵蛇杖现在落在欧阳克手中，你去把它找回来吧。"
    end
  end

  describe "ask_shenshe 900 秒冷却" do
    test "上次领取在 900 秒内 → 拒绝", %{shenshe: cfg} do
      now = System.system_time(:second)
      result = GiveItem.run(conn(temp: %{"ask_shenshe" => now - 100}), cfg, data())

      assert output_text(result) =~ "我不是刚刚给你一条吗？你怎么还要？"
    end

    test "上次领取已超过 900 秒 → 不触发冷却门", %{shenshe: cfg} do
      now = System.system_time(:second)
      result = GiveItem.run(conn(temp: %{"ask_shenshe" => now - 901}), cfg, data())

      refute output_text(result) =~ "我不是刚刚给你一条吗？"
    end
  end
end
