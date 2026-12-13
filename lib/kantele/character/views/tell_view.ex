defmodule Kantele.Character.TellView do
  use Kalevala.Character.View

  alias Kantele.Character.CharacterView

  # 发送者回显：LPC "你告诉$N($id)：$msg"（HIG 绿色）
  def render("echo", %{character: character, text: text}) do
    [
      "你告诉",
      CharacterView.render("name", %{character: character}),
      ~i(, {color foreground="green"}"#{text}"{/color}\n)
    ]
  end

  # 接收者：LPC "$N($id)告诉你：$msg"（HIG 绿色）
  def render("listen", %{character: character, text: text}) do
    [
      CharacterView.render("name", %{character: character}),
      ~i(告诉你，{color foreground="green"}"#{text}"{/color}\n)
    ]
  end

  def render("character-not-found", %{name: name}) do
    ~i(角色 {color foreground="white"}#{name}{/color} 未找到。\n)
  end
end
