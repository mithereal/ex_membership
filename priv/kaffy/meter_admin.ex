defmodule Membership.MeterAdmin do
  @moduledoc """
  Kaffy admin configuration for Membership.Meter.
  """
  alias Membership.Meter

  def plural_name(_), do: "Meters"
  def singular_name(_), do: "Meter"

  def create_changeset(schema, attrs), do: Meter.changeset(schema, attrs)
  def update_changeset(schema, attrs), do: Meter.changeset(schema, attrs)

  def index(_) do
    [
      slug: %{name: "Slug"},
      name: %{name: "Name"},
      unit_label: %{name: "Unit"},
      aggregation_type: %{name: "Aggregation"},
      reset_period: %{name: "Reset Period"},
      active: %{name: "Active"}
    ]
  end

  def form_fields(_) do
    [
      slug: nil,
      name: nil,
      unit_label: nil,
      aggregation_type: %{
        type: :select,
        choices: [{"Sum", "sum"}, {"Count", "count"}, {"Max", "max"}, {"Unique Count", "unique_count"}]
      },
      reset_period: %{
        type: :select,
        choices: [
          {"Billing Cycle", "billing_cycle"},
          {"Monthly", "monthly"},
          {"Daily", "daily"},
          {"Never", "never"}
        ]
      },
      active: nil
    ]
  end

  def ordering(_), do: [asc: :slug]
end
