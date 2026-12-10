defmodule Membership.UsageBalanceAdmin do
  @moduledoc """
  Kaffy admin configuration for Membership.UsageBalance.
  """
  alias Membership.{Member, Meter, UsageBalance}

  def plural_name(_), do: "Usage Balances"
  def singular_name(_), do: "Usage Balance"

  def create_changeset(schema, attrs), do: UsageBalance.changeset(schema, attrs)
  def update_changeset(schema, attrs), do: UsageBalance.changeset(schema, attrs)

  def index(_) do
    [
      member_id: %{name: "Member", value: &member_label/1},
      meter_id: %{name: "Meter", value: &meter_label/1},
      allowance_units: %{name: "Allowance"},
      feature_bonus_units: %{name: "Feature Bonus"},
      topup_units: %{name: "Top-Up"},
      rollover_units: %{name: "Rollover"},
      consumed_units: %{name: "Consumed"},
      status: %{name: "Status"},
      period_end: %{name: "Period End"}
    ]
  end

  def form_fields(_) do
    [
      member_id: %{type: :select, choices: member_choices()},
      meter_id: %{type: :select, choices: meter_choices()},
      period_start: nil,
      period_end: nil,
      allowance_units: nil,
      feature_bonus_units: nil,
      topup_units: nil,
      rollover_units: nil,
      consumed_units: nil,
      status: %{type: :select, choices: [{"Open", "open"}, {"Frozen", "frozen"}, {"Billed", "billed"}]},
      external_invoice_ref: nil
    ]
  end

  defp member_choices, do: Membership.Repo.repo().all(Member) |> Enum.map(&{&1.identifier || to_string(&1.id), &1.id})
  defp meter_choices, do: Membership.Repo.repo().all(Meter) |> Enum.map(&{&1.slug, &1.id})

  defp member_label(row) do
    case Membership.Repo.repo().get(Member, row.member_id) do
      nil -> row.member_id
      m -> m.identifier || to_string(m.id)
    end
  end

  defp meter_label(row) do
    case Membership.Repo.repo().get(Meter, row.meter_id) do
      nil -> row.meter_id
      m -> m.slug
    end
  end

  def ordering(_), do: [desc: :period_start]
end
