defmodule Membership.UsageBalance do
  @moduledoc """
  Materialized per-member, per-cycle quota balance including plan allowances,
  feature limit modifiers, one-time prepaid top-ups, and rollovers.
  """
  use Membership.Schema

  alias Membership.{Member, Meter, Plan, UsageBalance}

  @primary_key {:id, Membership.Config.key_type(), autogenerate: true}
  @foreign_key_type Membership.Config.key_type()

  @statuses ~w(open frozen billed)

  schema "membership_usage_balances" do
    belongs_to(:member, Member)
    belongs_to(:meter, Meter)
    belongs_to(:plan, Plan)

    field(:period_start, :utc_datetime_usec)
    field(:period_end, :utc_datetime_usec)
    field(:allowance_units, :integer, default: 0)
    field(:feature_bonus_units, :integer, default: 0)
    field(:topup_units, :integer, default: 0)
    field(:rollover_units, :integer, default: 0)
    field(:consumed_units, :integer, default: 0)
    field(:billed_overage_units, :integer, default: 0)
    field(:status, :string, default: "open")
    field(:frozen_at, :utc_datetime_usec)
    field(:billed_at, :utc_datetime_usec)
    field(:external_invoice_ref, :string)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(%UsageBalance{} = struct, params \\ %{}) do
    struct
    |> cast(params, [
      :member_id,
      :meter_id,
      :plan_id,
      :period_start,
      :period_end,
      :allowance_units,
      :feature_bonus_units,
      :topup_units,
      :rollover_units,
      :consumed_units,
      :billed_overage_units,
      :status,
      :frozen_at,
      :billed_at,
      :external_invoice_ref
    ])
    |> validate_required([:member_id, :meter_id, :period_start, :period_end])
    |> validate_inclusion(:status, @statuses)
    |> validate_number(:topup_units, greater_than_or_equal_to: 0)
    |> unique_constraint([:member_id, :meter_id, :period_start])
  end

  def total_available(%UsageBalance{
        allowance_units: allow,
        feature_bonus_units: bonus,
        topup_units: topup,
        rollover_units: roll
      }) do
    max(allow + bonus + topup + roll, 0)
  end

  def remaining_units(%UsageBalance{consumed_units: consumed} = bal) do
    max(total_available(bal) - consumed, 0)
  end

  def overage_units(%UsageBalance{consumed_units: consumed} = bal) do
    max(consumed - total_available(bal), 0)
  end

  def table, do: :membership_usage_balances
end


