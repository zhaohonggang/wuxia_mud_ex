defmodule Kantele.World.ApplyItemMetaTest do
  @moduledoc """
  #1850：loader 必须把 LPC apply 相关的 UCL 字段带进 Item.Meta。
  """

  use ExUnit.Case, async: true

  alias Kantele.World.Loader

  test "膏药 can_be_applied / apply_text" do
    data = %{
      name: "膏药",
      description: "看上去很奇怪的一副膏药，半边红半边黑。",
      meta: %{
        can_be_applied: "true",
        apply_text: "你撕开药封来，只见一张纸上有个明目，曰：“去清复明膏药”。\n"
      }
    }

    {_key, item} = Loader.parse_item(%{id: "beijing"}, "yao1", data, %{})

    assert item.meta.can_be_applied == true
    assert item.meta.apply_text == "你撕开药封来，只见一张纸上有个明目，曰：“去清复明膏药”。\n"
  end

  test "烟雾弹私有 add_action 与 can_apply_for_wimpy" do
    data = %{
      name: "烟雾弹",
      description: "一颗特制的烟雾弹。",
      aliases: ["yanwu dan", "yanwu", "dan"],
      can_apply_for_wimpy: "true",
      actions: [%{verb: "apply", handler: "do_apply_yanwu"}],
      meta: %{can_apply_for_wimpy: "true"}
    }

    {_key, item} = Loader.parse_item(%{id: "clone_lib"}, "yanwu", data, %{})

    assert item.meta.actions == [%{verb: "apply", handler: "do_apply_yanwu"}]
    assert item.meta.can_apply_for_wimpy == true
    assert item.meta.aliases == ["yanwu dan", "yanwu", "dan"]
  end

  test "麝香粉是独立的 clone_lib 物品，不与药材麝香混淆" do
    data = %{
      name: "麝香粉",
      description: "一包散发出异香的药粉。",
      aliases: ["shexiang fen"],
      actions: [%{verb: "apply", handler: "do_apply_shexiang"}]
    }

    {key, item} = Loader.parse_item(%{id: "clone_lib"}, "shexiang_fen", data, %{})

    assert key == "shexiang_fen"
    assert item.id == "clone_lib:shexiang_fen"
    assert item.meta.actions == [%{verb: "apply", handler: "do_apply_shexiang"}]
  end
end
