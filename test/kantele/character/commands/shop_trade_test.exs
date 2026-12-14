defmodule Kantele.Character.ShopTradeTest do
  # 受监督的 Shop pid 跨测试常驻：Sandbox.allow 对同一 pid 二次调用返回
  # {:already, :allowed}，两种返回值都表示共享连接已生效。
  defp allow_shop_sandbox(pid) do
    case Ecto.Adapters.SQL.Sandbox.allow(ExVenture.Repo, self(), pid) do
      :ok -> :ok
      {:already, :allowed} -> :ok
    end
  end

  @moduledoc """
  #5 S4/S5：玩家店铺购买链（LPC `shopd.c::do_buy` / `player_pay`）
  
  覆盖：正常成交并扣库存/扣钱、1% 税与离线 balance、VIP 折扣、黑户拒绝、
  库存不足、钱不够、货单展示（含店主总件数与贵宾提示）。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Character
  alias Kalevala.Character.Conn
  alias Kantele.Character.{BuyCommand, ListCommand}
  alias Kantele.Economy.Shop

  setup do
    pid = Process.whereis(Shop)
    assert is_pid(pid)
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(ExVenture.Repo)
    :ok = allow_shop_sandbox(pid)
    :ok = Shop.clear_cache!()

    assert {:ok, _} = Shop.get_shop("yangzhou_shop")

    assert {:ok, _} =
             Shop.update_shop("yangzhou_shop", %{
               owner_id: "店主",
               shop_type: 1,
               goods: %{"liuxi:changjian" => %{price: 100, num: 3}},
               invite: %{},
               ban: [],
               balance: 0,
               vendor_score: 0
             })

    on_exit(fn -> :ok end)

    :ok
  end

  defp buyer(overrides \\ %{}) do
    struct(
      Character,
      Map.merge(
        %{
          id: "session-id",
          name: "路人",
          pid: self(),
          room_id: "yangzhou_shop",
          attributes: %{},
          inventory: [],
          meta: %Kantele.Character.PlayerMeta{
            coins: 1000,
            env: %{},
            vitals: %Kantele.Character.Vitals{qi: 100, max_qi: 100, jing: 100, max_jing: 100},
            stats: %Kantele.Character.Stats{str: 10, int: 10, con: 10, dex: 10}
          }
        },
        overrides
      )
    )
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  test "正常购买：扣库存、扣钱、99% 入账、生成背包实例" do
    conn = build_conn(buyer())

    result = BuyCommand.run(conn, %{"item_name" => "liuxi:changjian"})

    text = output_text(result)
    assert String.contains?(text, "买下")
    updated = result.private.update_character || result.character
    assert updated.meta.coins == 900
    assert length(updated.inventory) == 1

    assert {:ok, shop} = Shop.get_shop("yangzhou_shop")
    assert shop.goods == %{"liuxi:changjian" => %{price: 100, num: 2}}
    assert shop.balance == 99
    assert shop.vendor_score == 0
  end

  test "x2 数量：总价翻倍，1% 税按比例入账" do
    conn = build_conn(buyer())
    result = BuyCommand.run(conn, %{"item_name" => "liuxi:changjian x2"})
    assert (result.private.update_character || result.character).meta.coins == 800

    assert {:ok, shop} = Shop.get_shop("yangzhou_shop")
    assert shop.goods["liuxi:changjian"].num == 1
    assert shop.balance == 198
  end

  test "贵宾折扣 9 折后再计税" do
    assert {:ok, _} = Shop.update_shop("yangzhou_shop", %{invite: %{"路人" => 9}})
    conn = build_conn(buyer())
    result = BuyCommand.run(conn, %{"item_name" => "liuxi:changjian"})
    assert (result.private.update_character || result.character).meta.coins == 910
    assert {:ok, shop} = Shop.get_shop("yangzhou_shop")
    assert shop.balance == 89
  end

  test "黑户不能购买" do
    assert {:ok, _} = Shop.update_shop("yangzhou_shop", %{ban: ["路人"]})
    conn = build_conn(buyer())
    result = BuyCommand.run(conn, %{"item_name" => "liuxi:changjian"})
    assert String.contains?(output_text(result), "不受欢迎的人物")
    assert (result.private.update_character || result.character).meta.coins == 1000
  end

  test "库存不足 / 钱不够 → LPC 拒绝文案且不改状态" do
    assert {:ok, _} =
             Shop.update_shop("yangzhou_shop", %{
               goods: %{"liuxi:changjian" => %{price: 100, num: 1}}
             })

    conn = build_conn(buyer())
    result = BuyCommand.run(conn, %{"item_name" => "liuxi:changjian x2"})
    assert String.contains?(output_text(result), "并没有出售这样货物")

    poor =
      buyer(%{
        meta: %Kantele.Character.PlayerMeta{
          coins: 50,
          env: %{},
          vitals: %Kantele.Character.Vitals{qi: 100, max_qi: 100, jing: 100, max_jing: 100},
          stats: %Kantele.Character.Stats{str: 10, int: 10, con: 10, dex: 10}
        }
      })

    result = BuyCommand.run(build_conn(poor), %{"item_name" => "liuxi:changjian"})
    assert String.contains?(output_text(result), "穷光蛋")

    assert {:ok, shop} = Shop.get_shop("yangzhou_shop")
    assert shop.balance == 0
  end

  test "vendor_score 按非店主交易额 amount/10000 累加" do
    assert {:ok, _} =
             Shop.update_shop("yangzhou_shop", %{
               goods: %{"liuxi:changjian" => %{price: 20_000, num: 1}}
             })

    rich =
      buyer(%{
        meta: %Kantele.Character.PlayerMeta{
          coins: 50_000,
          env: %{},
          vitals: %Kantele.Character.Vitals{qi: 100, max_qi: 100, jing: 100, max_jing: 100},
          stats: %Kantele.Character.Stats{str: 10, int: 10, con: 10, dex: 10}
        }
      })

    BuyCommand.run(build_conn(rich), %{"item_name" => "liuxi:changjian"})

    assert {:ok, shop} = Shop.get_shop("yangzhou_shop")
    assert shop.balance == 19_800
    assert shop.vendor_score == 1
  end

  test "裸 list 显示店铺货单、总件数与贵宾提示" do
    assert {:ok, _} = Shop.update_shop("yangzhou_shop", %{invite: %{"店主" => 9}})
    conn = build_conn(buyer(%{name: "店主"}))
    result = ListCommand.bare(conn, %{})
    text = output_text(result)
    assert String.contains?(text, "该店铺目前出售以下物品")
    assert String.contains?(text, "总共3件货物")
    assert String.contains?(text, "您是本店贵宾")
  end

  test "NPC 商店路径未被破坏：不在店铺房间仍走事件" do
    conn = build_conn(buyer(%{room_id: "village:sexit"}))
    result = BuyCommand.run(conn, %{"item_name" => "liuxi:changjian"})
    refute output_text(result) =~ "穷光蛋"
  end
end
