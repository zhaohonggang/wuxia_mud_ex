defmodule Kantele.Combat.AhinfoTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest
  import Kalevala.Character.Conn

  alias Kantele.Character.Combat
  alias Kantele.Combat.Broadcast

  defp build_character() do
    %Kalevala.Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: "liuxi:lianwuchang",
      meta: %Kantele.Character.PlayerMeta{
        vitals: Kantele.Character.Vitals.new(),
        stats: Kantele.Character.Stats.new(),
        combat: Combat.new()
      }
    }
  end

  defp conn_for(character) do
    build_conn(character)
  end

  # Broadcast.publish 走房间频道，测试从 channel_changes 提取发布的文本
  defp published_texts(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn change ->
      match?({:publish, _, %Kalevala.Event{topic: Kalevala.Event.Message}, _, _}, change)
    end)
    |> Enum.map(fn {:publish, _channel, event, _opts, _error} ->
      event.data.text
    end)
  end

  defp put_ahinfo_on_conn(conn, text) do
    character = character(conn)
    combat = Combat.put_ahinfo(character.meta.combat, text)
    character = %{character | meta: %{character.meta | combat: combat}}
    put_character(conn, character)
  end

  test "ahinfo 为空时 publish 不追加额外文本" do
    character = build_character()
    conn = conn_for(character)

    conn = Broadcast.publish(conn, "$n 发起了攻击。\n", n1: "张三", n2: "李四")

    texts = published_texts(conn)
    assert hd(texts) == "李四 发起了攻击。\n"
    # ahinfo 应保持为空
    assert character(conn).meta.combat.ahinfo == ""
  end

  test "publish 自动拼接 ahinfo 并清空缓冲区" do
    character = build_character()
    conn = conn_for(character)

    # 模拟 weapon->hit_ob 向 ahinfo 写入特殊文案
    conn = put_ahinfo_on_conn(conn, "毒素发作！\n")
    assert character(conn).meta.combat.ahinfo == "毒素发作！\n"

    conn = Broadcast.publish(conn, "$n 发起了攻击。\n", n1: "张三", n2: "李四")

    # ahinfo 应被拼接到文本末尾（$n 被插值为 n2="李四"）
    texts = published_texts(conn)
    assert hd(texts) == "李四 发起了攻击。\n毒素发作！\n"
    # ahinfo 应在拼接后清空
    assert character(conn).meta.combat.ahinfo == ""
  end

  test "多次 put_ahinfo 累积，publish 一次性拼接后清空" do
    character = build_character()
    conn = conn_for(character)

    conn = put_ahinfo_on_conn(conn, "毒素发作！\n")
    conn = put_ahinfo_on_conn(conn, "断肠草发作！\n")

    assert character(conn).meta.combat.ahinfo == "毒素发作！\n断肠草发作！\n"

    conn = Broadcast.publish(conn, "$n 发起了攻击。\n", n1: "张三", n2: "李四")

    texts = published_texts(conn)
    assert hd(texts) == "李四 发起了攻击。\n毒素发作！\n断肠草发作！\n"
    assert character(conn).meta.combat.ahinfo == ""
  end

  test "连续两次 publish，第二次不应重复上一次的 ahinfo" do
    character = build_character()
    conn = conn_for(character)

    conn = put_ahinfo_on_conn(conn, "剧毒发作！\n")
    conn = Broadcast.publish(conn, "第一次攻击。\n", n1: "张三", n2: "李四")

    texts = published_texts(conn)
    assert hd(texts) == "第一次攻击。\n剧毒发作！\n"
    assert character(conn).meta.combat.ahinfo == ""

    # 第二次 publish，ahinfo 已为空，不应有额外文本
    conn = Broadcast.publish(conn, "第二次攻击。\n", n1: "张三", n2: "李四")

    texts = published_texts(conn)
    # channel_changes 是预pend 的，最新的在头部；先逆序得到时间顺序
    texts = Enum.reverse(texts)
    assert length(texts) == 2
    assert hd(texts) == "第一次攻击。\n剧毒发作！\n"
    assert List.last(texts) == "第二次攻击。\n"
    assert character(conn).meta.combat.ahinfo == ""
  end
end
