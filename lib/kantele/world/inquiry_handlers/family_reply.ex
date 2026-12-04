defmodule Kantele.World.InquiryHandlers.FamilyReply do
  @moduledoc """
  通用 LPC `query("family/family_name")` 双分支纯文本问询（`kind = "family_reply"`）。

  对应原型：`kungfu/class/hu/huyizhi.c:83-92 ask_me()`

      if (me->query("family/family_name") != "关外胡家")
              return "这是在下擅长的本事，你要不要较量较量？";
      return "干嘛？你师父没教你么？";

  UCL 配置：

      value = {
        kind = "family_reply"
        family = "关外胡家"
        msg_match = "干嘛？你师父没教你么？"
        msg_other = "这是在下擅长的本事，你要不要较量较量？"
      }

  与 `born_family_reply` 的区别：这里读**当前门派** `meta.family.name`，不读
  出身家族；只向提问者渲染文本，不产生房间广播或状态副作用。
  """

  import Kalevala.Character.Conn, only: [prompt: 4, put_character: 2, render: 4]

  alias Kantele.Character.CommandView
  alias Kantele.Character.Family

  def run(conn, config, data) when is_map(config) and is_map(data) do
    character = current(conn)

    if Map.get(data, :asker_id) == character.id do
      text =
        choose_text(
          config,
          family_name(character),
          Map.get(data, :asker_name) || character.name,
          Map.get(data, :npc_name)
        )

      if is_binary(text) and byte_size(text) > 0 do
        conn
        |> render(CommandView, "text", %{text: String.replace(text, "{nl}", "\n") <> "\n"})
        |> prompt(CommandView, "prompt", %{})
      else
        conn
      end
    else
      conn
    end
  end

  def run(conn, _config, _data), do: conn

  @doc "供测试与复用：按当前门派、提问者名、NPC 名选择最终文案。"
  def choose_text(config, family, asker_name, npc_name) when is_map(config) do
    expected = Map.get(config, "family") || Map.get(config, :family)

    raw =
      if is_binary(expected) and byte_size(expected) > 0 and family == expected do
        Map.get(config, "msg_match") || Map.get(config, :msg_match)
      else
        Map.get(config, "msg_other") || Map.get(config, :msg_other)
      end

    if is_binary(raw) do
      raw
      |> String.replace("{name}", to_string(asker_name || "你"))
      |> String.replace("{npc_name}", to_string(npc_name || ""))
    else
      nil
    end
  end

  def choose_text(_config, _family, _asker_name, _npc_name), do: nil

  defp family_name(%{meta: meta}) do
    case Map.get(meta || %{}, :family) do
      family when is_map(family) -> Family.name(family)
      _ -> nil
    end
  end

  defp family_name(_character), do: nil

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character
end
