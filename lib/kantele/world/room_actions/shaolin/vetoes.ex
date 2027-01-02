defmodule Kantele.World.RoomActions.Shaolin.Vetoes do
  @moduledoc """
  #67 少林寺区 valid_leave 拦阻（经 Kantele.World.Room.check_exit_vetoes/4 调用）。

  对应 d/shaolin/*.c 的 valid_leave，忠实保留拦阻方向与提示文案：

  - kedian1 up：未付房钱（rent_paid）不得上楼（店小二拦阻）。
  - shanmen eastup：虚通/虚明在场时，女性或携带兵刃者不得入山。
  - guangchang5 southup / wuchang3 northup：非 luohan_winner 不得入达摩院。
  - guangchang4 northup：非少林弟子且慧空在场时不得入戒律院。
  - qyping in：携带伏魔杵/金刚杵者不得进入。
  - shang_dating east/north/west：非商家堡弟子且商剑鸣在场时不得进入。
  - dmyuan2：未持易筋经者不得离开。
  - cjlou up：道一在场且未持手鱼者不得上二楼。
  - fzlou1 north：资格不够不得进入方丈室。
  """

  alias Kantele.Character.PlayerMeta

  @kedian_deny "店小二一下挡在楼梯前，白眼一翻：怎麽着，想白住啊！\n"
  @shanmen_female "虚通伸手拦住你白眼一翻说道：千年以来，少林向不许女流擅入。 请下山去吧，免得自讨无趣。\n"
  @shanmen_weapon "虚通拦住你说道：这位请放下兵刃。少林千年的规矩，外客不得持兵刃上山。\n"
  @luohan_deny "你级别不够，不能进入达摩院。\n"
  @guangchang4_deny "僧兵挡住说道：你未经许可，不能进入戒律院。\n"
  @qyping_deny "只听里面有人说道：大侠上回已来过此处，此刻身携重宝，不便进入，恕老衲等失礼了。\n"
  @shang_dating_deny "商剑鸣对你喝道：什么东西，居然敢在我面前放肆！\n"
  @dmyuan2_deny "本寺最高心法不见了，你怎敢就走？\n"
  @cjlou_deny "道一说道：你未经许可，不能上二楼。\n"
  @fzlou1_deny "你资格不够，不能进入方丈室。\n"

  def check(%{id: "shaolin:kedian1"}, _context, mover, "up") do
    if rent_paid?(mover) do
      :allow
    else
      {:deny, @kedian_deny}
    end
  end

  def check(%{id: "shaolin:shanmen"}, context, mover, "eastup") do
    if gatekeeper_present?(context, ["xu tong", "xu ming"]) do
      cond do
        gender_of(mover) == "女性" ->
          {:deny, @shanmen_female}

        weapon_in_inventory?(mover) ->
          {:deny, @shanmen_weapon}

        true ->
          :allow
      end
    else
      :allow
    end
  end

  def check(%{id: "shaolin:guangchang5"}, _context, mover, "southup") do
    if luohan_winner?(mover) do
      :allow
    else
      {:deny, @luohan_deny}
    end
  end

  def check(%{id: "shaolin:wuchang3"}, _context, mover, "northup") do
    if luohan_winner?(mover) do
      :allow
    else
      {:deny, @luohan_deny}
    end
  end

  def check(%{id: "shaolin:guangchang4"}, context, mover, "northup") do
    if family_of(mover) != "少林派" and npc_present?(context, ["hui kong", "慧空"]) do
      {:deny, @guangchang4_deny}
    else
      :allow
    end
  end

  def check(%{id: "shaolin:qyping"}, _context, mover, "in") do
    if carrying_weapon_artifact?(mover) do
      {:deny, @qyping_deny}
    else
      :allow
    end
  end

  def check(%{id: "shaolin:shang_dating"}, context, mover, dir)
      when dir in ["east", "north", "west"] do
    if family_of(mover) != "商家堡" and
         npc_present?(context, ["shang jianming", "商剑鸣"]) do
      {:deny, @shang_dating_deny}
    else
      :allow
    end
  end

  # LPC `d/shaolin/dmyuan2.c::valid_leave`：
  #   if (! present("xisui jing", this_object())) return notify_fail(...);
  # `this_object()` 是**房间**，所以查的是房里有没有那本心法书（不是玩家背包）。
  def check(%{id: "shaolin:dmyuan2"} = room, context, mover, dir) do
    ctx =
      Kantele.World.ExitVetoContext.build(
        dir: dir,
        me: mover,
        room: room,
        context: context
      )

    case ctx.resolver.present.("xisui jing", room) do
      {:ok, _} -> :allow
      :error -> {:deny, @dmyuan2_deny}
    end
  end

  def check(%{id: "shaolin:cjlou"}, context, mover, "up") do
    if dao_yi_present?(context) and not carrying_item?(mover, "shou yu") do
      {:deny, @cjlou_deny}
    else
      :allow
    end
  end

  def check(%{id: "shaolin:fzlou1"}, _context, _mover, "north") do
    {:deny, @fzlou1_deny}
  end

  def check(_room, _context, _mover, _dir), do: :allow

  # ---- 内部辅助 ----

  defp rent_paid?(mover) do
    PlayerMeta.get_temp(meta_of(mover), "rent_paid") in [true, 1, "1"]
  end

  defp luohan_winner?(mover) do
    Map.get(env_of(mover) || %{}, "luohan_winner") in [true, 1, "1"]
  end

  defp family_of(mover) do
    meta = meta_of(mover)
    family = Map.get(meta, :family) || Map.get(meta, "family") || %{}
    Map.get(family, :name) || Map.get(family, "name") || Map.get(family, "family_name") || ""
  end

  defp gender_of(mover) do
    env = env_of(mover) || %{}
    Map.get(env, :gender) || Map.get(env, "gender") || Map.get(meta_of(mover), :gender) || "男性"
  end

  defp gatekeeper_present?(context, keywords) do
    npc_present?(context, keywords)
  end

  defp dao_yi_present?(context) do
    npc_present?(context, ["daoyi chanshi", "道一禅师", "daoyi"])
  end

  defp npc_present?(context, keywords) do
    Enum.any?(Map.get(context, :characters) || [], fn char ->
      name = to_string(Map.get(char, :name) || "")
      aliases = aliases_of(char)

      Enum.any?(keywords, fn kw ->
        kw_down = String.downcase(kw)
        kw_down == String.downcase(name) or kw_down in Enum.map(aliases, &String.downcase/1)
      end)
    end)
  end

  defp aliases_of(character) do
    meta = meta_of_character(character)

    raw =
      Map.get(meta, :aliases) || Map.get(meta, "aliases") || Map.get(character, :aliases) || []

    List.wrap(raw) |> Enum.map(&to_string/1)
  end

  defp meta_of_character(character) do
    Map.get(character, :meta) || %{}
  end

  defp weapon_in_inventory?(mover) do
    meta = meta_of(mover)

    equipped? =
      case Map.get(meta, :combat) do
        %{equipped: %{weapon: weapon}} when not is_nil(weapon) ->
          true

        _ ->
          false
      end

    equipped? or
      Enum.any?(Map.get(mover, :inventory) || [], fn instance ->
        inst_meta = Map.get(instance, :meta) || %{}
        item = Map.get(instance, :item)

        truthy?(Map.get(inst_meta, :weapon_prop) || Map.get(inst_meta, "weapon_prop")) or
          truthy?(
            Map.get(Map.get(item, :meta) || %{}, :weapon_prop) ||
              Map.get(Map.get(item, :meta) || %{}, "weapon_prop")
          ) or
          definition_weapon?(Map.get(instance, :item_id))
      end)
  end

  defp carrying_weapon_artifact?(mover) do
    Enum.any?(Map.get(mover, :inventory) || [], fn instance ->
      item_id = Map.get(instance, :item_id)

      item_id in ["shaolin:fumo dao", "shaolin:jingang zhao", "fumo dao", "jingang zhao"] or
        carrying_item_by_alias(instance, ["fumo dao", "jingang zhao", "伏魔杵", "金刚杵"])
    end)
  end

  defp carrying_item?(mover_or_character, keyword) do
    inventory =
      case Map.get(mover_or_character, :inventory) do
        nil ->
          []

        inv when is_list(inv) ->
          inv
      end

    Enum.any?(inventory, fn instance ->
      item_id = to_string(Map.get(instance, :item_id) || "")
      String.contains?(item_id, keyword) or carrying_item_by_alias(instance, [keyword])
    end)
  end

  defp carrying_item_by_alias(instance, keywords) do
    inst_meta = Map.get(instance, :meta) || %{}
    item = Map.get(instance, :item)
    item_meta = Map.get(item, :meta) || %{}

    aliases =
      Map.get(inst_meta, :aliases) ||
        Map.get(inst_meta, "aliases") ||
        Map.get(item_meta, :aliases) ||
        Map.get(item_meta, "aliases") ||
        []

    Enum.any?(keywords, fn kw ->
      Enum.any?(List.wrap(aliases), fn a ->
        String.downcase(to_string(a)) == String.downcase(kw)
      end)
    end)
  end

  defp definition_weapon?(item_id) when is_binary(item_id) do
    case Kantele.World.Items.get(item_id) do
      {:ok, %{meta: meta}} when is_map(meta) ->
        truthy?(Map.get(meta, :weapon_prop) || Map.get(meta, "weapon_prop"))

      _ ->
        false
    end
  end

  defp definition_weapon?(_), do: false

  defp meta_of(mover) do
    Map.get(mover, :meta) || %{}
  end

  defp env_of(mover) do
    Map.get(meta_of(mover), :env) || Map.get(meta_of(mover), "env") || %{}
  end

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(map) when is_map(map) and map_size(map) == 0, do: false
  defp truthy?(_), do: true
end
