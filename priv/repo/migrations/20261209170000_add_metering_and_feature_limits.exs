defmodule Membership.Repo.Migrations.AddMeteringAndFeatureLimits do
  use Ecto.Migration

  alias Membership.Config

  def change do
    key_type = Config.key_type(:migration)

    create table(:membership_meters, primary_key: false) do
      add(:id, key_type, primary_key: {:id, key_type, autogenerate: true})
      add(:slug, :string, null: false)
      add(:name, :string, null: false)
      add(:unit_label, :string, default: "units", null: false)
      add(:aggregation_type, :string, default: "sum", null: false)
      add(:reset_period, :string, default: "billing_cycle", null: false)
      add(:active, :boolean, default: true, null: false)
      add(:metadata, :map, default: %{}, null: false)

      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:membership_meters, [:slug]))

    create table(:membership_plan_allowances, primary_key: false) do
      add(:id, key_type, primary_key: {:id, key_type, autogenerate: true})
      add(:plan_id, references(Membership.Plan.table(), type: key_type, on_delete: :delete_all), null: false)
      add(:meter_id, references(Membership.Meter.table(), type: key_type, on_delete: :delete_all), null: false)
      add(:included_units, :bigint, default: 0, null: false)
      add(:overage_policy, :string, default: "block", null: false)
      add(:overage_unit_price_cents, :integer, default: 0, null: false)
      add(:overage_batch_size, :integer, default: 1, null: false)
      add(:overage_tiers, {:array, :map}, default: [], null: false)
      add(:rollover_cap_units, :bigint, default: 0, null: false)
      add(:soft_limit_percent, :integer, default: 80, null: false)

      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:membership_plan_allowances, [:plan_id, :meter_id]))

    create table(:membership_feature_limits, primary_key: false) do
      add(:id, key_type, primary_key: {:id, key_type, autogenerate: true})
      add(:feature_id, references(Membership.Feature.table(), type: key_type, on_delete: :delete_all), null: false)
      add(:meter_id, references(Membership.Meter.table(), type: key_type, on_delete: :delete_all), null: false)
      add(:limit_units, :bigint, default: 0, null: false)
      add(:limit_mode, :string, default: "additive", null: false)
      add(:overage_policy, :string, default: "block", null: false)
      add(:overage_unit_price_cents, :integer, default: 0, null: false)
      add(:overage_batch_size, :integer, default: 1, null: false)
      add(:overage_tiers, {:array, :map}, default: [], null: false)

      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:membership_feature_limits, [:feature_id, :meter_id]))

    create table(:membership_usage_balances, primary_key: false) do
      add(:id, key_type, primary_key: {:id, key_type, autogenerate: true})
      add(:member_id, references(Membership.Member.table(), type: key_type, on_delete: :delete_all), null: false)
      add(:meter_id, references(Membership.Meter.table(), type: key_type, on_delete: :delete_all), null: false)
      add(:plan_id, references(Membership.Plan.table(), type: key_type, on_delete: :nilify_all))
      add(:period_start, :utc_datetime_usec, null: false)
      add(:period_end, :utc_datetime_usec, null: false)
      add(:allowance_units, :bigint, default: 0, null: false)
      add(:feature_bonus_units, :bigint, default: 0, null: false)
      add(:topup_units, :bigint, default: 0, null: false)
      add(:rollover_units, :bigint, default: 0, null: false)
      add(:consumed_units, :bigint, default: 0, null: false)
      add(:billed_overage_units, :bigint, default: 0, null: false)
      add(:status, :string, default: "open", null: false)
      add(:frozen_at, :utc_datetime_usec)
      add(:billed_at, :utc_datetime_usec)
      add(:external_invoice_ref, :string)

      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:membership_usage_balances, [:member_id, :meter_id, :period_start]))
    create(index(:membership_usage_balances, [:status, :period_end]))

    create table(:membership_usage_events, primary_key: false) do
      add(:id, key_type, primary_key: {:id, key_type, autogenerate: true})
      add(:member_id, references(Membership.Member.table(), type: key_type, on_delete: :delete_all), null: false)
      add(:meter_id, references(Membership.Meter.table(), type: key_type, on_delete: :delete_all), null: false)
      add(:usage_balance_id, references(Membership.UsageBalance.table(), type: key_type, on_delete: :nilify_all))
      add(:idempotency_key, :string, null: false)
      add(:quantity, :bigint, default: 1, null: false)
      add(:value_key, :string)
      add(:metadata, :map, default: %{}, null: false)
      add(:recorded_at, :utc_datetime_usec, null: false)

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create(unique_index(:membership_usage_events, [:meter_id, :idempotency_key]))
    create(index(:membership_usage_events, [:member_id, :meter_id, :recorded_at]))
  end
end
