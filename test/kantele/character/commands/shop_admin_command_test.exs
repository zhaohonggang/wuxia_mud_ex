defmodule Kantele.Character.ShopAdminCommandTest do
  # 受监督的 Shop pid 跨测试常驻：Sandbox.allow 对同一 pid 二次调用返回
  # {:already, :allowed}，两种返回值都表示共享连接已生效。
  defp allow_shop_sandbox(pid) do
    case Ecto.Adapters.SQL.Sandbox.allow(ExVenture.Repo, self(), pid) do
      :ok -> :ok
      {:already, :allowed} -> :ok
    end
  end

  @moduledoc """
  #5 S6：LPC `cmds/usr/shop.c` 巫师店铺管理 + `list_shop`
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Character
  alias Kalevala.Character.Conn
  alias Kantele.Character.ShopAdminCommand
  alias Kantele.Economy.Shop

  setup do
    pid = Process.whereis(Shop)
    assert is_pid(pid)
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(ExVenture.Repo)
    :ok = allow_shop_sandbox(pid)
    :ok = Shop.clear_cache!()
    assert {:ok, _} = Shop.get_shop("yangzhou_shop")

    on_exit(fn -> :ok end)

    :ok
  end

  defp wizard do
    %Character{
      id: "wiz",
      name: "巫师",
      pid: self(),
      room_id: "wizard:hall",
      attributes: %{"wiz_level" => 1},
      meta: %Kantele.Character.PlayerMeta{
        env: %{},
        vitals: %Kantele.Character.Vitals{qi: 100, max_qi: 100, jing: 100, max_jing: 100},
        stats: %Kantele.Character.Stats{str: 10, int: 10, con: 10, dex: 10}
      }
    }
  end

  defp mortal do
    %{wizard() | name: "凡人", attributes: %{}}
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  test "shop open 扬州 / close 扬州（LPC city id 寻址）" do
    assert {:ok, _} = Shop.update_shop("yangzhou_shop", %{shop_type: 0})
    result = ShopAdminCommand.run(build_conn(wizard()), %{"rest" => "open 扬州"})
    assert String.contains?(output_text(result), "扬州店铺成功开放")
    assert {:ok, shop} = Shop.get_shop("yangzhou_shop")
    assert shop.shop_type == 1

    result = ShopAdminCommand.run(build_conn(wizard()), %{"rest" => "close 扬州"})
    assert String.contains?(output_text(result), "扬州店铺成功关闭")
    assert {:ok, shop} = Shop.get_shop("yangzhou_shop")
    assert shop.shop_type == 0
  end

  test "shop reset 扬州 清空 owner/goods/invite/ban/balance/waiter" do
    assert {:ok, _} =
             Shop.update_shop("yangzhou_shop", %{
               shop_type: 1,
               owner_id: "张三",
               goods: %{"liuxi:changjian" => %{price: 1, num: 1}},
               invite: %{"李四" => 9},
               ban: ["王五"],
               balance: 500,
               waiter: %{name: "阿福"}
             })

    result = ShopAdminCommand.run(build_conn(wizard()), %{"rest" => "reset 扬州"})
    assert String.contains?(output_text(result), "扬州店铺成功初始化")

    assert {:ok, shop} = Shop.get_shop("yangzhou_shop")
    assert shop.shop_type == 0
    assert shop.owner_id == Shop.void_shop()
    assert shop.goods == %{}
    assert shop.invite == %{}
    assert shop.ban == []
    assert shop.balance == 0
    assert shop.waiter == %{}
  end

  test "shop owner 扬州 张三" do
    result = ShopAdminCommand.run(build_conn(wizard()), %{"rest" => "owner 扬州 张三"})
    assert String.contains?(output_text(result), "扬州店铺店主修改完毕")
    assert {:ok, shop} = Shop.get_shop("yangzhou_shop")
    assert shop.owner_id == "张三"
  end

  test "非巫师被拒" do
    result = ShopAdminCommand.run(build_conn(mortal()), %{"rest" => "open 扬州"})
    assert String.contains?(output_text(result), "你没有权力使用店铺管理指令")
    assert {:ok, shop} = Shop.get_shop("yangzhou_shop")
    assert shop.shop_type == 0
  end

  test "不存在的店铺" do
    result = ShopAdminCommand.run(build_conn(wizard()), %{"rest" => "open 月球"})
    assert String.contains?(output_text(result), "月球店铺并不存在")
  end

  test "shop list / listshop 列出 15 家店铺" do
    result = ShopAdminCommand.run(build_conn(mortal()), %{"rest" => "list"})
    text = output_text(result)
    assert String.contains?(text, "当前江湖的店铺列表如下")
    assert String.contains?(text, "通天阁[扬州]")
    assert String.contains?(text, "总共有15家店铺")

    assert output_text(ShopAdminCommand.run(build_conn(mortal()), %{})) =~ "当前江湖的店铺列表如下"
  end
end
