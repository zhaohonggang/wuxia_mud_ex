defmodule Kantele.Character.WhisperView do
  use Kalevala.Character.View

  alias Kantele.Character.CharacterView

  # 发送者回显：LPC "你在$N的耳边悄声说道：$msg"（WHT 白色）
  def render("echo", %{character: character, text: text}) do
    [
      "你在",
      CharacterView.render("name", %{character: character}),
      ~i(的耳边悄声说道：{color foreground="white"}"#{text}"{/color}\n)
    ]
  end

  # 接收者：LPC "$N在你的耳边悄声说道：$msg"（WHT 白色）
  def render("listen", %{whispering_character: character, text: text}) do
    [
      CharacterView.render("name", %{character: character}),
      ~i(在你的耳边悄声说道：{color foreground="white"}"#{text}"{/color}\n)
    ]
  end

  # 旁观者：LPC "$N在$M耳边小声地说了些话。"（只知耳语，看不见内容）
  def render("obscured", %{whispering_character: whispering_character, character: character}) do
    [
      CharacterView.render("name", %{character: whispering_character}),
      " 在 ",
      CharacterView.render("name", %{character: character}),
      " 耳边小声地说了些话。\n"
    ]
  end

  def render("character-not-found", %{name: name}) do
    ~i(角色 {color foreground="white"}#{name}{/color} 未找到。\n)
  end
end
