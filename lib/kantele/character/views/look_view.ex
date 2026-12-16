defmodule Kantele.Character.LookView do
  use Kalevala.Character.View

  alias Kalevala.Character.Conn.EventText
  alias Kantele.Character.CharacterView
  alias Kantele.Character.ItemView
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.PlayerMeta
  alias Kantele.Quest
  alias Kantele.Quest.Static
  alias Kantele.Quest.StaticFlow

  def render("look", %{room: room, characters: characters, item_instances: item_instances}) do
    %EventText{
      topic: "Room.Info",
      data: %{
        characters: characters,
        description: render("_description", %{room: room}),
        exits: Enum.map(room.exits, fn room_exit -> room_exit.exit_name end),
        item_instances: item_instances,
        name: room.name,
        x: room.x,
        y: room.y,
        z: room.z
      },
      text: render("look.text", %{room: room})
    }
  end

  def render("mini_map", %{mini_map: mini_map}) do
    %EventText{
      topic: "Zone.MiniMap",
      data: %{
        mini_map: mini_map.cells
      },
      text: [mini_map.display, "\n"]
    }
  end

  @doc """
  进入房间时自动带出 / `hints` 主动查看的可交互命令提示。

  输出单一二进制字符串（不是 iodata 列表），避免前端把整段当成一行渲染。
  """
  def render("hints", %{lines: lines}) do
    %EventText{
      topic: "Room.Hints",
      data: %{lines: lines},
      text: Enum.join(lines, "\n") <> "\n"
    }
  end

  def render(
        "look.extra",
        %{room: room, characters: characters, item_instances: item_instances} = assigns
      ) do
    viewer = Map.get(assigns, :viewer)

    %EventText{
      topic: "Room.Info.Extra",
      data: %{},
      text:
        render("look.extra.text", %{
          characters: characters,
          item_instances: item_instances,
          room: room,
          viewer: viewer
        })
    }
  end

  def render("look.text", %{room: room}) do
    ~E"""
    {room-title id="<%= room.id %>" x="<%= to_string(room.x) %>" y="<%= to_string(room.y) %>" z="<%= to_string(room.z) %>"}<%= Kalevala.Output.Tags.escape(room.name) %>{/room-title}
    <%= render("_description", %{room: room}) %>
    """
  end

  def render("look.extra.text", %{
        characters: characters,
        item_instances: item_instances,
        room: room,
        viewer: viewer
      }) do
    lines = [
      render("_items", %{item_instances: item_instances, viewer: viewer}),
      render("_exits", %{room: room}),
      render("_characters", %{characters: characters, viewer: viewer})
    ]

    lines
    |> Enum.reject(&is_nil/1)
    |> Enum.map(fn line ->
      [line, "\n"]
    end)
  end

  def render("_description", %{room: room}) do
    features =
      Enum.map(room.features, fn feature ->
        description = String.split(feature.short_description, feature.keyword)
        View.join(description, [~s({color foreground="white"}), feature.keyword, "{/color}"])
      end)

    description =
      [room.description] ++
        features ++ weather_descriptions(room) ++ indoor_light_description(room)

    description
    |> Enum.reject(fn line -> line == "" end)
    |> View.join(" ")
  end

  # Q2-T3 室外房间注入天象段；Weather 未启动/调用失败都静默吞掉
  defp weather_descriptions(%{flags: flags}) when is_list(flags) do
    case "outdoors" in flags do
      true ->
        case weather_description() do
          nil -> []
          text -> [text]
        end

      false ->
        []
    end
  end

  defp weather_descriptions(_room), do: []

  # P-E 室内光线：室内房按 room.light 决定可见性文案（LPC `room light` 等价）。
  # 户外房由 weather_descriptions 处理；此处仅处理室内。light <= 0 或显式 :dark
  # 视为漆黑，注入灰阶可见性提示。
  defp indoor_light_description(%{flags: flags, light: light}) when is_list(flags) do
    if "outdoors" in flags do
      []
    else
      case dark_room?(light) do
        true ->
          [
            "{color foreground=\"gray\"}这里漆黑一片，你几乎什么也看不见。{/color}"
          ]

        false ->
          []
      end
    end
  end

  defp indoor_light_description(_room), do: []

  defp dark_room?(light) when is_integer(light), do: light <= 0
  defp dark_room?(light) when light in [:dark, "dark"], do: true
  defp dark_room?(_), do: false

  defp weather_description() do
    Kantele.World.Weather.outdoor_description()
  catch
    :exit, _reason -> nil
    :error, _reason -> nil
  end

  def render("_exits", %{room: room}) do
    exits =
      room.exits
      |> Enum.map(fn room_exit ->
        ~i({exit name="#{Kalevala.Output.Tags.escape_attribute(room_exit.exit_name)}"}#{Kalevala.Output.Tags.escape(room_exit.exit_name)}{/exit})
      end)
      |> View.join(" ")

    View.join(["Exits:", exits], " ")
  end

  def render("look.extra.text", assigns) do
    render("look.extra.text", Map.put(assigns, :viewer, nil))
  end

  def render("_characters", %{characters: []}), do: nil

  def render("_characters", %{characters: characters} = assigns) do
    viewer = Map.get(assigns, :viewer)

    characters =
      characters
      |> Enum.map(&render("_character", %{character: &1, viewer: viewer}))
      |> View.join("\n")

    View.join(["You see:", characters], "\n")
  end

  def render("_character", %{character: character} = assigns) do
    viewer = Map.get(assigns, :viewer)
    marker = if quest_available?(viewer, character), do: "！", else: ""
    "#{marker}#{character_short(character)}"
  end

  # LPC cmds/std/look.c:248：`!userp(ob) && QUEST_D->hasQuest(this_player(), ob)`。
  # EX 的 NPC meta 类型是 NonPlayerMeta；玩家不显示标记，也只为真正可接的任务显示。
  defp quest_available?(viewer, character) do
    match?(%NonPlayerMeta{}, character.meta) and
      Static.assigned_by_id?(character.id) and
      has_assignable_quest?(viewer, character.id)
  end

  defp has_assignable_quest?(%{meta: %PlayerMeta{} = meta} = viewer, npc_id) do
    quests =
      case meta.quests do
        nil -> Quest.new()
        state -> state
      end

    Enum.any?(Static.for_assigner_id(npc_id), fn definition ->
      StaticFlow.assignable?(definition.file, viewer, quests)
    end)
  end

  defp has_assignable_quest?(_viewer, _npc_id), do: false

  # LPC inherit/char/char.c::short()：short_desc 非空时显示「名字+short_desc」，
  # 压过含头衔/昵称的默认行（吐纳/打坐/炼药姿态）；空则回默认「姓名(ID)」行。
  # 放在文件末尾的私有区，避免与上方 render/2 子句分组告警（同文件惯例）。
  # 注意：CharacterView.render("name") 返回带 {character} 标签的 ~i 结构，
  # 姿态串必须插在标签内（即名字文本之后）、标签外，否则标签被截断炸输出层——
  # 故拆成「开标签前缀 + 姿态 + 尾」拼接（与 _character 行原有渲染一致）。
  defp character_short(%{meta: %{short_desc: desc}} = character)
       when is_binary(desc) and desc != "" do
    # render("name") 产出 {character ...}名字{/character}；姿态须落在「名字文本」
    # 之后、标签内侧——把名字标签替换为「名字+short_desc」的同一标签
    # （内部仍是 {character}…{/character} 结构，下游输出层按名渲染一次）；
    # 若直接在标签串后拼姿态，会留下孤儿 {/character} 导致输出层炸，
    # 且「名字+姿态」也不在同一 character 节点内（§61 测试实测翻车）。
    name_tag = IO.iodata_to_binary(CharacterView.render("name", %{character: character}))
    close = "{/character}"
    escaped = Kalevala.Output.Tags.escape(desc)

    case :binary.split(name_tag, close) do
      [head, tail] -> head <> escaped <> close <> tail
      _ -> name_tag
    end
  end

  defp character_short(character) do
    CharacterView.render("name", %{character: character})
  end

  def render("_items", %{item_instances: []}), do: nil

  def render("_items", %{item_instances: item_instances} = assigns) do
    viewer = Map.get(assigns, :viewer)

    items =
      item_instances
      |> Enum.map(fn item_instance ->
        item = Map.get(item_instance, :item)

        display =
          if item && Kantele.World.Boards.board_of_item(item) do
            Kantele.World.BoardDisplay.short_text(item, viewer)
          end

        ItemView.render("name", %{
          item_instance: item_instance,
          context: :room,
          display: display
        })
      end)
      |> View.join(", ")

    View.join(["Items:", items], " ")
  end
end
