defmodule Kantele.World.ItemActions.ConvertBianTest do
  @moduledoc """
  灵蛇杖/蛇杖 `bian` 动作单测（#52 按 LPC 逐条核对）。

  覆盖：参数守门（`shezhang`/`staff`/`zhang` 之外 return 0）、门派守门、
  精力守门、随身携带法杖守门、驯兽术失败（发疯 + 扣 95 精力且保杖）、
  未知 handler 落空。成功 spawn 路径在集成测试中验证。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kalevala.World.Item
  alias Kalevala.World.Item.Instance

  alias Kantele.World.ItemActions.ConvertBian

  defp staff(handler, item_id \\ "baituo:lingshezhang", name \\ "灵蛇杖") do
    %Item{
      id: item_id,
      name: name,
      meta: %{
        actions: [%{verb: "bian", handler: handler}],
        damage: 180,
        skill_type: "staff"
      }
    }
  end

  defp instance(item) do
    %Instance{id: "inst-1", item_id: item.id, item: item}
  end

  defp conn(opts \\ []) do
    item = staff(opts[:handler] || "convert_lingshe", opts[:item_id] || "baituo:lingshezhang")
    inst = instance(item)

    character = %Kalevala.Character{
      name: "玩家",
      room_id: "baituo:xiaoyuan",
      meta: %{
        family: Keyword.get(opts, :family, %{name: "丐帮"}),
        stats: %Kantele.Character.Stats{skills: %{"training" => Keyword.get(opts, :training, 10)}},
        vitals: %Kantele.Character.Vitals{jing: Keyword.get(opts, :jing, 50)}
      },
      inventory: if(Keyword.get(opts, :carry, true), do: [inst], else: [])
    }

    %Conn{
      character: character,
      private: %Conn.Private{
        room: %Kantele.World.Room{id: "baituo:xiaoyuan"},
        channel_changes: []
      },
      output: []
    }
  end

  defp params(handler, item, trailing \\ "shezhang") do
    %{
      verb: "bian",
      trailing: trailing,
      room_id: "baituo:xiaoyuan",
      item: item,
      instance: instance(item),
      handler: handler
    }
  end

  defp out_text(conn), do: conn.output |> Enum.map(& &1.data) |> Enum.join()

  defp channel_text(conn) do
    (conn.private.channel_changes || [])
    |> Enum.flat_map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: t}}, _opts, _error} -> [t]
      _ -> []
    end)
    |> Enum.join("")
  end

  describe "守门分支（notify_fail 文案）" do
    test "参数非 shezhang/staff/zhang → :not_handled（LPC return 0）" do
      c = conn(family: %{name: "丐帮"})

      assert ConvertBian.run(c, params("convert_lingshe", staff("convert_lingshe"), "lingshe")) ==
               :not_handled
    end

    test "非欧阳世家 → 你不能化杖为蛇。" do
      c = conn(family: %{name: "丐帮"})
      c2 = ConvertBian.run(c, params("convert_lingshe", staff("convert_lingshe")))

      refute c2 == :not_handled
      assert String.contains?(out_text(c2), "你不能化杖为蛇。")
    end

    test "无门派 → 你不能化杖为蛇。" do
      c = conn(family: nil)
      c2 = ConvertBian.run(c, params("convert_lingshe", staff("convert_lingshe")))

      refute c2 == :not_handled
      assert String.contains?(out_text(c2), "你不能化杖为蛇。")
    end

    test "jing 不足 → 你的精力不够。" do
      c = conn(family: %{name: "欧阳世家"}, jing: 50)
      c2 = ConvertBian.run(c, params("convert_lingshe", staff("convert_lingshe")))

      refute c2 == :not_handled
      assert String.contains?(out_text(c2), "你的精力不够。")
    end

    test "未携带灵蛇杖/蛇杖 → 你身上没有X杖。" do
      c = conn(family: %{name: "欧阳世家"}, jing: 200, carry: false)
      c2 = ConvertBian.run(c, params("convert_lingshe", staff("convert_lingshe")))
      assert String.contains?(out_text(c2), "你身上没有灵蛇杖。")

      c3 =
        conn(
          family: %{name: "欧阳世家"},
          jing: 200,
          carry: false,
          handler: "convert_snake",
          item_id: "baituo:shezhang"
        )

      c4 =
        ConvertBian.run(
          c3,
          params("convert_snake", staff("convert_snake", "baituo:shezhang", "蛇杖"))
        )

      assert String.contains?(out_text(c4), "你身上没有蛇杖。")
    end

    test "灵蛇杖 training 不足（<70）→ 发疯广播 + 扣 95 精力且保杖" do
      c = conn(family: %{name: "欧阳世家"}, jing: 200, training: 10)
      c2 = ConvertBian.run(c, params("convert_lingshe", staff("convert_lingshe")))

      refute c2 == :not_handled
      assert String.contains?(channel_text(c2), "手握灵蛇杖手舞足蹈，好像发疯一般")
      assert c2.private.update_character.meta.vitals.jing == 105
      assert length(c2.private.update_character.inventory) == 1
    end

    test "蛇杖 training=0 → random(0)<20 → 发疯广播 + 扣 95 精力且保杖" do
      c =
        conn(
          family: %{name: "欧阳世家"},
          jing: 200,
          training: 0,
          handler: "convert_snake",
          item_id: "baituo:shezhang"
        )

      c2 =
        ConvertBian.run(
          c,
          params("convert_snake", staff("convert_snake", "baituo:shezhang", "蛇杖"))
        )

      refute c2 == :not_handled
      assert String.contains?(channel_text(c2), "手握蛇杖手舞足蹈，好像发疯一般")
      assert c2.private.update_character.meta.vitals.jing == 105
      assert length(c2.private.update_character.inventory) == 1
    end
  end

  describe "落空分支" do
    test "未知 handler → :not_handled，不输出" do
      c = conn(family: %{name: "欧阳世家"}, jing: 200)

      c2 =
        ConvertBian.run(c, %{
          verb: "bian",
          trailing: "shezhang",
          room_id: "baituo:xiaoyuan",
          item: staff("convert_lingshe"),
          instance: instance(staff("convert_lingshe")),
          handler: "unknown_handler"
        })

      assert c2 == :not_handled
    end
  end
end
