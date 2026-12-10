defmodule Membership.PlanAllowanceAdmin do
  @moduledoc """
  Kaffy admin configuration for Membership.PlanAllowance.
  """
  alias Membership.{Meter, Plan, PlanAllowance}

  def plural_name(_), do: "Plan Allowances"
  def singular_name(_), do: "Plan Allowance"

  def create_changeset(schema, attrs), do: PlanAllowance.changeset(schema, attrs)
  def update_changeset(schema, attrs), do: PlanAllowance.changeset(schema, attrs)

  def index(_) do
    [
      plan_id: %{name: "Plan", value: &plan_label/1},
      meter_id: %{name: "Meter", value: &meter_label/1},
      included_units: %{name: "Included"},
      overage_policy: %{name: "Policy"},
      overage_unit_price_cents: %{name: "Overage Cents"},
      overage_batch_size: %{name: "Batch Size"},
      rollover_cap_units: %{name: "Rollover Cap"}
    ]
  end

  def form_fields(_) do
    [
      plan_id: %{type: :select, choices: plan_choices()},
      meter_id: %{type: :select, choices: meter_choices()},
      included_units: nil,
      overage_policy: %{
        type: :select,
        choices: [{"Block", "block"}, {"Charge Overage", "charge_overage"}, {"Notify Only", "notify_only"}]
      },
      overage_unit_price_cents: nil,
      overage_batch_size: nil,
      rollover_cap_units: nil,
      soft_limit_percent: nil
    ]
  end

  defp plan_choices, do: Membership.Repo.repo().all(Plan) |> Enum.map(&{&1.name, &1.id})
  defp meter_choices, do: Membership.Repo.repo().all(Meter) |> Enum.map(&{"#{&1.name} (#{&1.slug})", &1.id})

  defp plan_label(row) do
    case Membership.Repo.repo().get(Plan, row.plan_id) do
      nil -> row.plan_id
      plan -> plan.name
    end
  end

  defp meter_label(row) do
    case Membership.Repo.repo().get(Meter, row.meter_id) do
      nil -> row.meter_id
      meter -> meter.slug
    end
  end

  def ordering(_), do: [asc: :plan_id]
end
