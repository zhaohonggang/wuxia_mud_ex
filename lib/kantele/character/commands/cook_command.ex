defmodule Kantele.Character.CookCommand do
  @moduledoc """
  烹饪命令：`cook [<菜肴名称>]`

  对应 LPC cmds/std/cook.c。需要激发 cooking 技能，有 cai_liao 食材；
  菜谱来自被激发技能的 `query_menu/1`（当前只有 `chuancai-jiyi` 定义）。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.Character.Stats
  alias Kantele.Combat.Skills

  # LPC mud/mudcore/include/ansi.h: HIG = SGR("1;32"), NOR = SGR("0")
  @hig "\e[1;32m"
  @nor "\e[0m"

  # LPC sort_string() 不折行的尾随标点（含中英文半角符号）。
  @no_break_graphemes [
    "’",
    "”",
    "、",
    "。",
    "！",
    "）",
    "，",
    "：",
    "；",
    "？",
    " ",
    "!",
    "\"",
    "'",
    ")",
    ",",
    ".",
    ":",
    ";",
    "?"
  ]

  def run(conn, %{"dish_name" => dish_name}) do
    character = conn.character

    if dish_name == "" do
      show_cooking_menu(conn, character)
    else
      cook_dish(conn, character, dish_name)
    end
  end

  def run(conn, %{}) do
    show_cooking_menu(conn, conn.character)
  end

  defp show_cooking_menu(conn, character) do
    cooking_skill = get_active_cooking_skill(character)

    if !cooking_skill do
      conn
      |> render(CommandView, "text", %{text: "请先激发你要使用的菜艺。\n"})
      |> prompt(CommandView, "prompt", %{})
    else
      menu = get_cooking_menu(cooking_skill, character)

      if !menu || map_size(menu) == 0 do
        conn
        |> render(CommandView, "text", %{text: "你不会利用#{to_chinese(cooking_skill)}做任何菜肴。\n"})
        |> prompt(CommandView, "prompt", %{})
      else
        dish_list = Map.keys(menu) |> Enum.join("、")
        msg = "你现在使用#{to_chinese(cooking_skill)}会做#{dish_list}这些菜肴。"

        conn
        |> render(CommandView, "text", %{text: sort_string(msg, 64)})
        |> prompt(CommandView, "prompt", %{})
      end
    end
  end

  defp cook_dish(conn, character, dish_arg) do
    cooking_skill = get_active_cooking_skill(character)

    if !cooking_skill do
      conn
      |> render(CommandView, "text", %{text: "请先激发你要使用的菜艺。\n"})
      |> prompt(CommandView, "prompt", %{})
    else
      menu = get_cooking_menu(cooking_skill, character)

      # LPC cook.c:36-41 先查食材，再做菜单与等级判定。
      case find_cailiao(character) do
        {:error, reason} ->
          conn
          |> render(CommandView, "text", %{text: reason <> "\n"})
          |> prompt(CommandView, "prompt", %{})

        {:ok, cailiao_instance} ->
          if !menu || map_size(menu) == 0 do
            unknown_dish(conn, dish_arg)
          else
            case resolve_menu_arg(menu, dish_arg) do
              :error ->
                unknown_dish(conn, dish_arg)

              {:ok, dish_name, aliases} ->
                skill_level = Stats.skill(character.meta.stats, cooking_skill)

                if skill_level < 50 do
                  conn
                  |> render(CommandView, "text", %{
                    text: "你这点#{to_chinese(cooking_skill)}还是不要浪费菜料了。\n"
                  })
                  |> prompt(CommandView, "prompt", %{})
                else
                  new_inventory = consume_cailiao(character.inventory, cailiao_instance)

                  dish =
                    create_dish(
                      dish_name,
                      aliases,
                      cooking_skill,
                      skill_level,
                      character.id,
                      character.name
                    )

                  new_character = %{character | inventory: [dish | new_inventory]}
                  new_conn = put_character(conn, new_character)

                  new_conn
                  |> render(CommandView, "text", %{
                    text: "#{character.name}卷起袖子，运用锅铲瓢盆、酱油茶醋，精心调制出一份#{dish_name}来。\n"
                  })
                  |> prompt(CommandView, "prompt", %{})
                  |> save()
                end
            end
          end
      end
    end
  end

  defp unknown_dish(conn, dish_arg) do
    conn
    |> render(CommandView, "text", %{
      text: "你现在还不知道怎么做『#{@hig}#{dish_arg}#{@nor}』这味菜。\n"
    })
    |> prompt(CommandView, "prompt", %{})
  end

  defp get_active_cooking_skill(character) do
    attrs = character.attributes || %{}
    attrs["cooking_active"] || attrs["cooking"]
  end

  # LPC `SKILL_D(skill)->query_menu(me)`：只有声明该回调的技能有菜谱。
  defp get_cooking_menu(skill_name, character) do
    case Skills.get(skill_name) do
      mod when is_atom(mod) and not is_nil(mod) ->
        if function_exported?(mod, :query_menu, 1) do
          mod.query_menu(character)
        else
          %{}
        end

      _ ->
        %{}
    end
  end

  # LPC cook.c:44-52：菜名可直接命中 mapping 键，也可命中其别名数组，
  # 命中别名时回写为正式菜名（创建 dish 用的是正式名）。
  defp resolve_menu_arg(menu, arg) do
    if Map.has_key?(menu, arg) do
      {:ok, arg, Map.get(menu, arg)}
    else
      case Enum.find(menu, fn {_name, aliases} -> arg in List.wrap(aliases) end) do
        {name, aliases} -> {:ok, name, aliases}
        nil -> :error
      end
    end
  end

  defp find_cailiao(character) do
    Enum.find(character.inventory, fn inst ->
      item = Kantele.World.Item.fetch(inst.item_id)
      item.callback_module.matches?(item, "cai liao") || item.id == "cai_liao"
    end)
    |> case do
      nil ->
        {:error, "你现在手头没有菜料，没法做菜。"}

      inst ->
        if Map.get(inst, :amount, 1) >= 1 do
          {:ok, inst}
        else
          {:error, "你现在手头没有菜料，没法做菜。"}
        end
    end
  end

  # LPC `cailiao->add_amount(-1)`：数量为 1 时才移除实例，否则只减数量。
  defp consume_cailiao(inventory, inst) do
    if Map.get(inst, :amount, 1) <= 1 do
      Enum.reject(inventory, &(&1.id == inst.id))
    else
      Enum.map(inventory, fn item ->
        if item.id == inst.id, do: %{item | amount: item.amount - 1}, else: item
      end)
    end
  end

  defp create_dish(name, aliases, skill, level, by_id, by_name) do
    %{
      id: "dish_#{:rand.uniform(100_000)}",
      name: name,
      type: "food",
      verb: "eat",
      weight: 100,
      value: 10,
      description: "一份由#{by_name}精心烹制的#{name}。\n",
      attrs: %{
        "skill" => skill,
        "level" => level,
        "by" => by_id,
        "cuisine" => skill,
        "aliases" => List.wrap(aliases) ++ ["dish"],
        "food" => 50,
        "medicine" => %{qi: 20, jing: 10}
      },
      verbs: ["eat"]
    }
  end

  # LPC simul_efun sort_string/2（宽度 64，中文按 2 列计）。
  # 只在行宽已达上限且当前字符不是「不可行首」标点时折行。
  defp sort_string(text, width) do
    {lines, _len, current} =
      String.graphemes(text)
      |> Enum.reduce({[], 0, []}, fn grapheme, {lines, len, acc} ->
        {lines, len, acc} =
          if len >= width and grapheme != "\n" and grapheme not in @no_break_graphemes do
            {[Enum.reverse(acc) |> Enum.join() | lines], 0, []}
          else
            {lines, len, acc}
          end

        if grapheme == "\n" do
          {[Enum.reverse(acc) |> Enum.join() | lines], 0, []}
        else
          {lines, len + display_width(grapheme), [grapheme | acc]}
        end
      end)

    tail = Enum.reverse(current) |> Enum.join()
    lines = if tail == "", do: lines, else: [tail | lines]

    Enum.join(Enum.reverse(lines), "\n") <> "\n"
  end

  defp display_width(grapheme) do
    case String.to_charlist(grapheme) do
      [cp] when cp > 127 -> 2
      _ -> 1
    end
  end

  defp to_chinese(skill) do
    case skill do
      "chuancai-jiyi" -> "川菜技艺"
      "chuan_cuisine" -> "川菜"
      "yue_cuisine" -> "粤菜"
      "lu_cuisine" -> "鲁菜"
      "su_cuisine" -> "苏菜"
      _ -> skill
    end
  end

  defp save(conn) do
    Kantele.Character.Records.save(conn.private.update_character || conn.character)
    conn
  end
end
