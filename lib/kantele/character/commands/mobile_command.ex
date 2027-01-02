defmodule Kantele.Character.MobileCommand do
  @moduledoc """
  LPC `cmds/usr/mobile.c` 等价命令。

  安全手机绑定：`mobile` / `mobile <手机号>` / `mobile <验证码>`。

  LPC 逻辑：
  1. 无参：若已绑定手机号（me->query("mobile")），提示当前号码；否则提示未绑定。
  2. 有参：
     - 若 arg 不匹配 ^1[3-9][0-9]{9}$ → "手机号码格式不正确！\n"
     - 若匹配且 temp[:verify_code] 存在：
       - arg == 验证码 → 设置 me->set("mobile", phone) 与 link_ob->set("mobile", phone)，删除 temp 验证码/手机号，输出 "手机号码绑定成功。\n"
       - arg != 验证码 → "验证码错误，请重试或重新发送！\n"
     - 若匹配且 temp[:verify_code] 不存在 → 生成 4 位随机验证码，保存 temp[:verify_code] / temp[:mobile]，输出 "收到验证码后请输入“mobile 验证码”完成验证。\n"

  EX 端：
  1. 无参：读取 character.meta.env[:mobile]；有 → 提示已绑定；无 → 提示未绑定。
  2. 有参：
     - 格式校验 ^1[3-9][0-9]{9}$，不通过 → "手机号码格式不正确！\n"
     - 有 temp[:verify_code]：
       - 匹配 → env[:mobile] = temp[:mobile]，删除 temp 两键，put_character + Records.save 落盘，输出 "手机号码绑定成功。\n"
       - 不匹配 → "验证码错误，请重试或重新发送！\n"
     - 无 temp[:verify_code] → 生成验证码，保存 temp，输出 "收到验证码后请输入“mobile 验证码”完成验证。\n"
     （SMS 发送由 SMS_D 完成，EX 侧留待后续补齐）
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.Character.Records

  @phone_regex ~r/^1[3-9][0-9]{9}$/
  @unbound "你还没有绑定安全手机，请输入“mobile 手机号码”根据提示完成绑定。\n"
  @bound_fmt "你当前绑定的手机号码是：__PHONE__，如需修改请输入：mobile 新号码\n"
  @format_err "手机号码格式不正确！\n"
  @code_err "验证码错误，请重试或重新发送！\n"
  @code_sent "收到验证码后请输入“mobile 验证码”完成验证。\n"
  @bound_ok "手机号码绑定成功。\n"

  def run(conn, %{"arg" => arg}) do
    arg = String.trim(arg || "")

    cond do
      arg == "" ->
        render_unbound(conn)

      true ->
        character = current_character(conn)
        temp = Map.get(character.meta, :temp, %{}) || %{}
        env = Map.get(character.meta, :env, %{}) || %{}

        case Map.get(temp, :verify_code) do
          nil ->
            # 无待验证验证码：arg 必须是手机号格式，才发验证码
            cond do
              not (arg =~ @phone_regex) ->
                conn
                |> render(CommandView, "text", %{text: @format_err})
                |> prompt(CommandView, "prompt", %{})

              true ->
                code = :rand.uniform(9000) + 1000

                new_temp =
                  Map.put(Map.put(temp, :verify_code, Integer.to_string(code)), :mobile, arg)

                conn
                |> put_character(%{character | meta: %{character.meta | temp: new_temp}})
                |> save
                |> render(CommandView, "text", %{text: @code_sent})
                |> prompt(CommandView, "prompt", %{})
            end

          verify_code ->
            # 有待验证验证码：
            # - arg 是手机号格式 → 重新发送验证码（覆盖旧手机号）
            # - arg 不是手机号格式 → 当作验证码进行比对
            cond do
              arg =~ @phone_regex ->
                code = :rand.uniform(9000) + 1000

                new_temp =
                  Map.put(Map.put(temp, :verify_code, Integer.to_string(code)), :mobile, arg)

                conn
                |> put_character(%{character | meta: %{character.meta | temp: new_temp}})
                |> save
                |> render(CommandView, "text", %{text: @code_sent})
                |> prompt(CommandView, "prompt", %{})

              true ->
                if String.trim(verify_code) == arg do
                  phone = Map.get(temp, :mobile)
                  new_env = Map.put(env, :mobile, phone)
                  new_temp = Map.delete(Map.delete(temp, :verify_code), :mobile)

                  conn
                  |> put_character(%{
                    character
                    | meta: %{character.meta | env: new_env, temp: new_temp}
                  })
                  |> save
                  |> render(CommandView, "text", %{text: @bound_ok})
                  |> prompt(CommandView, "prompt", %{})
                else
                  conn
                  |> render(CommandView, "text", %{text: @code_err})
                  |> prompt(CommandView, "prompt", %{})
                end
            end
        end
    end
  end

  def run(conn, %{}) do
    render_unbound(conn)
  end

  defp render_unbound(conn) do
    character = current_character(conn)
    env = Map.get(character.meta, :env, %{}) || %{}

    case Map.get(env, :mobile) do
      nil ->
        conn
        |> render(CommandView, "text", %{text: @unbound})
        |> prompt(CommandView, "prompt", %{})

      phone ->
        text = String.replace(@bound_fmt, "__PHONE__", phone)

        conn
        |> render(CommandView, "text", %{text: text})
        |> prompt(CommandView, "prompt", %{})
    end
  end

  defp save(conn) do
    Records.save(current_character(conn))
    conn
  end

  defp current_character(conn), do: conn.private.update_character || conn.character
end
