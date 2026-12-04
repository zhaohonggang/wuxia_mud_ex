defmodule Kantele.World.InquiryFamilyReplyTest do
  @moduledoc "Task #1634/B2：胡逸之 ask_me 当前门派双分支文案。"

  use ExUnit.Case, async: true

  alias Kantele.World.InquiryHandlers.FamilyReply

  @config %{
    "family" => "关外胡家",
    "msg_match" => "干嘛？你师父没教你么？",
    "msg_other" => "这是在下擅长的本事，你要不要较量较量？"
  }

  test "本家弟子走 match 文案" do
    assert FamilyReply.choose_text(@config, "关外胡家", "胡斐", "胡逸之") ==
             "干嘛？你师父没教你么？"
  end

  test "外门/无门派走 other 文案" do
    assert FamilyReply.choose_text(@config, "丐帮", "郭靖", "胡逸之") ==
             "这是在下擅长的本事，你要不要较量较量？"

    assert FamilyReply.choose_text(@config, nil, "郭靖", "胡逸之") ==
             "这是在下擅长的本事，你要不要较量较量？"
  end
end
