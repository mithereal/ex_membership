defmodule Mix.Tasks.Membership.Install do
  @moduledoc """
  Run `mix membership.install` to generate Membership migrations
  (pass `--metering-only` to generate only the metering & feature limits migration).
  """
  use Mix.Task

  @shortdoc "Generate Membership Migrations"

  def run(args) do
    File.mkdir_p!("priv/repo/migrations")

    unless "--metering-only" in args do
      copy_template("setup_tables.exs", "#{timestamp()}_setup_membership_tables.exs")
    end

    # Offset by +1 second so Ecto always runs metering after setup_membership_tables
    copy_template("setup_metering.exs", "#{timestamp(1)}_add_metering_and_feature_limits.exs")
  end

  defp copy_template(template_name, output_filename) do
    source = Path.join(Application.app_dir(:ex_membership, "/priv"), template_name)
    target = Path.join(File.cwd!(), "priv/repo/migrations/#{output_filename}")
    Mix.Generator.create_file(target, EEx.eval_file(source))
  end

  defp timestamp(offset_seconds \\ 0) do
    secs = :calendar.datetime_to_gregorian_seconds(:calendar.universal_time()) + offset_seconds
    {{y, m, d}, {hh, mm, ss}} = :calendar.gregorian_seconds_to_datetime(secs)
    "#{y}#{pad(m)}#{pad(d)}#{pad(hh)}#{pad(mm)}#{pad(ss)}"
  end

  defp pad(i) when i < 10, do: <<?0, ?0 + i>>
  defp pad(i), do: to_string(i)
end
