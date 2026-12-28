defmodule Kantele.World.KaifengCommentsTest do
  @moduledoc """
  #59 kaifeng valid_leave guard vetoes 回归测试。

  覆盖：
  - hh_damen north：杨成协/蒋四根守门（调用 Guarder.permit_pass）
  - hh_xiaozhu down：余鱼同守门（调用 Guarder.permit_pass）
  - hh_zhengting east/west/north：文泰来守门（调用 Guarder.permit_pass）
  - kaifeng west：张龙/赵虎 flat deny（不调用 permit_pass）
  """

  use ExUnit.Case, async: false

  alias Kantele.World.Room

  @handler Kalevala.World.Room.Callbacks.Kantele.World.Room

  @hh_damen "kaifeng:hh_damen"
  @hh_xiaozhu "kaifeng:hh_xiaozhu"
  @hh_zhengting "kaifeng:hh_zhengting"
  @kaifeng "kaifeng:kaifeng"

  # ---- 工具 ------------------------------------------------------------

  defp player(family \\ nil) do
    %{name: "测试玩家", meta: %{family: family}}
  end

  defp guarder(name, aliases) do
    %{name: name, meta: %{aliases: aliases}}
  end

  defp veto(room, context, character, dir) do
    @handler.check_exit_vetoes(room, context, character, dir)
  end

  # ---- hh_damen north：杨成协/蒋四根守门 ------------------------------

  describe "hh_damen north" do
    test "无守卫放行" do
      room = %Room{id: @hh_damen, exit_vetoes: []}
      context = %{characters: []}
      assert :allow = veto(room, context, player(), "north")
    end

    test "非红花会门派，杨成协在场拦截" do
      yang = guarder("杨成协", ["yang chengxie"])
      room = %Room{id: @hh_damen, exit_vetoes: []}
      context = %{characters: [yang]}

      assert {:deny, "对不起，不是我们红花会的人不得入内！"} = veto(room, context, player(), "north")
    end

    test "非红花会门派，蒋四根在场拦截" do
      jiang = guarder("蒋四根", ["jiang sigen"])
      room = %Room{id: @hh_damen, exit_vetoes: []}
      context = %{characters: [jiang]}

      assert {:deny, "对不起，不是我们红花会的人不得入内！"} = veto(room, context, player(), "north")
    end

    test "红花会门派放行" do
      yang = guarder("杨成协", ["yang chengxie"])
      room = %Room{id: @hh_damen, exit_vetoes: []}
      context = %{characters: [yang]}

      member = player(%{name: "红花会"})
      assert :allow = veto(room, context, member, "north")
    end

    test "其他方向放行" do
      yang = guarder("杨成协", ["yang chengxie"])
      room = %Room{id: @hh_damen, exit_vetoes: []}
      context = %{characters: [yang]}

      assert :allow = veto(room, context, player(), "south")
    end
  end

  # ---- hh_xiaozhu down：余鱼同守门 -------------------------------------

  describe "hh_xiaozhu down" do
    test "无余鱼同放行" do
      room = %Room{id: @hh_xiaozhu, exit_vetoes: []}
      context = %{characters: []}
      assert :allow = veto(room, context, player(), "down")
    end

    test "非红花会门派，余鱼同在场拦截" do
      yu = guarder("余鱼同", ["yu yutong"])
      room = %Room{id: @hh_xiaozhu, exit_vetoes: []}
      context = %{characters: [yu]}

      assert {:deny, "对不起，不是我们红花会的人不得入内！"} = veto(room, context, player(), "down")
    end

    test "红花会门派放行" do
      yu = guarder("余鱼同", ["yu yutong"])
      room = %Room{id: @hh_xiaozhu, exit_vetoes: []}
      context = %{characters: [yu]}

      member = player(%{name: "红花会"})
      assert :allow = veto(room, context, member, "down")
    end

    test "其他方向放行" do
      yu = guarder("余鱼同", ["yu yutong"])
      room = %Room{id: @hh_xiaozhu, exit_vetoes: []}
      context = %{characters: [yu]}

      assert :allow = veto(room, context, player(), "south")
    end
  end

  # ---- hh_zhengting east/west/north：文泰来守门 -----------------------

  describe "hh_zhengting east/west/north" do
    test "无文泰来放行" do
      room = %Room{id: @hh_zhengting, exit_vetoes: []}
      context = %{characters: []}
      assert :allow = veto(room, context, player(), "east")
    end

    test "非红花会门派，文泰来在场，东/西/北均拦截" do
      wen = guarder("文泰来", ["wen tailai"])
      room = %Room{id: @hh_zhengting, exit_vetoes: []}
      context = %{characters: [wen]}

      for dir <- ["east", "west", "north"] do
        assert {:deny, "对不起，不是我们红花会的人不得入内！"} = veto(room, context, player(), dir)
      end
    end

    test "红花会门派放行" do
      wen = guarder("文泰来", ["wen tailai"])
      room = %Room{id: @hh_zhengting, exit_vetoes: []}
      context = %{characters: [wen]}

      member = player(%{name: "红花会"})
      assert :allow = veto(room, context, member, "east")
    end

    test "south 方向不受文泰来守门限制" do
      wen = guarder("文泰来", ["wen tailai"])
      room = %Room{id: @hh_zhengting, exit_vetoes: []}
      context = %{characters: [wen]}

      assert :allow = veto(room, context, player(), "south")
    end
  end

  # ---- kaifeng west：张龙/赵虎 flat deny ------------------------------

  describe "kaifeng west" do
    test "无张龙赵虎放行" do
      room = %Room{id: @kaifeng, exit_vetoes: []}
      context = %{characters: []}
      assert :allow = veto(room, context, player(), "west")
    end

    test "张龙在场且存活，flat deny" do
      zhang = guarder("张龙", ["zhang long"])
      room = %Room{id: @kaifeng, exit_vetoes: []}
      context = %{characters: [zhang]}

      assert {:deny, "张龙一把拦住你，喝道：衙门重地，怎由闲杂人等随便进出。\n"} = veto(room, context, player(), "west")
    end

    test "赵虎在场且存活，flat deny" do
      zhao = guarder("赵虎", ["zhao hu"])
      room = %Room{id: @kaifeng, exit_vetoes: []}
      context = %{characters: [zhao]}

      assert {:deny, "赵虎一把拦住你，喝道：衙门重地，怎由闲杂人等随便进出。\n"} = veto(room, context, player(), "west")
    end

    test "其他方向放行" do
      zhang = guarder("张龙", ["zhang long"])
      room = %Room{id: @kaifeng, exit_vetoes: []}
      context = %{characters: [zhang]}

      assert :allow = veto(room, context, player(), "east")
    end
  end
end
