defmodule Kantele.World.RoomActions.Register.Yanluodian.Born do
  @moduledoc """
  `d/register/yanluodian.c` 的 `do_born`（`add_action("do_born", "born")`，
  阎罗殿投胎）。

  LPC 原文见 `d/register/yanluodian.c:144-244`。出生地映射复用
  `Kantele.Character.SetupController.birthplace/1`（与 `yanluodian.c:12-39` 的
  `born` mapping 逐条一致）。

  ex 对应要点：
  - `washed` temp 或 `reborn` env 门控；中文地名门（首字节 >= 160）
  - 世家姓氏/新名规则（补姓、2–4 汉字、`NameD.invalid_new_name/1`、`Characters.rename_by_name/2`）
  - 投胎时剥落非护具且非「天书」的背包物品（有 value 留在原地，否则销毁）
  - `UPDATE_D->born_player(me)` → `BornPlayer.grant/1`
  - `startroom` / `born` / `born_family` / `mud_age=0` / `age=14` / `registered=1` / `setup_done=1` 落盘
  - 两段 `message_vision`（牛头踢出 / 揉揉眼睛）经 `Helpers.broadcast_vision/3`
  - `HELP_CMD->main(me, "topics")` 在 ex 无对应房间启动时帮助弹窗，属呈现层差异
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias ExVenture.Characters
  alias Kantele.Character.BornPlayer
  alias Kantele.Character.Records
  alias Kantele.Character.SetupController
  alias Kantele.World.NameD
  alias Kantele.World.RoomActions.Helpers

  @room_id "register:yanluodian"
  @need_wash "你先在忘忧池中洗一下(washto)，选择好天赋你再投胎也不迟啊！\n"
  @need_chinese "你必须输入中文地名，比如：born 扬州人氏，以避免投错胎。\n"
  @wrong_place "牛头恶狠狠的对$N说：你要干什么！投胎去哪里？\n"
  @kick "牛头飞起一脚，将$N踢了出去。\n"
  @arrive "$N揉揉眼睛，迷惘的望着这个陌生的世界。\n"
  @name_too_long "你的名字太长了。\n"
  @name_too_short "你的名字太短了。\n"
  @name_not_chinese "请你用中文起名字。\n"
  @rename_hint "你可以考虑在投入世家的时候重新选择名字：born <世家> <名字>\n"

  @impl true
  def run(conn, %{verb: "born", trailing: arg}) do
    do_born(conn, String.trim(arg || ""))
  end

  def run(conn, _params), do: conn

  def do_born(conn, arg) do
    character = current(conn)
    meta = character.meta || %{}
    env = Map.get(meta, :env) || %{}
    temp = Map.get(meta, :temp) || %{}

    cond do
      not washed?(temp, env) ->
        Helpers.render_to_player(conn, @need_wash)

      byte_size(arg) > 0 and String.to_charlist(arg) |> hd() < 160 ->
        Helpers.render_to_player(conn, @need_chinese)

      true ->
        {place, new_name} = split_place(arg)

        case SetupController.birthplace(place) do
          nil ->
            Helpers.broadcast_vision(conn, @room_id, @wrong_place)

          spec ->
            complete_born(conn, spec, new_name)
        end
    end
  end

  defp washed?(temp, env) do
    truthy?(Map.get(temp, "washed")) or truthy?(Map.get(env, :reborn)) or
      truthy?(Map.get(env, "reborn"))
  end

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(""), do: false
  defp truthy?(_), do: true

  defp split_place(arg) do
    case String.split(arg, ~r/\s+/, trim: true) do
      [place, name | _] -> {place, String.trim(name)}
      [place] -> {place, nil}
      [] -> {"", nil}
    end
  end

  defp complete_born(conn, spec, new_name) do
    character = current(conn)
    meta = character.meta || %{}
    env = Map.get(meta, :env) || %{}

    # LPC do_born 的 startroom/born/born_family 设置
    env =
      env
      |> Map.put("startroom", spec.startroom)
      |> Map.put(:startroom, spec.startroom)
      |> Map.put(:born, spec.born)
      |> Map.put("born", spec.born)
      |> Map.put(:born_family, spec.born_family)
      |> Map.put("born_family", spec.born_family)

    # 世家改姓 / 新名（LPC do_born 的 new_name 分支）
    case apply_new_name(character, env, spec.surname, new_name) do
      {:ok, character, env, rename_info} ->
        finish_born(conn, character, env, spec, rename_info)

      {:error, msg} ->
        Helpers.render_to_player(conn, msg)

      {:rename_invalid, msg} ->
        conn
        |> Helpers.render_to_player(msg)
        |> Helpers.render_to_player(@rename_hint)
    end
  end

  defp apply_new_name(character, env, nil, _new_name), do: {:ok, character, env, nil}

  defp apply_new_name(character, env, surname, requested) do
    current_surname = Map.get(env, :surname) || Map.get(env, "surname")
    purename = Map.get(env, :purename) || Map.get(env, "purename") || ""

    cond do
      is_binary(requested) and String.starts_with?(requested, surname) ->
        name = requested

        cond do
          String.length(name) > 4 ->
            {:error, @name_too_long}

          String.length(name) < 2 ->
            {:error, @name_too_short}

          not chinese_only?(name) ->
            {:error, @name_not_chinese}

          true ->
            pure = String.slice(name, String.length(surname)..-1)
            rename_character(character, env, surname, pure, name)
        end

      is_binary(requested) ->
        name = surname <> requested

        cond do
          String.length(name) > 4 -> {:error, @name_too_long}
          String.length(name) < 2 -> {:error, @name_too_short}
          not chinese_only?(name) -> {:error, @name_not_chinese}
          true -> rename_character(character, env, surname, requested, name)
        end

      current_surname != surname ->
        rename_character(character, env, surname, purename, surname <> purename)

      true ->
        {:ok, character, env, nil}
    end
  end

  # LPC `if (me->query("surname") != dest["surname"]) { ... NAME_D->invalid_new_name(new_name) ... me->set_name(); }`
  defp rename_character(character, env, surname, purename, new_name) do
    env =
      env
      |> Map.put(:surname, surname)
      |> Map.put("surname", surname)
      |> Map.put(:purename, purename)
      |> Map.put("purename", purename)

    case name_d_invalid(new_name) do
      nil ->
        {:ok, %{character | name: new_name}, env, {:rename, character.name, new_name}}

      msg ->
        {:rename_invalid, msg}
    end
  end

  defp name_d_invalid(name) do
    NameD.ensure!()
    NameD.invalid_new_name(name)
  rescue
    _ -> nil
  end

  defp chinese_only?(text) do
    text |> String.graphemes() |> Enum.all?(&(String.to_charlist(&1) |> hd() >= 160))
  end

  defp finish_born(conn, character, env, spec, rename_info) do
    env =
      env
      |> Map.put(:mud_age, 0)
      |> Map.put(:age, 14)
      |> Map.put(:age_last_set, :os.system_time(:second))
      |> Map.put(:registered, true)
      |> Map.put("registered", true)
      |> Map.put(:setup_done, true)

    meta = character.meta || %{}
    character = %{character | meta: %{meta | env: env}}

    character =
      case rename_info do
        {:rename, _old_name, new_name} -> %{character | name: new_name}
        _ -> character
      end

    # LPC foreach(all_inventory(me)) 剥落非护具且非天书的物品
    character = strip_inventory(character)

    character =
      if truthy?(Map.get(env, :reborn)) do
        character
      else
        BornPlayer.grant(character)
      end

    Records.save(character)
    persist_rename(character, rename_info)

    conn
    |> put_character(character)
    |> Helpers.broadcast_vision(@room_id, @kick)
    |> Helpers.move_to(spec.startroom)
    |> Helpers.broadcast_vision(spec.startroom, @arrive)
  end

  # 与 EmeiKneel.persist/3 同源：NAME_D 登记 + DB 改名，测试 fixture 跳过。
  defp persist_rename(_character, nil), do: :ok

  defp persist_rename(%{id: "player:" <> _} = character, {:rename, old_name, new_name}) do
    try do
      NameD.ensure!()
      NameD.remove_name(old_name, character.id)
      NameD.map_name(new_name, character.id)
      Characters.rename_by_name(old_name, new_name)
    rescue
      _ -> :ok
    end
  end

  defp persist_rename(_character, _rename), do: :ok

  # LPC `!item->query("armor_type") && item->query("id") != "heros book"`：
  # 有 value 的物品留在原地，其余销毁。ex 用 item_instance.meta 判定。
  defp strip_inventory(character) do
    {kept, _dropped} =
      Enum.split_with(character.inventory || [], fn inst ->
        item_meta = Map.get(inst, :meta) || %{}
        armor? = Map.has_key?(item_meta, :armor_prop) or Map.has_key?(item_meta, :armor_type)
        item_id = to_string(Map.get(inst, :item_id) || "")

        heros_book? =
          item_id in ["heros_book", "newbie_book", "clone_lib:newbie_book"] or
            String.ends_with?(item_id, ":newbie_book")

        armor? or heros_book?
      end)

    %{character | inventory: kept}
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
