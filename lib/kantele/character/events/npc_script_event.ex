defmodule Kantele.Character.NpcScriptEvent do
  @moduledoc """
  数据驱动 NPC 脚本效果（Q6，玩家侧）

  NpcAskEvent 对脚本化 inquire（map 答语）分发 `npc/give` / `npc/learn` /
  `npc/faction` 事件到玩家进程；本模块在此落库并渲染回话：
  - `give`  把物品加入背包（落盘）
  - `learn` 学会技能（stats.skills，首学 1 级）
  - `faction` 拜入门派（meta.family）+ 发放门派贡献（stats.gongxian）

  与 `MirrorEvent.mirror/give` 同构；差异是物品 id 不写死，完全由数据驱动。
  """

  use Kalevala.Character.Event

  import Kalevala.Character.Conn

  alias Kalevala.World.Item
  alias Kantele.Character.CommandView
  alias Kantele.Character.Family
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.SectMaster
  alias Kantele.World.InquiryHandlers
  alias Kantele.World.Items

  def give_result(conn, %{
        data:
          %{
            npc_name: npc_name,
            item_id: item_id,
            asker_id: asker_id
          } = data
      }) do
    character = conn.character

    case asker_id == character.id do
      false ->
        conn

      true ->
        case Items.get(item_id) do
          {:ok, item} ->
            instance = %Item.Instance{
              id: Item.Instance.generate_id(),
              item_id: item_id,
              created_at: DateTime.utc_now()
            }

            character = %{character | inventory: [instance | character.inventory]}
            Records.save(character)

            # 可选 `text` 让 emit 方给出 LPC 原文（如 #816 阿紫 give 木鼎）；
            # 空串表示文案已由房间侧渲染过，这里只落库不再重复输出。
            text =
              case Map.get(data, :text) do
                value when is_binary(value) -> value
                _ -> "#{npc_name}取出一物，郑重递到你手中。\n"
              end

            conn = put_character(conn, character)

            conn =
              if String.trim(text) == "" do
                conn
              else
                render(conn, CommandView, "text", %{text: text})
              end

            prompt(conn, CommandView, "prompt", %{})

          _ ->
            conn
        end
    end
  end

  def give_result(conn, _event), do: conn

  def learn_result(conn, %{data: %{npc_name: npc_name, skill: skill, asker_id: asker_id}}) do
    character = conn.character

    case asker_id == character.id do
      false ->
        conn

      true ->
        stats = Map.update(character.meta.stats, :skills, %{}, &Map.put_new(&1, skill, 1))
        meta = %{character.meta | stats: stats}
        character = %{character | meta: meta}
        Records.save(character)

        conn
        |> put_character(character)
        |> render(CommandView, "text", %{
          text: "#{npc_name}悉心指点，你领悟了「#{skill}」的入门要诀。\n"
        })
        |> prompt(CommandView, "prompt", %{})
    end
  end

  def learn_result(conn, _event), do: conn

  def faction_result(conn, %{
        data: %{npc_name: npc_name, family: family, gongxian: gongxian, asker_id: asker_id}
      }) do
    character = conn.character

    case asker_id == character.id do
      false ->
        conn

      true ->
        family_meta = %{name: family}
        meta = %{character.meta | family: family_meta, stats: bump_gongxian(character, gongxian)}
        character = %{character | meta: meta}
        Records.save(character)

        conn
        |> put_character(character)
        |> render(CommandView, "text", %{
          text: "#{npc_name}点头道：今日起你便是我#{family}门下，好生修炼。\n"
        })
        |> prompt(CommandView, "prompt", %{})
    end
  end

  def faction_result(conn, _event), do: conn

  def register_result(conn, %{
        data: %{npc_name: npc_name, item_id: _item_id, asker_id: asker_id, keyword: keyword}
      }) do
    character = conn.character

    case asker_id == character.id do
      false ->
        conn

      true ->
        # 从关键词提取物品名（格式：登记 <物品名>）
        target_name =
          keyword
          |> String.replace(~r/登记[召唤]?\s*/, "")
          |> String.trim()

        if target_name == "" do
          conn
          |> render(CommandView, "text", %{
            text: "#{npc_name}问：你要登记哪件兵器？\n"
          })
          |> prompt(CommandView, "prompt", %{})
        else
          # 查找背包中匹配的物品
          item_instance =
            Enum.find(character.inventory, fn inst ->
              item = Kantele.World.Item.fetch(inst.item_id)

              item.name == target_name ||
                String.contains?(item.name, target_name) ||
                String.contains?(inst.item_id, target_name)
            end)

          if is_nil(item_instance) do
            conn
            |> render(CommandView, "text", %{
              text: "#{npc_name}摇头道：「你身上并没有#{target_name}，无法为你登记召唤之法。」\n"
            })
            |> prompt(CommandView, "prompt", %{})
          else
            item = Kantele.World.Item.fetch(item_instance.item_id)
            item_path = item.id

            can_summon =
              Map.put(character.attributes["can_summon"] || %{}, item_instance.item_id, item_path)

            attributes = Map.put(character.attributes, "can_summon", can_summon)
            character = %{character | attributes: attributes}
            Records.save(character)

            conn
            |> put_character(character)
            |> render(CommandView, "text", %{
              text: "#{npc_name}在#{item.name}上刻下召唤符文，对你道：「日后想唤它，只需运功呼唤即可。」\n"
            })
            |> prompt(CommandView, "prompt", %{})
          end
        end
    end
  end

  def register_result(conn, _event), do: conn

  # 授绝招（inquiries 脚本配置；玩家侧校验 + 落库）
  def perform_result(conn, %{
        data: %{npc_name: npc_name, config: config, asker_id: asker_id} = data
      }) do
    character = conn.character

    case asker_id == character.id do
      false ->
        conn

      true ->
        npc_stats = %{family: Map.get(data, :npc_family)}

        case SectMaster.inquiry_grant(stats_with_family(character), npc_stats, config) do
          {:error, msg} ->
            conn
            |> render(CommandView, "text", %{text: ensure_newline(msg)})
            |> prompt(CommandView, "prompt", %{})

          {:ok, perform_id, cost} ->
            stats =
              character.meta.stats
              |> Stats.learn_perform(perform_id)
              |> deduct_gongxian(cost)

            character = %{character | meta: %{character.meta | stats: stats}}
            Records.save(character)

            # LPC tell_object(me, "你学会了「<问询键>」")：问询键是中文绝招名，
            # 无问询键（老数据）时退回 perform_id
            perform_name = Map.get(data, :perform_name) || perform_id

            conn
            |> put_character(character)
            |> render(CommandView, "text", %{
              text: "#{npc_name}在你耳边轻声说了几句精要，你学会了「#{perform_name}」。\n"
            })
            |> prompt(CommandView, "prompt", %{})
        end
    end
  end

  def perform_result(conn, _event), do: conn

  # 库存型问询（kind 分发）：落库/文案交给 `InquiryHandlers` 注册的模块。
  def inquiry_result(conn, %{data: %{kind: kind, asker_id: asker_id} = data}) do
    case asker_id == conn.character.id do
      false ->
        conn

      true ->
        case InquiryHandlers.lookup(kind) do
          nil -> conn
          module -> module.run(conn, Map.get(data, :config) || %{}, data)
        end
    end
  end

  def inquiry_result(conn, _event), do: conn

  defp deduct_gongxian(%Stats{} = stats, cost) when is_integer(cost) and cost > 0 do
    %{stats | gongxian: max((stats.gongxian || 0) - cost, 0)}
  end

  defp deduct_gongxian(stats, _cost), do: stats

  # 玩家门派身份在 meta.family（map），而 inquiry_grant 同门校验读 stats 的
  # :family；调用前把门派名并进去（yu.c ask_me 的「不是我们武当派的人」分支）。
  # 同时并入 meta.vitals.max_neili（LPC `query("max_neili")` 内力门槛）。
  # 注意：`Map.from_struct/1` 会丢非结构体键，故先转成普通 map 再补。
  defp stats_with_family(character) do
    base =
      case character.meta.stats do
        %Stats{} = stats -> Map.from_struct(stats)
        stats when is_map(stats) -> stats
        _ -> %{}
      end

    base
    |> put_family(character)
    |> put_max_neili(character)
  end

  defp put_family(stats, character) do
    case character.meta.family do
      family when is_map(family) and map_size(family) > 0 ->
        Map.put(stats, :family, Family.name(family))

      _ ->
        stats
    end
  end

  defp put_max_neili(stats, character) do
    case Map.get(character.meta.vitals || %{}, :max_neili) do
      neili when is_integer(neili) -> Map.put(stats, :max_neili, neili)
      _ -> stats
    end
  end

  defp bump_gongxian(character, gongxian) when is_integer(gongxian) do
    Map.update(character.meta.stats, :gongxian, gongxian, &(&1 + gongxian))
  end

  defp bump_gongxian(character, _), do: character.meta.stats

  # LPC `message_vision(CYN "$N说道：" + msg + "\n" NOR, ob)`：返回文案本身不带尾换行，
  # 渲染层统一补一个；已带 `\n` 的（部分门序分支的 deny_lf）不重复补。
  defp ensure_newline(msg) when is_binary(msg) do
    if String.ends_with?(msg, "\n"), do: msg, else: msg <> "\n"
  end

  defp ensure_newline(msg), do: msg
end
