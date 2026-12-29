defmodule Kantele.World.RoomActions.Changan.Rescue do
  @moduledoc """
  #66 湘湘救援链后半段（`d/changan/npc/xiangxiang.c::check_rescure`、
  `d/changan/npc/yuanwai.c::check_daughter` / `cry_daughter`）。

  LPC 原版靠两个 NPC 的 `init()` / `heart_beat()` 与跟随指令驱动，EX 没有 NPC
  跟随机制，故把「湘湘认玉佩 → 带去萧家大厅 → 萧员外赠书」的进度记在玩家
  `meta.temp`：

  1. 带 `changan:yupei` 进入 `changan:qunyums`（且打手/黄衣已不在场）：
     置 `changan/xiangxiang_leader = <player id>`，广播湘湘求救台词。
  2. 带 `changan:yupei` 且已认领湘湘进入 `changan:xiaojiadt`（萧家大厅）：
     收走玉佩、赠 `changan:book`（易容术），置 `changan/xiangxiang_rescued = 1`，
     广播萧员外哭女并赠书的台词。

  前置「问湘湘取家书 → 交萧员外换玉佩」见
  `Kantele.World.InquiryHandlers.ChanganXiangxiangLetter` 与
  `Kantele.World.ChanganYuanwaiAccept`。
  """

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.{PlayerMeta, Records}
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @yupei "changan:yupei"
  @book "changan:book"
  @leader_key "changan/xiangxiang_leader"
  @rescued_key "changan/xiangxiang_rescued"
  @guards ["da shou", "打手", "huang yi", "黄衣"]

  def on_enter(conn, "changan:qunyums", _present_fun) do
    check_xiangxiang(conn)
  end

  def on_enter(conn, "changan:xiaojiadt", _present_fun) do
    check_daughter(conn)
  end

  def on_enter(conn, _room_id, _present_fun), do: conn

  @doc "湘湘 `check_rescure`：带玉佩且打手/黄衣不在场时认主。"
  def check_xiangxiang(conn) do
    character = Helpers.current(conn)
    meta = character.meta || %PlayerMeta{}

    if carries?(character, @yupei) and is_nil(PlayerMeta.get_temp(meta, @leader_key)) and
         not guard_present?(conn, "changan:qunyums") do
      meta = PlayerMeta.put_temp(meta, @leader_key, character.id)
      character = %{character | meta: meta}
      Records.save(character)

      conn
      |> put_character(character)
      |> Helpers.broadcast_vision(
        "changan:qunyums",
        "湘湘对#{character.name}急切地说道：恩人！快点儿带我去见我爹！\n"
      )
    else
      conn
    end
  end

  @doc "萧员外 `check_daughter` / `cry_daughter`：带湘湘回萧家大厅换《百变神通》。"
  def check_daughter(conn) do
    character = Helpers.current(conn)
    meta = character.meta || %PlayerMeta{}

    if carries?(character, @yupei) and not is_nil(PlayerMeta.get_temp(meta, @leader_key)) and
         is_nil(PlayerMeta.get_temp(meta, @rescued_key)) do
      meta = PlayerMeta.put_temp(meta, @rescued_key, 1)
      character = %{character | meta: meta}
      Records.save(character)

      {_removed?, conn} = conn |> put_character(character) |> Helpers.take_item("yu pei")

      conn
      |> Helpers.give_item(@book)
      |> Helpers.broadcast_vision("changan:xiaojiadt", "萧员外见了湘湘一愣，然后老泪纵横地将湘湘拉过去。\n")
      |> Helpers.broadcast_vision(
        "changan:xiaojiadt",
        "萧员外说道：这位大侠救我儿湘湘逃出魔掌！老夫这里有一本书，是祖上传下来的，就送给大侠吧！\n"
      )
    else
      conn
    end
  end

  defp carries?(character, item_id) do
    Enum.any?(Map.get(character, :inventory) || [], &(&1.item_id == item_id))
  end

  defp guard_present?(conn, room_id) do
    characters =
      case Map.get(Map.get(conn.private || %{}, :room) || %{}, :characters) do
        list when is_list(list) and list != [] -> list
        _ -> Room.npc_characters_by_id(room_id)
      end

    Enum.any?(List.wrap(characters), fn char ->
      name = to_string(Map.get(char, :name) || "")

      aliases =
        Map.get(Map.get(char, :meta) || %{}, :aliases) ||
          Map.get(Map.get(char, :meta) || %{}, "aliases") ||
          Map.get(char, :aliases) || []

      Enum.any?(@guards, fn keyword ->
        String.downcase(keyword) == String.downcase(name) or
          keyword in Enum.map(List.wrap(aliases), &to_string/1)
      end)
    end)
  end
end
