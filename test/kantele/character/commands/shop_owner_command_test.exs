defmodule Kantele.Character.ShopOwnerCommandTest do
  # 受监督的 Shop pid 跨测试常驻：Sandbox.allow 对同一 pid 二次调用返回
  # {:already, :allowed}，两种返回值都表示共享连接已生效。
  defp allow_shop_sandbox(pid) do
    case Ecto.Adapters.SQL.Sandbox.allow(ExVenture.Repo, self(), pid) do
      :ok -> :ok
      {:already, :allowed} -> :ok
    end
  end

  @moduledoc """
  S3 店主命令测试 —— 逐条对齐 LPC `adm/daemons/shopd.c` / `inherit/char/waiter.c`

  覆盖：stock 从背包扣一件 + 价格门、unstock 回背包、modify 改伙计属性、
  jiezhang 转入银号、invite 1–10/取消/列表、ban 增/删/列表、店主门与闭店门。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Character
  alias Kalevala.Character.Conn
  alias Kantele.Economy.Shop
  alias Kantele.Character.{ShopOwnerBanCommand, InviteCommand, JiezhangCommand, ModifyCommand}
  alias Kantele.Character.{StockCommand, UnstockCommand}

  setup do
    pid = Process.whereis(Shop)
    assert is_pid(pid)

    :ok = Ecto.Adapters.SQL.Sandbox.checkout(ExVenture.Repo)
    :ok = allow_shop_sandbox(pid)
    :ok = Shop.clear_cache!()

    # 身份用角色名（跨登录稳定），不是每次登录随机的 character.id
    assert {:ok, _} = Shop.get_shop("yangzhou_shop")

    assert {:ok, _} =
             Shop.update_shop("yangzhou_shop", %{
               owner_id: "店主",
               shop_type: 1,
               goods: %{},
               invite: %{},
               ban: [],
               balance: 0,
               waiter: %{}
             })

    on_exit(fn -> :ok end)

    :ok
  end

  defp instance(item_id, id \\ "inst-1") do
    %Kalevala.World.Item.Instance{id: id, item_id: item_id, meta: %{}}
  end

  defp owner_char(overrides \\ %{}) do
    struct(
      Character,
      Map.merge(
        %{
          id: "random-session-id",
          name: "店主",
          pid: self(),
          room_id: "yangzhou_shop",
          attributes: %{},
          inventory: [instance("liuxi:changjian")],
          meta: %Kantele.Character.PlayerMeta{
            bank_coins: 0,
            env: %{},
            vitals: %Kantele.Character.Vitals{qi: 100, max_qi: 100, jing: 100, max_jing: 100},
            stats: %Kantele.Character.Stats{str: 10, int: 10, con: 10, dex: 10}
          }
        },
        overrides
      )
    )
  end

  defp other_char do
    %{owner_char() | name: "路人", id: "other-session-id"}
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  describe "stock 标价上架" do
    test "店主按 LPC 语法 stock <货物> value <价格> 上架并扣掉背包一件" do
      conn = build_conn(owner_char())

      result = StockCommand.run(conn, %{"rest" => "liuxi:changjian value 100"})

      assert String.contains?(output_text(result), "你摆置好了货物。")
      assert {:ok, shop} = Shop.get_shop("yangzhou_shop")
      assert shop.goods == %{"liuxi:changjian" => %{price: 100, num: 1}}
      assert (result.private.update_character || result.character).inventory == []
    end

    test "重复上架同一 base_name 合并数量并更新单价" do
      assert {:ok, _} =
               Shop.update_shop("yangzhou_shop", %{
                 goods: %{"liuxi:changjian" => %{price: 100, num: 2}}
               })

      conn = build_conn(owner_char())

      result = StockCommand.run(conn, %{"rest" => "liuxi:changjian value 200"})

      assert String.contains?(output_text(result), "你摆置好了货物。")
      assert {:ok, shop} = Shop.get_shop("yangzhou_shop")
      assert shop.goods == %{"liuxi:changjian" => %{price: 200, num: 3}}
    end

    test "身上没有这个货物 → LPC 拒绝文案" do
      conn = build_conn(owner_char(%{inventory: []}))
      result = StockCommand.run(conn, %{"rest" => "liuxi:changjian value 100"})
      assert String.contains?(output_text(result), "你身上并没有这个货物啊！")
    end

    test "价格为 0 / 超过五千万 → 拒绝" do
      conn = build_conn(owner_char())

      assert String.contains?(
               output_text(StockCommand.run(conn, %{"rest" => "liuxi:changjian value 0"})),
               "指令格式"
             )

      assert String.contains?(
               output_text(StockCommand.run(conn, %{"rest" => "liuxi:changjian value 50000001"})),
               "五千两黄金"
             )
    end

    test "非店主 / 不在店铺房间 → 拒绝" do
      assert String.contains?(
               output_text(
                 StockCommand.run(build_conn(other_char()), %{
                   "rest" => "liuxi:changjian value 100"
                 })
               ),
               "不是本店店主"
             )

      char = %{owner_char() | room_id: "village:sexit"}

      assert String.contains?(
               output_text(
                 StockCommand.run(build_conn(char), %{"rest" => "liuxi:changjian value 100"})
               ),
               "不在店铺房间中"
             )
    end

    test "店铺被巫师关闭 → LPC 闭店文案" do
      assert {:ok, _} = Shop.update_shop("yangzhou_shop", %{shop_type: 0})
      conn = build_conn(owner_char())
      result = StockCommand.run(conn, %{"rest" => "liuxi:changjian value 100"})
      assert String.contains?(output_text(result), "该店铺目前已经被巫师关闭")
    end
  end

  describe "unstock 取下货物" do
    test "从货目移除并把实物放回背包" do
      assert {:ok, _} =
               Shop.update_shop("yangzhou_shop", %{
                 goods: %{"liuxi:changjian" => %{price: 100, num: 1}}
               })

      conn = build_conn(owner_char(%{inventory: []}))

      result = UnstockCommand.run(conn, %{"rest" => "liuxi:changjian"})

      assert String.contains?(output_text(result), "你取好了货物。")
      assert {:ok, shop} = Shop.get_shop("yangzhou_shop")
      assert shop.goods == %{}
      assert length((result.private.update_character || result.character).inventory) == 1
    end

    test "库存 >1 时只减一件" do
      assert {:ok, _} =
               Shop.update_shop("yangzhou_shop", %{
                 goods: %{"liuxi:changjian" => %{price: 100, num: 3}}
               })

      conn = build_conn(owner_char(%{inventory: []}))
      UnstockCommand.run(conn, %{"rest" => "liuxi:changjian"})

      assert {:ok, shop} = Shop.get_shop("yangzhou_shop")
      assert shop.goods == %{"liuxi:changjian" => %{price: 100, num: 2}}
    end

    test "没有上架任何货物 / 无匹配货物 → LPC 文案" do
      conn = build_conn(owner_char())

      assert String.contains?(
               output_text(UnstockCommand.run(conn, %{"rest" => "liuxi:changjian"})),
               "还没有摆上任何货物"
             )

      assert {:ok, _} =
               Shop.update_shop("yangzhou_shop", %{
                 goods: %{"liuxi:changjian" => %{price: 1, num: 1}}
               })

      assert String.contains?(
               output_text(UnstockCommand.run(conn, %{"rest" => "sword"})),
               "并没有这样货物"
             )
    end
  end

  describe "modify 修改伙计属性（不是改价）" do
    test "desc 写入 waiter.long 并返回 LPC 文案" do
      conn = build_conn(owner_char())
      result = ModifyCommand.run(conn, %{"rest" => "desc 一个和气的伙计"})

      assert String.contains?(output_text(result), "你为店铺伙计设定好了描述。")
      assert {:ok, shop} = Shop.get_shop("yangzhou_shop")
      assert String.contains?(shop.waiter.long, "一个和气的伙计")
    end

    test "nickname / title / name 分别落到 waiter map" do
      conn = build_conn(owner_char())

      assert String.contains?(
               output_text(ModifyCommand.run(conn, %{"rest" => "nickname 阿福"})),
               "设定好了绰号"
             )

      assert String.contains?(
               output_text(ModifyCommand.run(conn, %{"rest" => "title 大掌柜"})),
               "设定好了头衔"
             )

      assert String.contains?(
               output_text(ModifyCommand.run(conn, %{"rest" => "name 小二"})),
               "设定好了名字"
             )

      assert {:ok, shop} = Shop.get_shop("yangzhou_shop")
      assert String.contains?(shop.waiter.nickname, "阿福")
      assert String.contains?(shop.waiter.title, "大掌柜")
      assert String.contains?(shop.waiter.name, "小二")
    end

    test "未知项目 / 空格 / 非中文姓名 → LPC 拒绝文案" do
      conn = build_conn(owner_char())

      assert String.contains?(
               output_text(ModifyCommand.run(conn, %{"rest" => "price 100"})),
               "你要修改什么？"
             )

      assert String.contains?(
               output_text(ModifyCommand.run(conn, %{"rest" => "nickname 两个 词"})),
               "不含空格"
             )

      assert String.contains?(
               output_text(ModifyCommand.run(conn, %{"rest" => "name Bob"})),
               "只能用中文"
             )
    end
  end

  describe "jiezhang 结账" do
    test "balance 转入银号并追加 vendor_score，balance 清零" do
      assert {:ok, _} = Shop.update_shop("yangzhou_shop", %{balance: 25_000})
      conn = build_conn(owner_char())

      result = JiezhangCommand.run(conn, %{})

      text = output_text(result)
      assert String.contains?(text, "现已全部转入您的银号")
      assert String.contains?(text, "结帐完毕，请即时核对数目。")
      assert {:ok, shop} = Shop.get_shop("yangzhou_shop")
      assert shop.balance == 0

      updated = result.private.update_character || result.character
      assert updated.meta.bank_coins == 25_000
      assert updated.meta.env.vendor_score == 2
    end

    test "无收入 → LPC 文案" do
      conn = build_conn(owner_char())
      assert String.contains?(output_text(JiezhangCommand.run(conn, %{})), "还没有任何的收入")
    end
  end

  describe "invite 贵宾" do
    test "设置 9 折贵宾" do
      conn = build_conn(owner_char())
      result = InviteCommand.run(conn, %{"rest" => "player_li 9"})
      assert String.contains?(output_text(result), "实行9折优惠")
      assert {:ok, shop} = Shop.get_shop("yangzhou_shop")
      assert shop.invite == %{"player_li" => 9}
    end

    test "折数 10 取消贵宾；不是贵宾时给出 LPC 文案" do
      conn = build_conn(owner_char())

      assert String.contains?(
               output_text(InviteCommand.run(conn, %{"rest" => "nobody 10"})),
               "本来就不是我们店的贵宾"
             )

      assert {:ok, _} = Shop.update_shop("yangzhou_shop", %{invite: %{"player_li" => 9}})

      assert String.contains?(
               output_text(InviteCommand.run(conn, %{"rest" => "player_li 10"})),
               "取消掉"
             )

      assert {:ok, shop} = Shop.get_shop("yangzhou_shop")
      assert shop.invite == %{}
    end

    test "折数越界 / 无参列表" do
      conn = build_conn(owner_char())

      assert String.contains?(
               output_text(InviteCommand.run(conn, %{"rest" => "player_li 11"})),
               "指令格式"
             )

      assert String.contains?(output_text(InviteCommand.run(conn, %{})), "并没有设定任何的贵宾")
    end
  end

  describe "ban 黑户" do
    test "添加 / 去重 / `- id` 取消" do
      conn = build_conn(owner_char())

      assert String.contains?(
               output_text(ShopOwnerBanCommand.run(conn, %{"rest" => "player_wang"})),
               "列为了黑户"
             )

      assert String.contains?(
               output_text(ShopOwnerBanCommand.run(conn, %{"rest" => "player_wang"})),
               "早已被列为黑户"
             )

      assert {:ok, shop} = Shop.get_shop("yangzhou_shop")
      assert shop.ban == ["player_wang"]

      assert String.contains?(
               output_text(ShopOwnerBanCommand.run(conn, %{"rest" => "- player_wang"})),
               "取消了"
             )

      assert {:ok, shop} = Shop.get_shop("yangzhou_shop")
      assert shop.ban == []
    end

    test "无参列出黑户" do
      assert {:ok, _} = Shop.update_shop("yangzhou_shop", %{ban: ["a", "b"]})
      conn = build_conn(owner_char())
      text = output_text(ShopOwnerBanCommand.run(conn, %{}))
      assert String.contains?(text, "有如下玩家")
      assert String.contains?(text, "总共有 2 个黑户")
    end
  end

  describe "LPC waiter.c init() 动词别名路由" do
    test "reckoning → JiezhangCommand" do
      assert {:ok, parsed} = Kantele.Character.Commands.parse("reckoning")
      assert parsed.module == JiezhangCommand
    end

    test "vip <id> <折数> → InviteCommand" do
      assert {:ok, parsed} = Kantele.Character.Commands.parse("vip player_li 8")
      assert parsed.module == InviteCommand
      assert Map.get(parsed.params, "rest") == "player_li 8"
    end

    test "unwelcome <id> → ShopOwnerBanCommand" do
      assert {:ok, parsed} = Kantele.Character.Commands.parse("unwelcome player_wang")
      assert parsed.module == ShopOwnerBanCommand
      assert Map.get(parsed.params, "rest") == "player_wang"
    end
  end
end
