defmodule Kantele.Character.GiveEvent do
  @moduledoc """
  give 的两端处理（Batch 5）

  - 收受端 `characters/give`：把对方赠予的物品实例加入自己背包并落盘，回执赠与人
  - 店小二等特殊 NPC：委托给 Kantele.NPC.Xiaoer 处理钱币/尸体/兑换（跨进程由给予者更新状态）
  - 赠与端 `give/result`：确认后从自己背包移除该物品并落盘，提示成功
  """

  use Kalevala.Character.Event

  alias Kalevala.Event
  alias Kantele.Character.Carry
  alias Kantele.Character.CommandView
  alias Kantele.Character.Records
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Teleport
  alias Kantele.NPC.Xiaoer
  alias Kantele.Communication
  alias Kantele.World.Items
  alias Kantele.World.Forging
  alias Kantele.World.RoomActions.Helpers
  alias Kalevala.World.Item
  alias Kantele.Item, as: KItem
  alias Kantele.Item.Backpack

  # ---- 收受端 ----

  def receive(conn, %{data: %{item_instance: item_instance, from_name: from_name} = data}) do
    character = conn.character

    cond do
      # 通用 accept_object 规则表优先生效（converter 从 accept_object() 抽取）
      generic_accept?(character) ->
        handle_accept_give(conn, character, item_instance, data, from_name)

      # 店小二 NPC 特殊处理：验证物品后，由给予者进程处理状态更新
      Xiaoer.is_xiaoer?(character) ->
        handle_xiaoer_give(conn, character, item_instance, data, from_name)

      true ->
        handle_normal_give(conn, character, item_instance, data, from_name)
    end
  end

  # ---- 跟随者转让收受端：characters/give_character（Task #1297）----
  # 目标角色（将成为新领袖）收到跟随者转让请求：
  #   1. 向跟随者发 follow/set-leader（记录 leader）
  #   2. 向自己发 follow/register（登记跟随者进 meta.followers）
  #   3. 向赠与人回执 give_character/result (ok:true)
  def receive_character(conn, %{
        data: %{follower: follower, from_name: from_name, reply_to: reply_to} = data
      }) do
    character = conn.character

    # 1. 通知跟随者：你的新领袖是我（写入 follower.meta.leader）
    if is_pid(follower.pid) do
      send(follower.pid, %Event{
        from_pid: self(),
        topic: "follow/set-leader",
        data: %{
          leader: %{id: character.id, pid: self(), name: character.name}
        }
      })
    end

    # 2. 自己登记跟随者进 meta.followers（走 FollowEvent.register/2）
    send(self(), %Event{
      from_pid: self(),
      topic: "follow/register",
      data: %{
        follower: follower
      }
    })

    # 3. 向赠与人回执
    send(reply_to, %Event{
      from_pid: self(),
      topic: "give_character/result",
      data: %{
        ok: true,
        follower_id: follower.id,
        follower_name: follower.name,
        from_id: character.id,
        to_id: character.id
      }
    })

    conn
    |> render(CommandView, "text", %{text: "#{follower.name}决定开始跟随你一起行动。\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  defp generic_accept?(%{meta: %{accept: rules}}) when is_list(rules) and rules != [], do: true
  defp generic_accept?(_), do: false

  # ---- 通用 accept_object 规则分发（对应 LPC accept_object/2） ----

  defp handle_accept_give(conn, npc, item_instance, data, from_name) do
    reply_to = Map.get(data, :reply_to)
    from_id = Map.get(data, :from_id)
    rules = npc.meta.accept

    case match_accept_rule(item_instance, rules) do
      {:forge} ->
        Kantele.World.ForgingAccept.handle(conn, npc, item_instance, data, from_name)

      {:wuxiuwen} ->
        Kantele.World.WuxiuwenAccept.handle(conn, npc, item_instance, data, from_name)

      {:reborn} ->
        Kantele.World.RebornAccept.handle(conn, npc, item_instance, data, from_name)

      {:suoyangdan} ->
        Kantele.World.SuoyangdanAccept.handle(conn, npc, item_instance, data, from_name)

      {:liandan_caiyao} ->
        Kantele.World.LiandanCaiyaoAccept.handle(conn, npc, item_instance, data, from_name)

      {:hunter} ->
        Kantele.World.HunterAccept.handle(conn, npc, item_instance, data, from_name)

      {:wudu_jinshe} ->
        Kantele.World.WuduJinsheAccept.handle(conn, npc, item_instance, data, from_name)

      {:wudu_weapon} ->
        Kantele.World.WuduWeaponAccept.handle(conn, npc, item_instance, data, from_name)

      {:kunlun_liangji} ->
        Kantele.World.KunlunLiangjiAccept.handle(conn, npc, item_instance, data, from_name)

      {:xiakedao_rent} ->
        Kantele.World.XiakedaoRentAccept.handle(conn, npc, item_instance, data, from_name)

      {:zhenyuan_wangweiyang, rule} ->
        Kantele.World.ZhenyuanWangweiyangAccept.handle(
          conn,
          npc,
          item_instance,
          data,
          from_name,
          rule
        )

      {:shaolin_du} ->
        Kantele.World.ShaolinDuAccept.handle(conn, npc, item_instance, data, from_name)

      {:shaolin_chuanfu} ->
        Kantele.World.ShaolinGiveAccept.handle(conn, npc, item_instance, data, from_name)

      {:shaolin_yuzu} ->
        Kantele.World.ShaolinGiveAccept.handle(conn, npc, item_instance, data, from_name)

      {:jiumozhi_book, rule} ->
        Kantele.World.JiumozhiBookAccept.handle(conn, npc, item_instance, data, from_name, rule)

      {:hongqigong} ->
        Kantele.World.HongqigongAccept.handle(conn, npc, item_instance, data, from_name)

      {:gaibang_jian} ->
        Kantele.World.GaibangJianAccept.handle(conn, npc, item_instance, data, from_name)

      {:xieyan, _rule} ->
        Kantele.World.XieyanAccept.handle(conn, npc, item_instance, data, from_name)

      {:xuedao_laozu} ->
        Kantele.World.XuedaoLaozuAccept.handle(conn, npc, item_instance, data, from_name)

      {:huanghe_mazei} ->
        Kantele.World.HuangheMazeiAccept.handle(conn, npc, item_instance, data, from_name)

      {:huanghe_xiucai} ->
        Kantele.World.HuangheXiucaiAccept.handle(conn, npc, item_instance, data, from_name)

      {:suzhou_jiaoxi} ->
        Kantele.World.SuzhouJiaoxiAccept.handle(conn, npc, item_instance, data, from_name)

      {:kunming_laoban} ->
        Kantele.World.KunmingLaobanAccept.handle(conn, npc, item_instance, data, from_name)

      {:guiyun_jiading} ->
        Kantele.World.GuiyunJiadingAccept.handle(conn, npc, item_instance, data, from_name)

      {:taohua_chuanfu} ->
        Kantele.World.TaohuaChuanfu.handle(conn, npc, item_instance, data, from_name)

      {:fuzhou_xiaoer} ->
        Kantele.World.FuzhouXiaoerAccept.handle(conn, npc, item_instance, data, from_name)

      {:hangzhou_xiaoer} ->
        Kantele.World.HangzhouXiaoerAccept.handle(conn, npc, item_instance, data, from_name)

      {:hangzhou_jiangong} ->
        Kantele.World.HangzhouJiangongAccept.handle(conn, npc, item_instance, data, from_name)

      # #57 全真小贩收钱卖何首乌 / 掌药道长收龟甲茯苓炼龟苓膏
      {:quanzhen_seller} ->
        Kantele.World.QuanzhenSellerAccept.handle(conn, npc, item_instance, data, from_name)

      {:quanzhen_zhangyao} ->
        Kantele.World.QuanzhenZhangyaoAccept.handle(conn, npc, item_instance, data, from_name)

      # #58 大理喜州客店店小二收 >= 500 钱置 rent_paid
      {:dali_xiaoer} ->
        Kantele.World.DaliXiaoerAccept.handle(conn, npc, item_instance, data, from_name)

      # #66 长安店小二（>=300 钱置 rent_paid）、李博渊（>=10000 钱 mark/李）、萧员外（家书→玉佩）
      {:changan_xiaoer} ->
        Kantele.World.ChanganXiaoerAccept.handle(conn, npc, item_instance, data, from_name)

      {:changan_xueshi} ->
        Kantele.World.ChanganXueshiAccept.handle(conn, npc, item_instance, data, from_name)

      {:changan_yuanwai} ->
        Kantele.World.ChanganYuanwaiAccept.handle(conn, npc, item_instance, data, from_name)

      {:huashan_teller} ->
        Kantele.World.HuashanTellerAccept.handle(conn, npc, item_instance, data, from_name)

      {:jinhua_shoe} ->
        Kantele.World.JinhuaAccept.handle(conn, npc, item_instance, data, from_name)

      {:wanjiegu_flower} ->
        Kantele.World.WanjieguMuAccept.handle(conn, npc, item_instance, data, from_name)

      {:wanjiegu_diao} ->
        Kantele.World.WanjieguZhonglingAccept.handle(conn, npc, item_instance, data, from_name)

      {:xiyu_maolv} ->
        Kantele.World.XiyuAfantiAccept.handle(conn, npc, item_instance, data, from_name)

      {:xiyu_caihua} ->
        Kantele.World.XiyuCaihuaAccept.handle(conn, npc, item_instance, data, from_name)

      {:xiyu_shaonv_rent} ->
        Kantele.World.XiyuShaonvAccept.handle(conn, npc, item_instance, data, from_name)

      {:dingdian} ->
        Kantele.World.DingdianAccept.handle(conn, npc, item_instance, data, from_name)

      {:shaolin_promotion, rule} ->
        Kantele.World.ShaolinPromotionAccept.handle(
          conn,
          npc,
          item_instance,
          data,
          from_name,
          rule
        )

      {:ultra, rule} ->
        Kantele.World.UltraAccept.handle(conn, npc, item_instance, data, from_name, rule)

      {:ok, reply} ->
        npc = take_item(npc, item_instance)

        send(
          reply_to,
          %Event{
            from_pid: self(),
            topic: "give/result",
            data: %{
              ok: true,
              item_id: item_instance.item_id,
              instance_id: item_instance.id,
              to_id: npc.id,
              from_id: from_id
            }
          }
        )

        if npc != conn.character, do: Records.save(npc)

        conn
        |> put_character(npc)
        |> render(CommandView, "text", %{text: reply <> "\n"})
        |> prompt(CommandView, "prompt", %{})

      {:error, reason} ->
        send(
          reply_to,
          %Event{
            from_pid: self(),
            topic: "give/result",
            data: %{
              ok: false,
              item_id: item_instance.item_id,
              instance_id: item_instance.id,
              to_id: npc.id,
              from_id: from_id,
              reason: reason
            }
          }
        )

        conn
        |> put_character(npc)
        |> render(CommandView, "text", %{text: reason <> "\n"})
        |> prompt(CommandView, "prompt", %{})
    end
  end

  # 按收录顺序匹配规则；命中即返回代表文案。规则：
  #   { kind: "money" }        收钱币，可选 min 下限
  #   { kind: "item_id" }      收指定物品 id
  #   { kind: "item_name" }    收指定名字物品
  #   { kind: "any" }          兜底接受/拒绝（accept 布尔）
  defp match_accept_rule(item_instance, rules) do
    item =
      case Items.get(item_instance.item_id) do
        {:ok, item} -> item
        _ -> nil
      end

    if is_nil(item) do
      {:error, from_drop_message()}
    else
      Enum.reduce(rules, {:error, refuse_message(item)}, fn rule, acc ->
        case acc do
          {:ok, _} ->
            acc

          {:forge} ->
            acc

          {:wuxiuwen} ->
            acc

          :liandan_caiyao ->
            acc

          {:hunter} ->
            acc

          {:wudu_jinshe} ->
            acc

          {:wudu_weapon} ->
            acc

          {:kunlun_liangji} ->
            acc

          {:xiakedao_rent} ->
            acc

          {:zhenyuan_wangweiyang, _rule} ->
            acc

          {:shaolin_du} ->
            acc

          {:shaolin_chuanfu} ->
            acc

          {:shaolin_yuzu} ->
            acc

          {:jiumozhi_book, _rule} ->
            acc

          {:hongqigong} ->
            acc

          {:gaibang_jian} ->
            acc

          {:xuedao_laozu} ->
            acc

          {:huanghe_mazei} ->
            acc

          {:huanghe_xiucai} ->
            acc

          {:suzhou_jiaoxi} ->
            acc

          {:kunming_laoban} ->
            acc

          {:guiyun_jiading} ->
            acc

          {:taohua_chuanfu} ->
            acc

          {:fuzhou_xiaoer} ->
            acc

          {:hangzhou_xiaoer} ->
            acc

          {:hangzhou_jiangong} ->
            acc

          {:quanzhen_seller} ->
            acc

          {:quanzhen_zhangyao} ->
            acc

          {:dali_xiaoer} ->
            acc

          {:huashan_teller} ->
            acc

          {:jinhua_shoe} ->
            acc

          {:wanjiegu_flower} ->
            acc

          {:wanjiegu_diao} ->
            acc

          {:dingdian} ->
            acc

          {:xiyu_maolv} ->
            acc

          {:xiyu_caihua} ->
            acc

          {:xiyu_shaonv_rent} ->
            acc

          {:shaolin_promotion, _rule} ->
            acc

          {:ultra, _rule} ->
            acc

          _ ->
            case rule_hit(rule, item) do
              :hit -> {:ok, take_message(rule, item)}
              :decline -> {:error, failure_message(rule, item)}
              :forge -> {:forge}
              :wuxiuwen -> {:wuxiuwen}
              :suoyangdan -> {:suoyangdan}
              :liandan_caiyao -> {:liandan_caiyao}
              :hunter -> {:hunter}
              :wudu_jinshe -> {:wudu_jinshe}
              :wudu_weapon -> {:wudu_weapon}
              :kunlun_liangji -> {:kunlun_liangji}
              :xiakedao_rent -> {:xiakedao_rent}
              {:zhenyuan_wangweiyang, _rule} = match -> match
              {:shaolin_promotion, _rule} = match -> match
              {:ultra, _rule} = match -> match
              {:jiumozhi_book, _rule} = match -> match
              {:gaibang_jian} = match -> match
              {:xuedao_laozu} = match -> match
              :huanghe_mazei -> {:huanghe_mazei}
              :huanghe_xiucai -> {:huanghe_xiucai}
              :suzhou_jiaoxi -> {:suzhou_jiaoxi}
              :kunming_laoban -> {:kunming_laoban}
              :guiyun_jiading -> {:guiyun_jiading}
              :taohua_chuanfu -> {:taohua_chuanfu}
              {:fuzhou_xiaoer} -> {:fuzhou_xiaoer}
              {:hangzhou_xiaoer} -> {:hangzhou_xiaoer}
              {:hangzhou_jiangong} -> {:hangzhou_jiangong}
              {:dali_xiaoer} -> {:dali_xiaoer}
              {:huashan_teller} -> {:huashan_teller}
              {:jinhua_shoe} -> {:jinhua_shoe}
              {:wanjiegu_flower} -> {:wanjiegu_flower}
              {:wanjiegu_diao} -> {:wanjiegu_diao}
              {:dingdian} -> {:dingdian}
              {:xiyu_maolv} -> {:xiyu_maolv}
              {:xiyu_caihua} -> {:xiyu_caihua}
              {:xiyu_shaonv_rent} -> {:xiyu_shaonv_rent}
              :miss -> acc
            end
        end
      end)
    end
  end

  defp rule_hit(%{kind: "fuzhou_xiaoer"} = rule, item) do
    if KItem.is_currency?(item) and KItem.currency_amount(item) >= (rule.min || 0),
      do: {:fuzhou_xiaoer},
      else: :miss
  end

  # #56 杭州天外天客店店小二收 >= 500 钱/set_temp("rent_paid", 1)。
  defp rule_hit(%{kind: "hangzhou_xiaoer"} = rule, item) do
    if KItem.is_currency?(item) and KItem.currency_amount(item) >= (rule.min || 0),
      do: {:hangzhou_xiaoer},
      else: :miss
  end

  # #56 杭州监工收赔货款/任意钱币（d/hangzhou/npc/jiangong.c accept_object）。
  defp rule_hit(%{kind: "hangzhou_jiangong"}, item) do
    if KItem.is_currency?(item), do: {:hangzhou_jiangong}, else: :miss
  end

  # #57 全真小贩钱币（d/quanzhen/npc/seller.c::accept_object）。
  # #58 大理喜州客店店小二收 >= 500 钱/set_temp("rent_paid", 1)。
  defp rule_hit(%{kind: "dali_xiaoer"} = rule, item) do
    if KItem.is_currency?(item) and KItem.currency_amount(item) >= (rule.min || 0),
      do: {:dali_xiaoer},
      else: :miss
  end

  # #66 长安悦宾客栈店小二 / 国子监李博渊 / 萧员外家书。
  defp rule_hit(%{kind: "changan_xiaoer"} = rule, item) do
    if KItem.is_currency?(item) and KItem.currency_amount(item) >= (rule.min || 0),
      do: {:changan_xiaoer},
      else: :miss
  end

  defp rule_hit(%{kind: "changan_xueshi"} = rule, item) do
    if KItem.is_currency?(item) and KItem.currency_amount(item) >= (rule.min || 0),
      do: {:changan_xueshi},
      else: :miss
  end

  defp rule_hit(%{kind: "changan_yuanwai"}, item) do
    if item.id in ["changan:letter", "changan:items.letter", "xin", "letter"],
      do: {:changan_yuanwai},
      else: :miss
  end

  defp rule_hit(%{kind: "quanzhen_seller"}, item) do
    if KItem.is_currency?(item), do: {:quanzhen_seller}, else: :miss
  end

  # #57 全真掌药道长收龟甲/茯苓（d/quanzhen/npc/zhangyao.c::accept_object）。
  defp rule_hit(%{kind: "quanzhen_zhangyao"}, item) do
    if item.id in [
         "clone_lib:guijia",
         "clone_lib:items.guijia",
         "guijia",
         "quanzhen:fuling",
         "quanzhen:items.fuling",
         "fu ling"
       ],
       do: {:quanzhen_zhangyao},
       else: :miss
  end

  # #52 金花收绣花鞋（LPC d/baituo/npc/jinhua.c::accept_object）。
  # 命中鞋即交给 JinhuaAccept 处理 gold_times 门与 20 两白银奖励；
  # 其它物品走 LPC 的 notify_fail("金花说道：你给我这个东西干嘛？\n")。
  defp rule_hit(%{kind: "jinhua_shoe"}, _item), do: {:jinhua_shoe}

  # #53 木婉清收绝情花（d/wanjiegu/npc/mu.c::accept_object）。
  defp rule_hit(%{kind: "wanjiegu_flower"}, _item), do: {:wanjiegu_flower}

  # #53 钟灵收闪电貂（d/wanjiegu/npc/zhongling.c::accept_object）。
  defp rule_hit(%{kind: "wanjiegu_diao"}, _item), do: {:wanjiegu_diao}

  # 丁典收绿菊花（d/jingzhou/npc/dingdian.c::accept_object）：
  # 仅命中 lv juhua（jingzhou:juhua1），交由 DingdianAccept 授《神照经》。
  defp rule_hit(%{kind: "dingdian"}, item) do
    if item.id == "jingzhou:juhua1", do: {:dingdian}, else: :miss
  end

  # #64 华山李铁嘴 `accept_object`：任意物品均交 HuashanTellerAccept 按状态机分流。
  defp rule_hit(%{kind: "huashan_teller"}, _item), do: {:huashan_teller}

  # #54 阿凡提收毛驴 / 采花子任意物品 / 维吾尔少女收 >= 5000 钱房租。
  defp rule_hit(%{kind: "xiyu_maolv"}, _item), do: {:xiyu_maolv}
  defp rule_hit(%{kind: "xiyu_caihua"}, _item), do: {:xiyu_caihua}

  defp rule_hit(%{kind: "xiyu_shaonv_rent"} = rule, item) do
    if KItem.is_currency?(item) and KItem.currency_amount(item) >= (rule.min || 0),
      do: {:xiyu_shaonv_rent},
      else: :miss
  end

  defp rule_hit(%{kind: "money"} = rule, item) do
    if KItem.is_currency?(item) do
      min = rule.min || 0

      if KItem.currency_amount(item) >= min,
        do: :hit,
        else: :miss
    else
      :miss
    end
  end

  defp rule_hit(%{kind: "item_id"} = rule, item) do
    if rule.id == item.id, do: :hit, else: :miss
  end

  defp rule_hit(%{kind: "item_name"} = rule, item) do
    if Kantele.World.Item.matches?(item, rule.name), do: :hit, else: :miss
  end

  defp rule_hit(%{kind: "any"} = rule, _item) do
    if rule.accept, do: :hit, else: :decline
  end

  # forge 议价规则：命中即交给 Kantele.World.ForgingAccept 处理（莫邪锻造工坊）
  defp rule_hit(%{kind: "forge"}, _item), do: :forge

  # 武修文收还工具：命中即交给 Kantele.World.WuxiuwenAccept 处理（郭府打工闭环）
  defp rule_hit(%{kind: "wuxiuwen"}, _item), do: :wuxiuwen

  # 转世献丹：命中即交给 Kantele.World.RebornAccept 处理（地藏王收精元丹）
  defp rule_hit(%{kind: "reborn"}, _item), do: :reborn

  # 锁阳丹药引：命中即交给 Kantele.World.SuoyangdanAccept 处理（阎罗收四味药引）
  defp rule_hit(%{kind: "suoyangdan"} = rule, item) do
    if rule.id == item.id, do: :suoyangdan, else: :miss
  end

  # 炼丹房小童收草药：命中即交给 Kantele.World.LiandanCaiyaoAccept 处理
  defp rule_hit(%{kind: "liandan_caiyao"}, _item), do: :liandan_caiyao

  # 猎人收捕兽夹：命中即交给 Kantele.World.HunterAccept 处理（衡阳猎人）
  defp rule_hit(%{kind: "hunter"} = rule, item) do
    cond do
      Map.get(rule, :id) && rule.id == item.id -> :hunter
      Map.get(rule, :name) && Kantele.World.Item.matches?(item, rule.name) -> :hunter
      true -> :miss
    end
  end

  # GAP #979 齐云敖龙涎香：命中即交给 WuduJinsheAccept。
  defp rule_hit(%{kind: "wudu_jinshe"}, item) do
    if item.id == "wudu:xiang", do: :wudu_jinshe, else: :miss
  end

  # GAP #979 何铁手收回本门武器：命中即交给 WuduWeaponAccept。
  # LPC `hetieshou.c:649-650` 只判 `/clone/lonely/{jinwugou,zhusuo}` 两个
  # base_name —— 同名但不同路径的 `wudu:jinfenggou`（普通 SWORD）不在其中。
  defp rule_hit(%{kind: "wudu_weapon"}, item) do
    if item.id in ["clone_lib:jinwugou", "clone_lib:zhusuo"],
      do: :wudu_weapon,
      else: :miss
  end

  # #xieyan 谢烟客收玄铁令：id 匹配即交给 XieyanAccept 处理（置 can_learn 标记、销毁物品）
  defp rule_hit(%{kind: "xieyan"} = rule, item) do
    if rule.id == item.id, do: {:xieyan, rule}, else: :miss
  end

  # #756 昆仑何足道还剑两极剑：命中即交给 KunlunLiangjiAccept 处理。
  defp rule_hit(%{kind: "kunlun_liangji"} = rule, item) do
    if rule.id == item.id, do: :kunlun_liangji, else: :miss
  end

  # #801 侠客岛黄衣使者收雇金：命中即交给 XiakedaoRentAccept 处理。
  defp rule_hit(%{kind: "xiakedao_rent"}, item) do
    if KItem.is_currency?(item), do: :xiakedao_rent, else: :miss
  end

  # #834 王维扬 accept_object：引荐信 / 厚背紫金刀命中即交给专用处理器。
  defp rule_hit(%{kind: "zhenyuan_wangweiyang"} = rule, item) do
    if rule.id == item.id, do: {:zhenyuan_wangweiyang, rule}, else: :miss
  end

  # #67 少林汉水船夫 / 狱卒收钱：命中即交给 Kantele.World.ShaolinGiveAccept 处理
  # （含 10 秒后 goto_peer / close_door 延时回调）。
  defp rule_hit(%{kind: "shaolin_chuanfu"}, item) do
    if KItem.is_currency?(item), do: :shaolin_chuanfu, else: :miss
  end

  defp rule_hit(%{kind: "shaolin_yuzu"}, item) do
    if KItem.is_currency?(item), do: :shaolin_yuzu, else: :miss
  end

  # 少林三老收黑索/赐物：命中即交给 Kantele.World.ShaolinDuAccept 处理。
  # 匹配 name = "黑索"（heisuo1/2/3 三项同名）或各自赐物名（九环锡杖/锦襕袈裟/神草结）。
  defp rule_hit(%{kind: "shaolin_du"} = rule, item) do
    cond do
      Map.get(rule, :name) && Kantele.World.Item.matches?(item, rule.name) -> :shaolin_du
      true -> :miss
    end
  end

  # 大宗师绝招 quest：收残本 / 九阴真经上下册，玩家侧 handler 落 flag 与奖励。
  defp rule_hit(%{kind: "ultra"} = rule, item) do
    cond do
      Map.get(rule, :id) && rule.id == item.id -> {:ultra, rule}
      Map.get(rule, :name) && Kantele.World.Item.matches?(item, rule.name) -> {:ultra, rule}
      true -> :miss
    end
  end

  defp rule_hit(%{kind: "shaolin_promotion"} = rule, item) do
    cond do
      Map.get(rule, :id) && rule.id == item.id ->
        {:shaolin_promotion, rule}

      Map.get(rule, :name) && Kantele.World.Item.matches?(item, rule.name) ->
        {:shaolin_promotion, rule}

      true ->
        :miss
    end
  end

  # #914 鸠摩智收六脉神剑谱：命中即交给 JiumozhiBookAccept（玩家侧计 skybook 并授火焰刀）。
  defp rule_hit(%{kind: "jiumozhi_book"} = rule, item) do
    if Map.get(rule, :id) && rule.id == item.id, do: {:jiumozhi_book, rule}, else: :miss
  end

  # #992 洪七公收食物：命中即交给 Kantele.World.HongqigongAccept 处理。
  defp rule_hit(%{kind: "hongqigong"}, _item), do: :hongqigong

  # #995 简长老收破布：命中即交给 Kantele.World.GaibangJianAccept 处理。
  defp rule_hit(%{kind: "gaibang_jian"}, _item), do: {:gaibang_jian}

  # 血刀老祖收血刀（/clone/lonely/xuedao）：仅 id == xuedao 命中，
  # 交给 Kantele.World.XuedaoLaozuAccept 处理（LPC laozu.c accept_object）。
  defp rule_hit(%{kind: "xuedao_laozu"} = rule, item) do
    if item.id == "xuedao", do: {:xuedao_laozu}, else: :miss
  end

  # 觉远大师收「楞伽经」：id 匹配即交给 ShaolinLengjiaAccept 处理。
  defp rule_hit(%{kind: "shaolin_lengjia"} = rule, item) do
    if rule.id == item.id, do: {:shaolin_lengjia, rule}, else: :miss
  end

  # 黄河马贼 / 老秀才收钱：交给带玩家 temp 副作用的专用 accept 处理器。
  defp rule_hit(%{kind: "huanghe_mazei"}, _item), do: :huanghe_mazei
  defp rule_hit(%{kind: "huanghe_xiucai"}, _item), do: :huanghe_xiucai
  defp rule_hit(%{kind: "suzhou_jiaoxi"}, _item), do: :suzhou_jiaoxi
  defp rule_hit(%{kind: "kunming_laoban"}, _item), do: :kunming_laoban
  defp rule_hit(%{kind: "guiyun_jiading"}, _item), do: :guiyun_jiading
  defp rule_hit(%{kind: "taohua_chuanfu"}, _item), do: :taohua_chuanfu

  defp rule_hit(_rule, _item), do: :miss
  # 收下的物品进入 NPC 背包（钱币不进背包，避免污染商店货架）
  defp take_item(npc, %{item_id: item_id} = item_instance) do
    case Items.get(item_id) do
      {:ok, item} ->
        if KItem.is_currency?(item) do
          npc
        else
          %{npc | inventory: [item_instance | npc.inventory]}
        end

      _ ->
        npc
    end
  end

  defp take_message(%{msg: msg} = _rule, item) when is_list(msg) and msg != [],
    do: Enum.random(msg)

  defp take_message(_rule, item), do: "你给了#{item.name}。"

  # 拒绝文案：优先使用规则 fail_msg 台词池，缺省回退泛化拒绝语
  defp failure_message(%{fail_msg: fail_msg} = rule, item)
       when is_list(fail_msg) and fail_msg != [],
       do: Enum.random(fail_msg)

  defp failure_message(%{kind: "any"} = rule, _item), do: refuse_message(nil)
  defp failure_message(_rule, item), do: refuse_message(item)

  defp refuse_message(nil), do: "对方不肯收下。"
  defp refuse_message(item), do: "对方不收#{item.name}。"
  defp from_drop_message(), do: "物品不在房间中。"

  defp handle_normal_give(conn, character, item_instance, data, from_name) do
    item = Kantele.World.Item.fetch(item_instance.item_id)
    item_name = item.name

    case item_instance do
      nil ->
        deny(conn, from_name)

      _ ->
        inventory = [item_instance | character.inventory]
        character = %{character | inventory: inventory}

        send(
          Map.get(data, :reply_to),
          %Event{
            from_pid: self(),
            topic: "give/result",
            data: %{
              ok: true,
              item_id: item_instance.item_id,
              instance_id: item_instance.id,
              to_id: character.id,
              from_id: Map.get(data, :from_id)
            }
          }
        )

        Records.save(character)

        conn
        |> put_character(character)
        |> render(CommandView, "text", %{text: "#{from_name}给你#{item_name}。\n"})
        |> prompt(CommandView, "prompt", %{})
    end
  end

  defp handle_xiaoer_give(conn, npc, item_instance, data, from_name) do
    reply_to = Map.get(data, :reply_to)
    from_id = Map.get(data, :from_id)

    # 在 NPC 进程验证物品，通过则让给予者进程处理状态更新
    case Xiaoer.validate_give(npc, item_instance) do
      {:ok, action} ->
        # 发送给给予者进程处理
        send(reply_to, %Event{
          from_pid: self(),
          topic: "xiaoer/process_give",
          data: %{
            action: action,
            item_id: item_instance.item_id,
            instance_id: item_instance.id,
            npc_id: npc.id,
            npc_pid: self(),
            from_id: from_id
          }
        })

        # NPC 即时回应
        conn
        |> put_character(conn.character)
        |> render(CommandView, "text", %{
          text: "店小二接过#{Xiaoer.item_name(item_instance)}，正在为您办理...\n"
        })
        |> prompt(CommandView, "prompt", %{})

      {:error, msg} ->
        send(reply_to, %Event{
          from_pid: self(),
          topic: "give/result",
          data: %{
            ok: false,
            item_id: item_instance.item_id,
            instance_id: item_instance.id,
            to_id: npc.id,
            from_id: Map.get(data, :from_id),
            reason: msg
          }
        })

        conn
        |> put_character(conn.character)
        |> render(CommandView, "text", %{text: msg <> "\n"})
        |> prompt(CommandView, "prompt", %{})
    end
  end

  defp deny(conn, from_name) do
    conn
    |> render(CommandView, "text", %{text: "#{from_name}递来东西，但你无法接受。\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  # ---- 给予者端：处理店小二业务（更新自身 meta）----

  def xiaoer_process_give(conn, %{data: %{action: action}} = event) do
    character = conn.character

    case do_xiaoer_action(character, action, event.data) do
      {:ok, new_character, msg} ->
        send(
          Map.get(event.data, :npc_pid) || :ignore,
          %Event{
            from_pid: self(),
            topic: "xiaoer/give_result",
            data: %{ok: true, msg: msg, from_id: character.id}
          }
        )

        conn
        |> put_character(new_character)
        |> render(CommandView, "text", %{text: msg <> "\n"})
        |> prompt(CommandView, "prompt", %{})

      {:error, msg} ->
        conn
        |> render(CommandView, "text", %{text: msg <> "\n"})
        |> prompt(CommandView, "prompt", %{})
    end
  end

  defp do_xiaoer_action(character, :pay_rent, data) do
    amount = data.amount
    rent_paid = PlayerMeta.get_temp(character.meta, "rent_paid") || 0
    new_rent = rent_paid + amount

    new_meta = PlayerMeta.put_temp(character.meta, "rent_paid", new_rent)
    new_character = %{character | meta: new_meta}
    Records.save(new_character)

    change = amount - Xiaoer.rent_per_night()

    msg =
      if change > 0 do
        "多谢客官，找您 #{change} 文钱。您已预付 #{new_rent} 文房钱。"
      else
        "多谢客官，您已预付 #{new_rent} 文房钱。"
      end

    {:ok, %{character | meta: new_meta}, msg}
  end

  defp do_xiaoer_action(character, :exchange_item, data) do
    item_key = data.item_key
    exchange = Map.get(Xiaoer.exchange_items(), item_key)

    if exchange == nil do
      {:error, "没有这个兑换项目。"}
    else
      points = Kantele.Character.PlayerMeta.jifen(character.meta)

      if points >= exchange.cost do
        new_points = points - exchange.cost
        new_meta = Kantele.Character.PlayerMeta.put_jifen(character.meta, new_points)
        new_character = %{character | meta: new_meta}

        # 创建物品实例给玩家
        case Kantele.World.Items.get(exchange.item) do
          {:ok, item_template} ->
            item_instance = %Kalevala.World.Item.Instance{
              id: Kalevala.World.Item.Instance.generate_id(),
              item_id: exchange.item,
              created_at: DateTime.utc_now()
            }

            new_character = %{
              new_character
              | inventory: [item_instance | new_character.inventory]
            }

            Kantele.Character.Records.save(new_character)

            {:ok, new_character, "兑换成功！您获得了 #{exchange.name}。"}

          _ ->
            {:error, "兑换物品不存在，请联系巫师。"}
        end
      else
        {:error, "您的积分不足，需要 #{exchange.cost} 点。"}
      end
    end
  end

  defp do_xiaoer_action(character, :dispose_corpse, _data) do
    # 尸体处理：直接丢弃（已从给予者背包移除）
    {:ok, character, "店小二拖着尸体拖到了后院。"}
  end

  # ---- 赠与端 ----

  def result(conn, %{data: %{ok: true, from_id: from_id, instance_id: instance_id}} = _event) do
    character = conn.character

    if from_id == character.id do
      inventory =
        Enum.reject(character.inventory, fn item_instance ->
          item_instance.id == instance_id
        end)

      character = %{character | inventory: inventory}
      Records.save(character)

      conn
      |> put_character(character)
      |> render(CommandView, "text", %{text: "你把东西交给了对方。\n"})
      |> prompt(CommandView, "prompt", %{})
    else
      conn
    end
  end

  def result(conn, %{data: %{ok: false}}) do
    conn
    |> render(CommandView, "text", %{text: "对方不肯收下。\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  def result(conn, _event), do: conn

  # ---- #992 洪七公配偶链：授配偶 xianglong-zhang + improve_skill ----
  # NPC 进程向配偶 pid 发 hongqigong/spouse_grant 事件，配偶进程自行落地。
  def hongqigong_spouse_grant(conn, %{
        data: %{
          from_id: from_id,
          can_learn_set: can_learn_set,
          improve_skill_batch: improve_skill_batch,
          message: message
        }
      }) do
    character = conn.character

    if from_id == character.id do
      character =
        character
        |> set_can_learn_map(can_learn_set || %{})
        |> improve_skill_batch(improve_skill_batch || %{})

      Records.save(character)

      conn
      |> put_character(character)
      |> render(CommandView, "text", %{text: message || "\n洪七公同意传授你「降龙十八掌」。\n"})
      |> prompt(CommandView, "prompt", %{})
    else
      conn
    end
  end

  # ---- 跟随者转让赠与端：give_character/result（Task #1297）----
  # 确认跟随者转让后，从自己的 meta.followers 移除该跟随者
  def result_character(conn, %{data: %{ok: true, follower_id: follower_id}}) do
    character = conn.character
    followers = Map.get(character.meta, :followers, [])

    new_followers = Enum.reject(followers, fn f -> f.id == follower_id end)

    if length(new_followers) != length(followers) do
      character = %{character | meta: %{character.meta | followers: new_followers}}
      Records.save(character)

      conn
      |> put_character(character)
      |> render(CommandView, "text", %{text: "你把跟随者交给了对方。\n"})
      |> prompt(CommandView, "prompt", %{})
    else
      conn
    end
  end

  def result_character(conn, %{data: %{ok: false}}) do
    conn
    |> render(CommandView, "text", %{text: "对方不肯接受跟随者。\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  def result_character(conn, _event), do: conn

  # ---- 背着的非活体角色交给 NPC（LPC give.c 角色对象分支）----

  # NPC 侧收受端：把 `room/give_carried_character` 转来的角色对象交给
  # NPC 的 `accept_object` 等效实现（当前只有欧阳克有角色类 accept 规则）。
  #
  # LPC `give.c` 的角色对象路径没有「物品进背包」这一步 —— 由
  # `accept_object` 自己决定把她送到哪里（欧阳克是 `ob->move(丽春院)`），
  # 因此这里不做通用转移，只按 accept 规则分发。
  def accept_character(conn, %{data: %{carried: carried} = data}) do
    npc = conn.character

    case character_accept_rule(npc) do
      {:ouyangke_woman, rule} ->
        Kantele.World.OuyangkeAccept.handle(conn, npc, carried, data, data[:from_name], rule)

      nil ->
        # LPC 通用 `::accept_object` 对非物品对象返回 0 → 「$n不肯要$N的…」
        reply_character_object(data, %{ok: false, reason: "#{npc.name}不肯要。"})
        conn
    end
  end

  # 角色类 accept 规则：只认 kind 是「角色对象」语义的那几种。
  defp character_accept_rule(npc) do
    rules = (npc.meta && Map.get(npc.meta, :accept)) || []

    Enum.find_value(rules, fn
      %{kind: "ouyangke_woman"} = rule -> {:ouyangke_woman, rule}
      _ -> nil
    end)
  end

  # 赠与端回执：结算 shen / 银两 / can_learn，并从 meta.carrying 移除。
  # 此外支持 object 类 accept（如洪七公食物）：移除 inventory 实例、
  # 设置 can_learn 标记、批量加点 improve_skill、渲染自定义 message。
  def result_character_object(conn, %{data: %{ok: true} = data}) do
    character = conn.character
    carried_id = Map.get(data, :carried_id)
    instance_id = Map.get(data, :instance_id)

    character =
      character
      |> Carry.remove(carried_id)
      |> remove_instance(instance_id)
      |> add_coins(Map.get(data, :coins) || 0)
      |> add_shen(Map.get(data, :shen_delta) || 0)
      |> bump_can_learn(Map.get(data, :can_learn_add) || 0)
      |> set_can_learn_map(Map.get(data, :can_learn_set) || %{})
      |> improve_skill_batch(Map.get(data, :improve_skill_batch) || %{})
      |> apply_stats_delta(Map.get(data, :stats_delta) || %{})
      |> apply_family_patch(Map.get(data, :family_patch) || %{})
      |> delete_temp_keys(Map.get(data, :temp_delete) || [])
      |> add_temp_keys(Map.get(data, :temp_add) || %{})
      |> set_temp_keys(Map.get(data, :temp_set) || %{})
      |> delete_marks(Map.get(data, :delete_marks) || [])
      |> grant_items(Map.get(data, :grant_items) || [])

    # LPC 第 264-268 行：count > 10 → tell_object + set ke
    {character, ke_line} = maybe_unlock_lingshe(character)

    Records.save(character)

    conn = put_character(conn, character)

    conn =
      if ke_line do
        render(conn, CommandView, "text", %{text: ke_line})
      else
        conn
      end

    # 物品 accept（如洪七公食物）：用 data.message；角色 accept（如欧阳克）：用默认文案
    # 注意 `and`/`not` 要求布尔操作数：instance_id 是字符串、carried_id 是字符串，
    # 直接写 `x and not y` 会抛 BadBooleanError。用 != nil / == nil 判空。
    text =
      if Map.get(data, :instance_id) != nil and Map.get(data, :carried_id) == nil do
        Map.get(data, :message) || "你把东西交给了对方。\n"
      else
        "#{Map.get(data, :carried_name) || "她"}已经被带走了。\n"
      end

    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  def result_character_object(conn, %{data: data}) do
    reason = Map.get(data, :reason) || "对方不肯要。"

    conn
    |> render(CommandView, "text", %{text: reason <> "\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  def result_character_object(conn, _event), do: conn

  # #995：apply stats_delta（combat_exp/potential/score/weiwang/gongxian/shen 等增量写入 character.meta.stats）
  defp apply_stats_delta(character, delta) when is_map(delta) and map_size(delta) > 0 do
    stats = character.meta.stats || %Kantele.Character.Stats{}

    new_stats =
      Enum.reduce(delta, stats, fn {key, value}, acc ->
        case acc do
          %Kantele.Character.Stats{} = s ->
            case key do
              :combat_exp -> %{s | combat_exp: (s.combat_exp || 0) + value}
              :potential -> %{s | potential: (s.potential || 0) + value}
              :score -> %{s | score: (s.score || 0) + value}
              :weiwang -> %{s | weiwang: (s.weiwang || 0) + value}
              :gongxian -> %{s | gongxian: (s.gongxian || 0) + value}
              :shen -> %{s | shen: (s.shen || 0) + value}
              _ -> s
            end

          _ ->
            acc
        end
      end)

    %{character | meta: %{character.meta | stats: new_stats}}
  end

  defp apply_stats_delta(character, _delta), do: character

  # #995：apply family_patch（beggarlvl/title 写入 character.meta.family）
  defp apply_family_patch(character, patch) when is_map(patch) and map_size(patch) > 0 do
    family = character.meta.family || %{}
    new_family = Map.merge(family, patch)
    %{character | meta: %{character.meta | family: new_family}}
  end

  defp apply_family_patch(character, _patch), do: character

  # #995：delete_temp_keys（从 character.meta.temp 删除 have_cloth/newtitle 等标记）
  defp delete_temp_keys(character, keys) when is_list(keys) and length(keys) > 0 do
    temp = Map.get(character.meta, :temp) || %{}
    new_temp = Map.drop(temp, keys)
    %{character | meta: %{character.meta | temp: new_temp}}
  end

  defp delete_temp_keys(character, _keys), do: character

  # #56 赠与回执删除持久 marks（LPC who->delete("job/hz_cuprum_ore")）。
  defp delete_marks(character, keys) when is_list(keys) and length(keys) > 0 do
    marks = Map.get(character.meta, :marks) || %{}
    %{character | meta: %{character.meta | marks: Map.drop(marks, keys)}}
  end

  defp delete_marks(character, _keys), do: character

  # #57 赠与回执发放实物（LPC `command("give ... to " + who->query("id"))`）。
  defp grant_items(character, item_ids) when is_list(item_ids) and item_ids != [] do
    Enum.reduce(item_ids, character, fn item_id, acc ->
      case Items.get(item_id) do
        {:ok, _item} ->
          instance = %Item.Instance{
            id: Item.Instance.generate_id(),
            item_id: item_id,
            created_at: DateTime.utc_now()
          }

          %{acc | inventory: [instance | acc.inventory]}

        _ ->
          acc
      end
    end)
  end

  defp grant_items(character, _item_ids), do: character

  # 赠与回执的 temp 自增（LPC ob->add_temp("mark/朱", n)）。
  defp add_temp_keys(character, adds) when is_map(adds) and map_size(adds) > 0 do
    meta =
      Enum.reduce(adds, character.meta, fn {key, delta}, acc ->
        PlayerMeta.add_temp(acc, key, delta)
      end)

    %{character | meta: meta}
  end

  defp add_temp_keys(character, _adds), do: character

  # 赠与回执的 temp 写值（LPC ob->set_temp("mark/朱", 0)）。
  defp set_temp_keys(character, sets) when is_map(sets) and map_size(sets) > 0 do
    meta =
      Enum.reduce(sets, character.meta, fn {key, value}, acc ->
        PlayerMeta.put_temp(acc, key, value)
      end)

    %{character | meta: meta}
  end

  defp set_temp_keys(character, _sets), do: character

  defp reply_character_object(data, payload) do
    case Map.get(data, :reply_to) do
      pid when is_pid(pid) ->
        send(pid, %Event{
          from_pid: self(),
          topic: "give_character_object/result",
          data: payload
        })

        :ok

      _ ->
        :ok
    end
  end

  defp add_coins(character, 0), do: character

  defp add_coins(character, amount) do
    %{character | meta: %{character.meta | coins: (character.meta.coins || 0) + amount}}
  end

  defp add_shen(character, 0), do: character

  defp add_shen(character, delta) do
    stats = character.meta.stats
    %{character | meta: %{character.meta | stats: %{stats | shen: (stats.shen || 0) + delta}}}
  end

  defp bump_can_learn(character, 0), do: character

  defp bump_can_learn(character, amount) do
    key = "can_learn/lingshe-quan/count"
    marks = Map.get(character.meta, :marks) || %{}

    %{
      character
      | meta: Map.put(character.meta, :marks, Map.update(marks, key, amount, &(&1 + amount)))
    }
  end

  # LPC：`if (who->query("can_learn/lingshe-quan/count") > 10) { tell_object(...); set("can_learn/lingshe-quan/ke", 1); }`
  defp maybe_unlock_lingshe(character) do
    key = "can_learn/lingshe-quan/count"
    ke_key = "can_learn/lingshe-quan/ke"
    marks = Map.get(character.meta, :marks) || %{}

    if Map.get(marks, key, 0) > 10 and Map.get(marks, ke_key) != 1 do
      character = %{
        character
        | meta: Map.put(character.meta, :marks, Map.put(marks, ke_key, 1))
      }

      {character, "\n既然你帮了我这么多次,就传授你几手武功吧。\n"}
    else
      {character, nil}
    end
  end

  # 批量设置 can_learn 标记（如 can_learn/hong/xiaoyaoyou=1）
  defp set_can_learn_map(character, %{}), do: character

  defp set_can_learn_map(character, can_learn_set) do
    marks = Map.get(character.meta, :marks) || %{}

    new_marks =
      Enum.reduce(can_learn_set, marks, fn {key, value}, acc ->
        Map.put(acc, key, value)
      end)

    %{character | meta: %{character.meta | marks: new_marks}}
  end

  # 批量加点 improve_skill（如 improve_skill("martial-cognize", 1500000)）
  # 直接对 stats.skills 做 Map.put(..., +points)，不走 LearnGate.improve_skill/2
  defp improve_skill_batch(character, %{}), do: character

  defp improve_skill_batch(character, batch) do
    stats = character.meta.stats

    skills =
      Enum.reduce(batch, stats.skills, fn {name, points}, acc ->
        Map.put(acc, name, Map.get(acc, name, 0) + points)
      end)

    %{character | meta: %{character.meta | stats: %{stats | skills: skills}}}
  end

  # ---- forge 议价结果（莫邪进程 → 玩家进程） ----
  # 玩家把材料/钱币交给莫邪后，莫邪进程通过 `forge/accept` 事件把回复与结算送达玩家：
  #   ok:true  → 玩家侧移除该物品实例（完成物理转移），展示莫邪回复
  #   ok:false → 莫邪拒收，物品仍在玩家背包，仅展示拒绝文案

  def forge_accept(conn, %{data: %{ok: true, instance_id: instance_id, message: message} = data}) do
    character = conn.character

    inventory =
      Enum.reject(character.inventory, fn item_instance -> item_instance.id == instance_id end)

    character = %{character | inventory: inventory}

    # 乾坤袋：炼成给袋 / 已有背包则 +5 格
    {character, message} = grant_or_upgrade(character, data, message)

    Records.save(character)

    conn
    |> put_character(character)
    |> render(CommandView, "text", %{text: message})
    |> prompt(CommandView, "prompt", %{})
  end

  # 炼成如意乾坤袋：直接入包（LPC `me->set("storage_bag", 1)` 的等价物）
  defp grant_or_upgrade(character, %{grant_item_id: item_id}, message) when is_binary(item_id) do
    instance = %Item.Instance{
      id: Item.Instance.generate_id(),
      item_id: item_id,
      created_at: DateTime.utc_now()
    }

    {%{character | inventory: [instance | character.inventory]}, message}
  end

  # 乾坤石强化背包：只改该玩家那件背包实例的 meta（`Forging.upgrade_bag/2`），
  # 不动全局物品定义，否则一个玩家的升级会摊到所有人身上。
  defp grant_or_upgrade(character, %{upgrade_bag: delta}, message) when is_integer(delta) do
    {character, extra} = Forging.upgrade_bag(character, delta)
    capacity = Backpack.capacity(character.meta.stats.combat_exp, extra)

    {character, message <> "一道华光闪过，你的背包空间增加了，当前容量 #{capacity} 格。\n"}
  end

  defp grant_or_upgrade(character, _data, message), do: {character, message}

  def forge_accept(conn, %{data: %{ok: false, message: message}} = _event) do
    conn
    |> render(CommandView, "text", %{text: message})
    |> prompt(CommandView, "prompt", %{})
  end

  # ---- forge 退款（莫邪进程 → 玩家进程，对应 LPC do_answer 干将不在场 / time_out 超时） ----
  # 莫邪把材料与定金一并交还玩家：重新入背包并落盘。
  # `message` 可覆盖默认文案（超时退款用「想好再来吧」那条）。
  def forge_refund(conn, %{data: data} = _event) do
    material_instance = Map.get(data, :material_instance)
    money_instance = Map.get(data, :money_instance)
    message = Map.get(data, :message) || "莫邪把材料与定金交还给了你。\n"
    character = conn.character

    inventory =
      character.inventory
      |> then(fn inv -> if money_instance, do: [money_instance | inv], else: inv end)
      |> then(fn inv -> if material_instance, do: [material_instance | inv], else: inv end)

    character = %{character | inventory: inventory}
    Records.save(character)

    conn
    |> put_character(character)
    |> render(CommandView, "text", %{text: message})
    |> prompt(CommandView, "prompt", %{})
  end

  # 干将的私有提示（LPC `tell_rules` 的 tell_object）
  def forge_notice(conn, %{data: %{text: text}}) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  # ---- 转世献丹回执（地藏王进程 → 玩家进程）----
  # 地藏王收下精元丹后，通过 `reborn/give-jingyuandan` 事件送达玩家：
  #   校验 SkyPass + DiZangPass → 销毁精元丹 → 逐个遍历六道轮回 → 无间道

  # LPC `dizangwang.c:243-262` accept_object() 里连着 7 次 `me->move(...)`：
  # 天道 → 地狱道 → 人间道 → 饿鬼道 → 畜生道 → 修罗道 → 无间道。
  # 之前 Ex 直接一跳到无间道，跳过了这 6 个房间。
  @six_paths [
    {"death:tiandao", "天极道"},
    {"death:diyudao", "地狱道"},
    {"death:rendao", "人间道"},
    {"death:eguidao", "饿鬼道"},
    {"death:chushengdao", "畜生道"},
    {"death:xiuluodao", "修罗道"},
    {"death:wujiandao", "无间道"}
  ]

  @doc "六道轮回逐房遍历表（含终点无间道），对应 LPC `accept_object` 的 7 次 move()"
  def six_paths, do: @six_paths

  @doc "按 LPC 顺序连续 7 次 `Teleport.teleport/2`，每房留一句掠过文案"
  def traverse_six_paths(conn) do
    Enum.reduce(@six_paths, conn, fn {room_id, name}, acc ->
      acc
      |> Teleport.teleport(room_id)
      |> Helpers.render_to_player("你眼前一花，六道轮回转过#{name}……\n")
    end)
  end

  def reborn_give_jingyuandan(conn, %{
        data: %{item_id: item_id, instance_id: instance_id, from_id: from_id}
      }) do
    character = conn.character

    if from_id == character.id do
      env = character.meta.env || %{}
      sky_pass = Map.get(env, :SkyPass) == true
      dizang_pass = Map.get(env, :DiZangPass) == true

      cond do
        sky_pass and dizang_pass ->
          # 销毁精元丹（LPC destruct(ob)）
          inventory = Enum.reject(character.inventory, fn inst -> inst.id == instance_id end)
          character = %{character | inventory: inventory}
          Records.save(character)

          # 江湖传闻
          Communication.announce("rumor", "#{character.name}将精元丹献给地藏王，六道轮回轰然转动！")

          # 逐个遍历六道轮回 7 个房间，最终落在无间道（LPC 的 7 次 move()）。
          # 注意：不要在这里再 put_character(conn.character) —— Teleport 已把最新
          # 角色写进 private.update_character，用旧的 conn.character 覆盖会把
          # room_id 退回献丹前，令位移在 flush 时失效。
          traverse_six_paths(conn)
          |> render(CommandView, "text", %{text: "精元丹护住你的元神，你进入六道轮回，来到无间道……\n"})
          |> prompt(CommandView, "prompt", %{})

        true ->
          conn
          |> render(CommandView, "text", %{text: "地藏王道：无功不受禄，这个你还是自己留着吧。\n"})
          |> prompt(CommandView, "prompt", %{})
      end
    else
      conn
    end
  end

  # ---- 锁阳丹药引回执（阎罗进程 → 玩家进程）----
  # 阎罗收下药引后，通过 `suoyangdan/give-ingredient` 事件送达玩家：
  #   玩家侧移除该物品实例，按 Quest.add_item/4 追踪收集进度；
  #   四味齐备时置位 Quest.set_solved/2，发放奖励（exp/potential/寰宇天晶）。
  #
  # LPC `yanluo.c` accept_object() 里连着检查 4 味药引，全部齐备后置位
  # over_quest/hell_quest/锁阳丹=1，给予寰宇天晶并奖励经验/潜能。
  @suoyangdan_items ~w(longdan hugu yumao jiake)a

  @doc "锁阳丹四味药引 item_id 表（与 UCL 物品定义键一致）"
  def suoyangdan_items, do: @suoyangdan_items

  def suoyangdan_give_ingredient(conn, %{
        data: %{
          item_id: item_id,
          instance_id: instance_id,
          from_id: from_id,
          from_name: from_name
        }
      }) do
    character = conn.character

    if from_id == character.id and item_id in @suoyangdan_items do
      # 移除该药引实例（LPC destruct(ob)）
      inventory = Enum.reject(character.inventory, fn inst -> inst.id == instance_id end)

      quests0 = PlayerMeta.quests(character.meta)
      spec = %{file: "hell_quest/锁阳丹", item: @suoyangdan_items}

      # 追踪收集进度（Quest.add_item/4 要求 item 在 spec.item 声明过）
      case Quest.add_item(quests0, spec, item_id, 1) do
        {:ok, quests1} ->
          all_collected? =
            Enum.all?(@suoyangdan_items, fn iid ->
              Quest.get_item(quests1, spec, iid) >= 1
            end)

          if all_collected? do
            # 四味齐备：置位已解、发放奖励、赠予寰宇天晶
            {quests2, rewards} = complete_suoyangdan(quests1, character.meta.stats)

            stats = character.meta.stats

            stats = %{
              stats
              | combat_exp: stats.combat_exp + (Map.get(rewards, :exp) || 0),
                potential: stats.potential + (Map.get(rewards, :potential) || 0),
                score: stats.score + (Map.get(rewards, :score) || 0),
                weiwang: stats.weiwang + (Map.get(rewards, :weiwang) || 0),
                gongxian: stats.gongxian + (Map.get(rewards, :gongxian) || 0)
            }

            coins = (character.meta.coins || 0) + (Map.get(rewards, :coins) || 0)

            # 赠予寰宇天晶
            tianjing_instance = %Kalevala.World.Item.Instance{
              id: Kalevala.World.Item.Instance.generate_id(),
              item_id: "tianjing",
              created_at: DateTime.utc_now()
            }

            inventory = [tianjing_instance | inventory]

            character =
              character
              |> Map.put(:inventory, inventory)
              |> Map.put(:meta, %{
                character.meta
                | stats: stats,
                  coins: coins,
                  quests: quests2
              })

            Records.save(character)

            Communication.announce(
              "rumor",
              "#{character.name}为阎罗备齐锁阳丹四味药引，阎罗赐予寰宇天晶一块！\n"
            )

            conn
            |> put_character(character)
            |> render(
              CommandView,
              "text",
              %{
                text:
                  "十殿阎罗大喜道：「这下四种原料都已备齐，终于可以开始炼制老大要的锁阳丹了！多亏有你的帮助啊，这个是以前我从蓬莱仙山得来的宝物，留着也没用，就当是酬劳好了。」\n" <>
                    "你把东西交给了#{from_name || "十殿阎罗"}。\n" <>
                    "任务完成！（实战经验+#{Map.get(rewards, :exp) || 0} 潜能+#{Map.get(rewards, :potential) || 0} 阅历+#{Map.get(rewards, :score) || 0} 威望+#{Map.get(rewards, :weiwang) || 0} 门派贡献+#{Map.get(rewards, :gongxian) || 0}）\n" <>
                    "你获得了寰宇天晶。\n"
              }
            )
            |> prompt(CommandView, "prompt", %{})
          else
            # 尚未齐备：只记录进度，药引已收下
            character =
              character
              |> Map.put(:inventory, inventory)
              |> Map.put(:meta, %{character.meta | quests: quests1})

            Records.save(character)

            conn
            |> put_character(character)
            |> render(
              CommandView,
              "text",
              %{text: "十殿阎罗 nods：「这味药引可用，还差其他原料，你继续寻找。」\n"}
            )
            |> prompt(CommandView, "prompt", %{})
          end

        {:error, _reason} ->
          # Quest.add_item 失败（如任务不在办中）：不消耗物品，提示
          conn
          |> render(CommandView, "text", %{text: "十殿阎罗道：这差事你似乎还未领取，先去问我「锁阳丹」。\n"})
          |> prompt(CommandView, "prompt", %{})
      end
    else
      conn
    end
  end

  defp complete_suoyangdan(quests, stats) do
    # 置位已解 + 连续计数 +1
    quests =
      case Quest.set_solved(quests, %{file: "hell_quest/锁阳丹"}) do
        {:ok, qs} -> qs
        _ -> quests
      end

    quests = Quest.del_todo(quests, "hell_quest/锁阳丹") |> Quest.bump_quest_count()

    # 奖励：参照 LPC 给予经验/潜能/阅历，这里用 fixed 档位
    rewards = %{exp: 5000, potential: 2000, score: 1000, weiwang: 50, gongxian: 100, coins: 0}

    {quests, rewards}
  end

  # ---- 炼丹房小童收草药回执（小童进程 → 玩家进程）----
  # LPC d/beijing/npc/liandan_tongzi.c:83-111 accept_object() 的四道门与奖励。
  # 玩家侧才能安全改 temp/stats/inventory 并落盘，NPC 侧只投递事件。
  def liandan_caiyao(conn, %{
        data: %{item_id: item_id, instance_id: instance_id, from_id: from_id} = data
      }) do
    character = conn.character

    if from_id == character.id do
      caiyao = liandan_temp(character.meta.temp, :caiyao) || 0
      room_id = Map.get(data, :room_id) || character.room_id

      cond do
        caiyao < 1 ->
          npc_say(conn, room_id, "小童说道：我什么时候叫你拿这个给我的？")

        caiyao == 1 ->
          npc_say(conn, room_id, "小童说道：是谁帮你找的东西来敷衍我，别以为我小就好骗。")

        true ->
          item =
            case Items.get(item_id),
              do:
                (
                  {:ok, found} -> found
                  _ -> nil
                )

          if item && String.contains?(item.name, "不知名草药") do
            liandan_caiyao_success(conn, character, room_id, instance_id)
          else
            npc_say(conn, room_id, "小童说道：你欺我小啊？拿这种东西骗我。\n")
          end
      end
    else
      conn
    end
  end

  defp liandan_caiyao_success(conn, character, room_id, instance_id) do
    conn =
      conn
      |> npc_say(room_id, "小童说道：好吧，让我来给你加工。")
      |> npc_say(room_id, "小童说道：你现在直接去丹房炼丹（liandan）就行了。")

    exp = 2 + :rand.uniform(2) - 1
    pot = 1 + :rand.uniform(2) - 1
    stats = character.meta.stats || struct(Kantele.Character.Stats)
    new_stats = %{stats | combat_exp: stats.combat_exp + exp, potential: stats.potential + pot}

    # LPC：加完潜能后若超过 query_potential_limit() 则本次只报 1 点
    pot =
      if new_stats.potential > Kantele.Character.Stats.potential_limit(stats), do: 1, else: pot

    inventory = Enum.reject(character.inventory, fn inst -> inst.id == instance_id end)

    meta =
      character.meta
      |> PlayerMeta.delete_temp(:caiyao)
      |> PlayerMeta.put_temp(:liandan, 2)
      |> Map.put(:stats, new_stats)

    character = %{character | inventory: inventory, meta: meta}
    Records.save(character)

    conn
    |> put_character(character)
    |> render(
      CommandView,
      "text",
      %{text: "你获得了#{liandan_number(exp)}点经验和#{liandan_number(pot)}点潜能。\n"}
    )
    |> prompt(CommandView, "prompt", %{})
  end

  defp npc_say(conn, room_id, text) when is_binary(room_id) do
    Helpers.broadcast_vision(conn, room_id, text)
  end

  defp npc_say(conn, _room_id, _text), do: conn

  defp liandan_temp(temp, key) do
    case Map.get(temp || %{}, key) || Map.get(temp || %{}, to_string(key)) do
      nil ->
        nil

      value when is_binary(value) ->
        case Integer.parse(value),
          do:
            (
              {n, ""} -> n
              _ -> nil
            )

      value ->
        value
    end
  end

  defp liandan_number(1), do: "一"
  defp liandan_number(2), do: "二"
  defp liandan_number(3), do: "三"
  defp liandan_number(n), do: to_string(n)

  # ---- 猎人收捕兽夹回执（猎人进程 → 玩家进程）----
  # 猎人收下捕兽夹后，通过 `hunter/give-trap` 事件送达玩家：
  #   玩家侧移除该捕兽夹实例（LPC accept_object 返回 1 → 物品移入猎人背包），
  #   并置位 marks/hunter（LPC 的 set_temp("marks/hunter", 1)），
  #   使 ask hunter about hunting / learn hunting 猎人 的门控放行。
  #
  # LPC `d/hengyang/npc/hunter.c` accept_object()：
  #   if (ob->query("id") == "bushou jia") {
  #     command("nod");
  #     say "这个我正用得着……可以教你一些捕猎技巧和驭兽之术";
  #     me->set_temp("marks/hunter", 1);
  #     return 1;   // 物品随之移入猎人背包（玩家不再持有）
  #   }
  def hunter_give_trap(conn, %{
        data: %{item_id: _item_id, instance_id: instance_id, from_id: from_id}
      }) do
    character = conn.character

    if from_id == character.id do
      # 移除捕兽夹实例（LPC accept_object 返回 1 → 物品移入猎人背包，玩家侧销毁）
      inventory = Enum.reject(character.inventory, fn inst -> inst.id == instance_id end)

      # 置位 marks/hunter（持久化 + 会话级，兼容重登与旧存档）
      new_meta =
        character.meta
        |> PlayerMeta.put_mark("hunter", 1)
        |> PlayerMeta.put_temp("marks/hunter", 1)

      character =
        character
        |> Map.put(:inventory, inventory)
        |> Map.put(:meta, new_meta)

      Records.save(character)

      conn
      |> put_character(character)
      |> render(CommandView, "text", %{
        text: "你把捕兽夹交给了猎人。\n猎人点点头道：这个我正用得着，我教你捕猎技巧和驭兽之术。\n"
      })
      |> prompt(CommandView, "prompt", %{})
    else
      conn
    end
  end

  # ---- 觉远大师收「楞伽经」回执（NPC 进程 → 玩家进程）----
  # LPC jue-yuan.c accept_object：
  #   始终 destruct(ob) 经书；
  #   持 can_learn/jiuyang-shengong/kunlun 且未持 can_learn/jiuyang-shengong/shaolin：
  #     置 can_learn/jiuyang-shengong/shaolin，tell_object「觉远同意传授你「少林九阳功」」，
  #     improve_skill(martial-cognize, 1500000) = 本引擎 +1 级
  #   持 kunlun 且已持 shaolin：仅收书，无额外动作
  #   未持 kunlun：仍收书，不置 shaolin mark
  def shaolin_lengjia_give(conn, %{
        data: %{
          item_id: _item_id,
          instance_id: instance_id,
          from_id: from_id
        }
      }) do
    character = conn.character

    if from_id != character.id do
      conn
    else
      marks = Map.get(character.meta, :marks) || %{}
      has_kunlun = Map.get(marks, "can_learn/jiuyang-shengong/kunlun") not in [nil, 0, false]
      has_shaolin = Map.get(marks, "can_learn/jiuyang-shengong/shaolin") not in [nil, 0, false]

      # 始终移除经书实例（LPC destruct(ob)）
      inventory = Enum.reject(character.inventory, fn inst -> inst.id == instance_id end)
      character = %{character | inventory: inventory}

      cond do
        has_kunlun and not has_shaolin ->
          # 置位 can_learn/jiuyang-shengong/shaolin，通知玩家可从觉远学少林九阳功
          meta =
            character.meta
            |> PlayerMeta.put_mark("can_learn/jiuyang-shengong/shaolin", 1)

          # improve_skill("martial-cognize", 1500000) → 本引擎 +1 级
          stats =
            case Kantele.Character.SkillUpgrade.improve(character.meta.stats, "martial-cognize") do
              {new_stats, _} -> new_stats
              _ -> character.meta.stats
            end

          character =
            character
            |> Map.put(:meta, %{character.meta | marks: meta, stats: stats})

          Records.save(character)

          conn
          |> put_character(character)
          |> render(CommandView, "text", %{
            text:
              "你把「楞伽经」交给了觉远大师。\n觉远大师满脸欢喜地对你道：施主宅心仁厚，日后必有大成，贫僧多谢了。\n无数好事之人贪图于此，乃是为了这本经书里所记载的一门武功。\n施主为人忠厚正直，倘若不嫌弃，贫僧倒是可以将这门武功的一部分传授于你。\n{HIC}觉远同意传授你「少林九阳功」。{NOR}\n"
          })
          |> prompt(CommandView, "prompt", %{})

        has_kunlun and has_shaolin ->
          conn
          |> put_character(character)
          |> render(CommandView, "text", %{
            text: "你把「楞伽经」交给了觉远大师。\n觉远大师 nods：多谢，多谢。\n"
          })
          |> prompt(CommandView, "prompt", %{})

        true ->
          # 未持 kunlun mark：仍收书，不置 shaolin mark
          conn
          |> put_character(character)
          |> render(CommandView, "text", %{
            text: "你把「楞伽经」交给了觉远大师。\n觉远大师 nods：多谢，多谢。\n"
          })
          |> prompt(CommandView, "prompt", %{})
      end
    end
  end

  # ---- 少林三老收黑索/赐物回执（NPC 进程 → 玩家进程）----
  # 三老收下黑索或赐物后，通过 `shaolin_du/destruct-item` 事件送达玩家：
  #   玩家侧移除该物品实例（LPC accept_object 返回 1 → destruct(ob)，不进入 NPC 背包）。
  def shaolin_du_destruct_item(conn, %{
        data: %{item_id: _item_id, instance_id: instance_id, from_id: from_id}
      }) do
    character = conn.character

    if from_id == character.id do
      inventory = Enum.reject(character.inventory, fn inst -> inst.id == instance_id end)

      character = %{character | inventory: inventory}
      Records.save(character)

      conn
      |> put_character(character)
      |> render(CommandView, "text", %{text: "你把东西交给了对方，对方点了点头说：「甚好，甚好。」\n"})
      |> prompt(CommandView, "prompt", %{})
    else
      conn
    end
  end

  # ---- 昆仑何足道收还两极剑回执（NPC 进程 → 玩家进程）----
  # LPC hezudao.c accept_object：两极剑 destruct(ob) 不进 NPC 背包；
  #   嫡传（family.master_id == "kunlun_hezudao"）→ "很好，很好！"
  #   非嫡传 → "多谢这位<respect>将我的宝剑交回。"
  def kunlun_liangji_return(
        conn,
        %{data: %{item_id: _item_id, instance_id: instance_id, from_id: from_id}}
      ) do
    character = conn.character

    if from_id == character.id do
      # 销毁两极剑实例（LPC destruct(ob)，物品不进 NPC 背包）
      inventory = Enum.reject(character.inventory, fn inst -> inst.id == instance_id end)
      character = %{character | inventory: inventory}
      Records.save(character)

      text =
        if hezudao_disciple?(character) do
          "何足道接过两极剑，说道：「很好，很好！」\n"
        else
          respect = Kantele.World.NpcActions.Helpers.respect(character)
          "何足道接过两极剑，说道：「多谢这位#{respect}将我的宝剑交回。」\n"
        end

      conn
      |> put_character(character)
      |> render(CommandView, "text", %{text: text})
      |> prompt(CommandView, "prompt", %{})
    else
      conn
    end
  end

  # 何足道嫡传：family.master_id 为 NPC id。UCL loader 里 NPC id 是 "kunlun_hezudao"，
  # 但 LPC 原文用 id "he zudao"，两者都接受（兼容历史存档）。
  defp hezudao_disciple?(%{meta: %{family: family}}) when is_map(family) do
    master_id = Map.get(family, :master_id) || Map.get(family, "master_id")

    master_id in ["kunlun_hezudao", "he zudao"]
  end

  defp hezudao_disciple?(_character), do: false

  # ---- #914 鸠摩智收六脉神剑谱回执（NPC 进程 → 玩家进程）----
  # LPC jiumozhi.c:176-212 accept_object：
  #   已会火焰刀 → 拒收「我已经没什么可教给你了，还来凑什么热闹？」（物品不销毁）
  #   雪山派后辈 → skybook +8，说「原来是我雪山的后辈！」
  #   skybook += 1+random(6)；<10 → 「谢谢施主送来的六脉剑谱。」+ heihei（销毁）
  #   >=10 → haha + 学会「火焰刀」+ set_skill("huoyan-dao",10)（销毁）
  def jiumozhi_book_accepted(
        conn,
        %{data: %{from_id: from_id, instance_id: instance_id} = data}
      ) do
    character = conn.character

    if from_id == character.id do
      stats = character.meta.stats
      npc_name = Map.get(data, :npc_name) || "鸠摩智"
      room_id = Map.get(data, :room_id)

      cond do
        Kantele.Character.Stats.skill(stats, "huoyan-dao") > 0 ->
          conn
          |> npc_say(room_id, npc_name, "我已经没什么可教给你了，还来凑什么热闹？")
          |> finish_prompt()

        true ->
          {character, conn} =
            if Kantele.World.NpcActions.Helpers.family_name(character) == "雪山派" do
              {add_skybook(character, 8), npc_say(conn, room_id, npc_name, "原来是我雪山的后辈！")}
            else
              {character, conn}
            end

          # LPC `me->add("skybook/tianlong/jiumozhi", 1 + random(6))`
          # `random(6)` = 0..5 → `1+random(6)` = 1..6，等价 ex 的 `:rand.uniform(6)`。
          # 旧写法 `1 + :rand.uniform(6)` = 2..7，偏高 1（雪山分支同样偏高）。
          character = add_skybook(character, :rand.uniform(6))
          counter = get_skybook(character)

          if counter < 10 do
            character = remove_instance(character, instance_id)
            Records.save(character)

            conn
            |> put_character(character)
            |> npc_say(room_id, npc_name, "谢谢施主送来的六脉剑谱。")
            |> npc_emote(room_id, npc_name, "嘿嘿一笑。")
            |> finish_prompt()
          else
            stats = Kantele.Character.Stats.set_skill(character.meta.stats, "huoyan-dao", 10)
            character = %{character | meta: %{character.meta | stats: stats}}
            character = remove_instance(character, instance_id)
            Records.save(character)

            conn
            |> put_character(character)
            |> npc_emote(room_id, npc_name, "哈哈大笑。")
            |> render(CommandView, "text", %{text: "\n鸠摩智同意传授你「火焰刀」。\n"})
            |> finish_prompt()
          end
      end
    else
      conn
    end
  end

  defp get_skybook(character) do
    Map.get(character.meta.env || %{}, "skybook/tianlong/jiumozhi", 0)
  end

  defp add_skybook(character, delta) do
    env =
      Map.put(
        character.meta.env || %{},
        "skybook/tianlong/jiumozhi",
        get_skybook(character) + delta
      )

    %{character | meta: %{character.meta | env: env}}
  end

  defp remove_instance(character, instance_id) do
    %{character | inventory: Enum.reject(character.inventory, &(&1.id == instance_id))}
  end

  defp npc_say(conn, room_id, npc_name, text) do
    if is_binary(room_id) do
      Helpers.broadcast_vision(conn, room_id, "#{npc_name}说道：#{text}\n")
    else
      render(conn, CommandView, "text", %{text: "#{npc_name}说道：#{text}\n"})
    end
  end

  defp npc_emote(conn, room_id, npc_name, action) do
    if is_binary(room_id) do
      Helpers.broadcast_vision(conn, room_id, "#{npc_name}#{action}")
    else
      conn
    end
  end

  defp finish_prompt(conn), do: prompt(conn, CommandView, "prompt", %{})

  # ---- #801 侠客岛雇助回执（NPC 进程 → 玩家进程）----
  # LPC renter.c:205-245：销毁钱币、把 helper 移进房间、置 owner/leader、
  # 维持心跳、清 pending、从可选列表移除 helper、发江湖传闻。
  def xiakedao_rent_returned(
        conn,
        %{data: %{from_id: from_id, helper: helper, instance_id: instance_id} = data}
      ) do
    character = conn.character

    if from_id == character.id do
      inventory = Enum.reject(character.inventory, fn inst -> inst.id == instance_id end)
      character = %{character | inventory: inventory}

      temp = character.meta.temp || %{}
      hired = Map.get(temp, "hire") || Map.get(temp, :hire) || []
      hired = if is_list(hired), do: hired ++ [helper], else: [helper]

      temp =
        temp
        |> Map.put("hire", hired)
        |> Map.delete("pending/rent")
        |> Map.delete("pending/rent/cost")
        |> Map.delete("pending/rent/helper")

      character = %{character | meta: %{character.meta | temp: temp}}
      Records.save(character)
      conn = put_character(conn, character)

      # LPC helper->move(environment()) + set_leader(me) + keep_heart_beat()。
      spawn_opts =
        case Map.get(conn.private || %{}, :xiakedao_spawn_helper) do
          fun when is_function(fun, 2) -> [spawn_hook: fun]
          _ -> []
        end

      helper_ref =
        case Kantele.World.XiakedaoHiredHelper.spawn(
               helper,
               Map.get(data, :npc_room_id) || character.room_id,
               spawn_opts
             ) do
          {:ok, ref} ->
            ref

          _ ->
            %{
              id: "xiakedao_helper:#{Map.get(helper, "id")}",
              name: Map.get(helper, "name"),
              pid: nil,
              room_id: Map.get(data, :npc_room_id) || character.room_id
            }
        end

      Kantele.Character.BeastState.update(helper_ref.id, fn state ->
        Map.merge(state || Kantele.Character.BeastState.empty(), %{
          owner_id: character.id,
          owner_name: character.name,
          leader_id: character.id,
          help_time: System.system_time(:second),
          renter: nil
        })
      end)

      if is_pid(helper_ref.pid) do
        send(helper_ref.pid, %Event{
          from_pid: self(),
          topic: "follow/set-leader",
          data: %{leader: %{id: character.id, pid: self(), name: character.name}}
        })
      end

      send(self(), %Event{
        from_pid: self(),
        topic: "follow/register",
        data: %{
          follower: %{
            id: helper_ref.id,
            pid: helper_ref.pid,
            name: helper_ref.name
          }
        }
      })

      Communication.announce("rumor", "#{character.name}在南海邀请到了一名侠客岛弟子。")
      conn
    else
      conn
    end
  end

  # ---- 大宗师绝招 quest 回执（NPC 进程 → 玩家进程）----
  # LPC dugu.c / huang.c accept_object：玩家交残本/九阴真经上下册，
  # 玩家进程落 can_learn flag 与练功奖励（NPC 侧看不到玩家 meta）。
  def ultra_give_item(conn, %{data: data}) do
    character = conn.character
    quest = Map.get(data, :quest)
    instance_id = Map.get(data, :instance_id)

    inventory =
      if is_nil(instance_id) do
        character.inventory
      else
        Enum.reject(character.inventory, &(&1.id == instance_id))
      end

    env = character.meta.env || %{}
    stats = character.meta.stats
    {env, stats, text} = ultra_quest_result(env, stats, quest)
    meta = %{character.meta | env: env, stats: stats}
    character = %{character | inventory: inventory, meta: meta}
    Records.save(character)

    conn
    |> put_character(character)
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  def ultra_give_item(conn, _event), do: conn

  # ---- #834 王维扬收引荐信/厚背紫金刀回执（NPC 进程 → 玩家进程）----
  # 具体 LPC 分支、message_sort 反向渲染与 19 次 improve_skill 全部收敛在
  # ZhenyuanWangweiyangAccept，GiveEvent 只承担事件路由。
  def zhenyuan_wangweiyang_accept(conn, event),
    do: Kantele.World.ZhenyuanWangweiyangAccept.handle_player(conn, event)

  defp ultra_quest_result(env, stats, "dugubook") do
    cond do
      Kantele.Character.Stats.skill(stats, "dugu-jiujian") < 340 ->
        {env, stats, "可惜，可惜！你独孤九剑还不够熟练，还无法领悟独孤九剑的精妙之处！\n"}

      Map.get(env, "can_learn/dugu-jiujian/nothing") ->
        {env, stats, "你已经领悟了独孤九剑之精髓，下去好好练习吧！\n"}

      stats.int < 39 ->
        {env, stats, "你先天悟性不足，不知道你是怎么学的独孤九剑！\n"}

      stats.con < 36 and stats.dex < 36 ->
        {env, stats, "你先天身法和根骨都不足，无法体会独孤九剑的精髓！\n"}

      true ->
        names = [
          "sword",
          "sword",
          "sword",
          "dugu-jiujian",
          "dugu-jiujian",
          "dugu-jiujian",
          "martial-cognize",
          "martial-cognize",
          "martial-cognize"
        ]

        skills =
          Enum.reduce(names, stats.skills, fn name, acc ->
            Map.put(acc, name, Map.get(acc, name, 0) + 1_500_000)
          end)

        env = Map.put(env, "can_learn/dugu-jiujian/nothing", 1)
        {env, %{stats | skills: skills}, "你学会了独孤九剑之「无招」。\n"}
    end
  end

  defp ultra_quest_result(env, stats, quest) when quest in ["zhenjing1", "zhenjing2"] do
    other = if quest == "zhenjing1", do: "give_zhenjing2", else: "give_zhenjing1"

    if Map.get(env, other) do
      env =
        env
        |> Map.put("can_learn/jiuyin-shengong/xin", 1)
        |> Map.delete("give_zhenjing1")
        |> Map.delete("give_zhenjing2")

      {env, stats, "黄裳决定传你「摄心大法」。\n"}
    else
      env = Map.put(env, "give_#{quest}", 1)
      missing = if quest == "zhenjing1", do: "下册", else: "上册"
      {env, stats, "还有一本「九阴真经#{missing}」，你尽快找到交还与我！\n"}
    end
  end

  defp ultra_quest_result(env, stats, _quest), do: {env, stats, "你给我这种东西干什么？\n"}

  # ---- 武修文收还工具回执（武修文进程 → 玩家进程）----
  # 玩家把工具交给武修文后，武修文进程 `WuxiuwenAccept` 发回此事件：玩家侧落
  # `mark/还了`（LPC `set_temp("mark/还了", 1)`），并回话。完成标记 / job_name
  # 的校验放在玩家侧（武修文进程看不见玩家 meta）。

  # 五种打工活计的完成 mark（与 Wuguan.Work 写出的 done mark 对应；不含「挑完了」，
  # LPC accept_object 仅查这五个）。
  @wuguan_done_marks ~w(mark/劈完了 mark/浇完了 mark/锄完了 mark/锯完了 mark/扫完了)

  def wuxiuwen_returned(conn, %{data: %{ok: true, message: message}}) do
    character = current(conn)
    meta = character.meta || %PlayerMeta{}
    temp = meta.temp || %{}

    completed = Enum.any?(@wuguan_done_marks, &present_temp?(temp, &1))
    has_job = not blank?(Map.get(temp, "job_name"))

    cond do
      not completed ->
        reject_reply(conn, "你还没完成工作，怎么就回来还工具了，偷懒吗？\n")

      not has_job ->
        reject_reply(conn, "我没有发给你过东西，你是不是还错了？\n")

      true ->
        new_meta = PlayerMeta.put_temp(meta, "mark/还了", 1)
        new_character = %{character | meta: new_meta}
        Records.save(new_character)

        conn
        |> put_character(new_character)
        |> render(CommandView, "text", %{text: message})
        |> prompt(CommandView, "prompt", %{})
    end
  end

  def wuxiuwen_returned(conn, %{data: %{ok: false, message: message}}) do
    reject_reply(conn, message)
  end

  def wuxiuwen_returned(conn, _event), do: conn

  defp present_temp?(temp, key) do
    case Map.get(temp, key) do
      nil -> false
      false -> false
      0 -> false
      "" -> false
      _ -> true
    end
  end

  defp blank?(nil), do: true
  defp blank?(false), do: true
  defp blank?(0), do: true
  defp blank?(""), do: true
  defp blank?(_), do: false

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character

  defp reject_reply(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end
end
