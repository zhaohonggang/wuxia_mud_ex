defmodule Kantele.Combat.Skills.ChuancaiJiyi do
  @moduledoc """
  武学实装「chuancai-jiyi」（源 chuancai-jiyi.c，由 translate_skill.exs 生成）

  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill, valid_learn, query_menu
  - perform/exert 路由骨架见 tmp/perf_out/chuancai_jiyi/
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "chuancai-jiyi"

  # LPC chuancai-jiyi.c: mapping query_menu(object me)。值为该菜的别名表，
  # cook 命令允许用别名点菜，再回写成正式菜名。
  @menu %{
    "香酥花生" => ["xiangshu huasheng"],
    "麻辣手撕鸡" => ["mala ji"],
    "手撕鸡" => ["shousi ji"],
    "三黄鸡" => ["sanhuang ji"],
    "干煸尤鱼" => ["ganbian youyu"],
    "鱼香肉丝" => ["yuxiang rousi"],
    "宫宝鸡丁" => ["gongbao jiding"],
    "红油肚片" => ["hongyou dupian"],
    "麻婆豆腐" => ["mapo doufu"],
    "夫妻肺片" => ["fuqi feipian"],
    "毛血旺" => ["maoxue wang"],
    "粉蒸肉" => ["fenzheng rou"]
  }

  @impl true
  @doc "LPC query_menu/1：正式菜名 -> 别名表"
  def query_menu(_character), do: @menu

  @impl true
  def valid_enable(usage), do: usage in ["cooking"]

  @impl true
  def practice_cost(), do: %{qi: 40, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 50 ->
        {:error, "你的体力不够了，无法锻炼手艺。\n"}

      character.meta.vitals.jing < 50 ->
        {:error, "你的精神不济，无法锻炼手艺。\n"}

      true ->
        :ok
    end
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions
end
