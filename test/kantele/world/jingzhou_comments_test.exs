defmodule Kantele.World.JingzhouCommentsTest do
  @moduledoc """
  #59 jingzhou valid_leave vetoes 回归测试。

  覆盖：
  - jzyamen south：衙役 ya yi 守门（flat deny）
  - kedian up：店小二检查 rent_paid（条件拦截）
  - lcmen east：官兵 guan bing 守门（flat deny）
  - shikuang1 southdown/northeast：炸山雷管 zha/山（条件拦截）
  - shikuang2 southdown/northeast/northup：炸山雷管 zha/山（条件拦截）
  - wanghouse north：家丁 jia ding 守门（flat deny）
  - ymzhengting east：凌翰林 ling tuisi 守门（flat deny）
  - huayuan west/east：管家 guan jia 守门（flat deny）
  - huayuan all dirs：未喝金波旬花 jinboxunhua 头晕（条件拦截）
  """

  use ExUnit.Case, async: false

  alias Kantele.World.Room

  @handler Kalevala.World.Room.Callbacks.Kantele.World.Room

  @jzyamen "jingzhou:jzyamen"
  @kedian "jingzhou:kedian"
  @lcmen "jingzhou:lcmen"
  @shikuang1 "jingzhou:shikuang1"
  @shikuang2 "jingzhou:shikuang2"
  @wanghouse "jingzhou:wanghouse"
  @ymzhengting "jingzhou:ymzhengting"
  @huayuan "jingzhou:huayuan"

  # ---- 工具 ------------------------------------------------------------

  defp player(temp \\ %{}) do
    %{name: "测试玩家", meta: %{temp: temp}}
  end

  defp guarder(name, aliases) do
    %{name: name, meta: %{aliases: aliases}}
  end

  defp veto(room, context, character, dir) do
    @handler.check_exit_vetoes(room, context, character, dir)
  end

  # ---- jzyamen south：衙役守门 ------------------------------------------

  describe "jzyamen south" do
    test "无衙役放行" do
      room = %Room{id: @jzyamen, exit_vetoes: []}
      context = %{characters: []}
      assert :allow = veto(room, context, player(), "south")
    end

    test "衙役在场拦截" do
      ya = guarder("衙役", ["ya yi"])
      room = %Room{id: @jzyamen, exit_vetoes: []}
      context = %{characters: [ya]}

      assert {:deny, "衙役齐声喝道：威……武……\n"} = veto(room, context, player(), "south")
    end

    test "其他方向放行" do
      ya = guarder("衙役", ["ya yi"])
      room = %Room{id: @jzyamen, exit_vetoes: []}
      context = %{characters: [ya]}

      assert :allow = veto(room, context, player(), "east")
    end
  end

  # ---- kedian up：店小二检查 rent_paid ----------------------------------

  describe "kedian up" do
    test "已付租金放行" do
      room = %Room{id: @kedian, exit_vetoes: []}
      context = %{characters: []}
      assert :allow = veto(room, context, player(%{"rent_paid" => true}), "up")
    end

    test "未付租金拦截" do
      room = %Room{id: @kedian, exit_vetoes: []}
      context = %{characters: []}

      assert {:deny, "店小二一下挡在楼梯前，白眼一翻：怎麽着，想白住啊！\n"} = veto(room, context, player(%{}), "up")
    end

    test "其他方向放行" do
      room = %Room{id: @kedian, exit_vetoes: []}
      context = %{characters: []}

      assert :allow = veto(room, context, player(%{}), "south")
    end
  end

  # ---- lcmen east：官兵守门 ---------------------------------------------

  describe "lcmen east" do
    test "无官兵放行" do
      room = %Room{id: @lcmen, exit_vetoes: []}
      context = %{characters: []}
      assert :allow = veto(room, context, player(), "east")
    end

    test "官兵在场拦截" do
      bing = guarder("官兵", ["guan bing"])
      room = %Room{id: @lcmen, exit_vetoes: []}
      context = %{characters: [bing]}

      assert {:deny, "官兵一把拦住你，骂道：粮仓重地，岂是你们这些泥腿子随便来得的？\n"} = veto(room, context, player(), "east")
    end

    test "其他方向放行" do
      bing = guarder("官兵", ["guan bing"])
      room = %Room{id: @lcmen, exit_vetoes: []}
      context = %{characters: [bing]}

      assert :allow = veto(room, context, player(), "south")
    end
  end

  # ---- shikuang1 southdown/northeast：炸山雷管 --------------------------

  describe "shikuang1 southdown/northeast" do
    test "未炸山放行" do
      room = %Room{id: @shikuang1, exit_vetoes: []}
      context = %{characters: []}
      assert :allow = veto(room, context, player(%{}), "southdown")
      assert :allow = veto(room, context, player(%{}), "northeast")
    end

    test "已炸山 zha/山=1 拦截" do
      room = %Room{id: @shikuang1, exit_vetoes: []}
      context = %{characters: []}

      for dir <- ["southdown", "northeast"] do
        assert {:deny, "你的雷管还插在那里，想留下来害人吗？\n"} =
                 veto(room, context, player(%{"zha/山" => "1"}), dir)
      end
    end
  end

  # ---- shikuang2 southdown/northeast/northup：炸山雷管 ------------------

  describe "shikuang2 southdown/northeast/northup" do
    test "未炸山放行" do
      room = %Room{id: @shikuang2, exit_vetoes: []}
      context = %{characters: []}
      assert :allow = veto(room, context, player(%{}), "southdown")
      assert :allow = veto(room, context, player(%{}), "northeast")
      assert :allow = veto(room, context, player(%{}), "northup")
    end

    test "已炸山 zha/山=1 拦截" do
      room = %Room{id: @shikuang2, exit_vetoes: []}
      context = %{characters: []}

      for dir <- ["southdown", "northeast", "northup"] do
        assert {:deny, "你的雷管还插在那里，想留下来害人吗？\n"} =
                 veto(room, context, player(%{"zha/山" => "1"}), dir)
      end
    end
  end

  # ---- wanghouse north：家丁守门 ----------------------------------------

  describe "wanghouse north" do
    test "无家丁放行" do
      room = %Room{id: @wanghouse, exit_vetoes: []}
      context = %{characters: []}
      assert :allow = veto(room, context, player(), "north")
    end

    test "家丁在场拦截" do
      ding = guarder("家丁", ["jia ding"])
      room = %Room{id: @wanghouse, exit_vetoes: []}
      context = %{characters: [ding]}

      assert {:deny, "家丁拦住你骂道：什么东西，居然连万老爷的府邸都敢乱闯！\n"} = veto(room, context, player(), "north")
    end

    test "其他方向放行" do
      ding = guarder("家丁", ["jia ding"])
      room = %Room{id: @wanghouse, exit_vetoes: []}
      context = %{characters: [ding]}

      assert :allow = veto(room, context, player(), "south")
    end
  end

  # ---- ymzhengting east：凌翰林守门 -------------------------------------

  describe "ymzhengting east" do
    test "无凌翰林放行" do
      room = %Room{id: @ymzhengting, exit_vetoes: []}
      context = %{characters: []}
      assert :allow = veto(room, context, player(), "east")
    end

    test "凌翰林在场拦截" do
      ling = guarder("凌翰林", ["ling tuisi"])
      room = %Room{id: @ymzhengting, exit_vetoes: []}
      context = %{characters: [ling]}

      assert {:deny, "凌翰林挡住了你：请勿入牢房。\n"} = veto(room, context, player(), "east")
    end

    test "其他方向放行" do
      ling = guarder("凌翰林", ["ling tuisi"])
      room = %Room{id: @ymzhengting, exit_vetoes: []}
      context = %{characters: [ling]}

      assert :allow = veto(room, context, player(), "south")
    end
  end

  # ---- huayuan west/east：管家守门 --------------------------------------

  describe "huayuan west/east" do
    test "无管家放行（已喝金波旬花）" do
      room = %Room{id: @huayuan, exit_vetoes: []}
      context = %{characters: []}
      assert :allow = veto(room, context, player(%{"jinboxunhua" => true}), "west")
      assert :allow = veto(room, context, player(%{"jinboxunhua" => true}), "east")
    end

    test "管家在场拦截 west/east" do
      jia = guarder("管家", ["guan jia"])
      room = %Room{id: @huayuan, exit_vetoes: []}
      context = %{characters: [jia]}

      for dir <- ["west", "east"] do
        assert {:deny, "管家挡住了你：请勿入内宅。\n"} = veto(room, context, player(), dir)
      end
    end

    test "其他方向（south/north）不受管家限制" do
      jia = guarder("管家", ["guan jia"])
      room = %Room{id: @huayuan, exit_vetoes: []}
      context = %{characters: [jia]}

      assert :allow = veto(room, context, player(%{"jinboxunhua" => true}), "south")
      assert :allow = veto(room, context, player(%{"jinboxunhua" => true}), "north")
    end
  end

  # ---- huayuan all dirs：花园头晕 ---------------------------------------

  describe "huayuan dizzy" do
    test "已喝金波旬花放行" do
      room = %Room{id: @huayuan, exit_vetoes: []}
      context = %{characters: []}
      assert :allow = veto(room, context, player(%{"jinboxunhua" => true}), "south")
    end

    test "未喝金波旬花头晕拦截" do
      room = %Room{id: @huayuan, exit_vetoes: []}
      context = %{characters: []}

      for dir <- ["south", "north", "east", "west"] do
        assert {:deny, "你突然头晕目旋摔倒在地。\n"} = veto(room, context, player(%{}), dir)
      end
    end
  end
end
