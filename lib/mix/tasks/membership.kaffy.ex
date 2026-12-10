defmodule Mix.Tasks.Membership.Kaffy do
  @moduledoc """
  Run `mix membership.kaffy` to copy Kaffy admin modules into your app.
  """
  use Mix.Task

  @shortdoc "Generate Membership Kaffy admin files"

  @files ~w(
    feature_admin.ex
    feature_limit_admin.ex
    member_admin.ex
    member_feature_admin.ex
    member_plan_admin.ex
    member_role_admin.ex
    meter_admin.ex
    plan_admin.ex
    plan_allowance_admin.ex
    plan_feature_admin.ex
    role_admin.ex
    role_feature_admin.ex
    usage_balance_admin.ex
    usage_event_admin.ex
  )

  def run(_args) do
    priv_dir = Application.app_dir(:ex_membership, "/priv/kaffy")
    target_dir = Path.join(File.cwd!(), "lib/membership/kaffy")
    File.mkdir_p!(target_dir)

    Enum.each(@files, fn file ->
      Mix.Generator.create_file(
        Path.join(target_dir, file),
        EEx.eval_file(Path.join(priv_dir, file))
      )
    end)
  end
end
