defmodule Membership.FeatureLimitAdmin do
  @moduledoc """
  Kaffy admin configuration for Membership.FeatureLimit.
  """
  alias Membership.{Feature, FeatureLimit, Meter}

  def plural_name(_), do: "Feature Limits"
  def singular_name(_), do: "Feature Limit"

  def create_changeset(schema, attrs), do: FeatureLimit.changeset(schema, attrs)
  def update_changeset(schema, attrs), do: FeatureLimit.changeset(schema, attrs)

  def index(_) do
    [
      feature_id: %{name: "Feature", value: &feature_label/1},
      meter_id: %{name: "Meter", value: &meter_label/1},
      limit_mode: %{name: "Mode"},
      limit_units: %{name: "Limit Units"},
      overage_policy: %{name: "Policy"},
      overage_unit_price_cents: %{name: "Overage Cents"}
    ]
  end

  def form_fields(_) do
    [
      feature_id: %{type: :select, choices: feature_choices()},
      meter_id: %{type: :select, choices: meter_choices()},
      limit_mode: %{
        type: :select,
        choices: [{"Additive (+)", "additive"}, {"Override (=)", "override"}, {"Cap (Max)", "cap"}]
      },
      limit_units: nil,
      overage_policy: %{
        type: :select,
        choices: [{"Block", "block"}, {"Charge Overage", "charge_overage"}, {"Notify Only", "notify_only"}]
      },
      overage_unit_price_cents: nil,
      overage_batch_size: nil
    ]
  end

  defp feature_choices, do: Membership.Repo.repo().all(Feature) |> Enum.map(&{&1.name, &1.id})
  defp meter_choices, do: Membership.Repo.repo().all(Meter) |> Enum.map(&{"#{&1.name} (#{&1.slug})", &1.id})

  defp feature_label(row) do
    case Membership.Repo.repo().get(Feature, row.feature_id) do
      nil -> row.feature_id
      f -> f.name
    end
  end

  defp meter_label(row) do
    case Membership.Repo.repo().get(Meter, row.meter_id) do
      nil -> row.meter_id
      m -> m.slug
    end
  end

  def ordering(_), do: [asc: :feature_id]
end
