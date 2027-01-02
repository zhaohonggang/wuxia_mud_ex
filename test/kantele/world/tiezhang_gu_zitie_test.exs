defmodule Kantele.World.TiezhangGuZitieTest do
  @moduledoc """
  UG-05 GAP #926 定向测试：顾炎武 `ask_jiannan`（`d/tiezhang/npc/gu.c:73-87`）
  的逐字广播顺序与 message_vision 文案。
  
  LPC 原序：say(intro，含两个内嵌换行) → `command("look <id>")` →
  say(看来 + RANK_D 敬称 + 赠帖) → 发字帖 →
  `message_vision("$N交给$n一幅字帖。\\n", me, ob)`；两段都 `command("say")`，
  没有 LPC `write`，故不可私发返回值。重复问同样是 `command("say")`。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.{PlayerMeta, Stats, Vitals}
  alias Kantele.World.InquiryHandlers.GiveItem
  alias Kantele.World.Items
  alias Kantele.World.Loader

  setup_all do
    world = Kantele.World.TestWorld.load()
    zone = Enum.find(world.zones, &(&1.id == "tiezhang"))
    gu = Map.get(zone.characters || %{}, :gu) || raise "顾炎武 not found"

    case Items.start_link(name: Items) do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> :ok
    end

    zitie = Enum.find(world.items, &(&1.id == "tiezhang:zitie")) || raise "字帖 not found"
    Items.put(zitie.id, zitie)

    %{config: gu.meta.inquiries["上官剑南"] || raise("上官剑南 inquiry not found")}
  end

  defp conn(inventory \\ []) do
    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "tiezhang:gu_room",
        inventory: inventory,
        meta: %PlayerMeta{
          vitals: %Vitals{qi: 100},
          stats: %Stats{},
          env: %{gender: "男性", age: 20}
        }
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp data do
    %{
      asker_id: "player:test",
      asker_name: "测试玩家",
      npc_id: "npc:gu",
      npc_name: "顾炎武",
      npc_pid: self(),
      npc_room_id: "tiezhang:gu_room"
    }
  end

  # Conn.publish_message/5 cons 到表头，故 LPC 输出顺序要 reverse 才是正序。
  defp broadcast_texts(conn) do
    conn.private.channel_changes
    |> Enum.map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.reject(&(&1 == ""))
    |> Enum.reverse()
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %Conn.Text{data: text} -> text
      %Conn.EventText{text: %Conn.Text{data: text}} -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  test "UCL 逐字回填 LPC 三段广播 + 自定义 vision + 静默返回值", %{config: config} do
    assert config["kind"] == "give_item"
    assert config["item"] == "tiezhang:zitie"
    assert config["vision_name"] == "顾炎武"
    assert config["npc_say_intro"] =~ "多行侠{nl}义之事，不过数年声势大振"
    assert config["npc_say_intro"] =~ "只是后来忽{nl}然消声匿迹"
    assert config["npc_look_msg"] == "{npc}看了看{name}。{nl}"
    assert config["npc_say"] =~ "看来{respect}也是我辈中人"
    assert config["give_vision"] == "{npc}交给{name}一幅字帖。{nl}"
    assert config["silent_success"] in [true, "true"]
    assert config["already_npc_say"] in [true, "true"]
    assert config["plain_already"] in [true, "true"]
  end

  test "首次问询：say → look → say → 字帖 message_vision，且不私发返回值", %{config: config} do
    result = GiveItem.run(conn(), config, data())
    texts = broadcast_texts(result)

    assert length(texts) == 4

    assert Enum.at(texts, 0) ==
             "顾炎武说道：这位上官帮主乃是一位侠义之士，铁掌帮自他接任后，力加整顿，多行侠\n" <>
               "义之事，不过数年声势大振，在江湖上侵寻已可以与北方的丐帮分庭抗礼了。只是后来忽\n" <>
               "然消声匿迹，不知所踪了。看来想找到武穆遗书，必先找到上官帮主才行！\n"

    assert Enum.at(texts, 1) == "{npc}看了看测试玩家。\n"

    assert Enum.at(texts, 2) ==
             "顾炎武说道：看来壮士也是我辈中人，老朽这里有一幅字帖送给你，" <>
               "希望能不忘驱除胡虏，还我河山的志向！\n"

    assert Enum.at(texts, 3) == "顾炎武交给测试玩家一幅字帖。\n"

    assert output_text(result) == ""

    character = result.private.update_character || result.character
    assert Enum.any?(character.inventory, &(&1.item_id == "tiezhang:zitie"))
  end

  test "重复问询：LPC command(say) 广播已持有文案，不私发", %{config: config} do
    instance = %Kalevala.World.Item.Instance{id: "inst:zitie", item_id: "tiezhang:zitie"}
    result = GiveItem.run(conn([instance]), config, data())

    assert broadcast_texts(result) == ["顾炎武说道：我不是已经告诉你了么，怎么还问？\n"]
    assert output_text(result) == ""
  end
end
