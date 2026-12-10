defmodule Membership.UsageEvent do
  @moduledoc """
  Immutable, idempotent audit log of metered usage events.
  """
  use Membership.Schema

  alias Membership.Member
  alias Membership.Meter
  alias Membership.UsageBalance
  alias Membership.UsageEvent

  @primary_key {:id, Membership.Config.key_type(), autogenerate: true}
  @foreign_key_type Membership.Config.key_type()

  @typedoc "A UsageEvent struct"
  @type t :: %UsageEvent{}

  schema "membership_usage_events" do
    belongs_to(:member, Member)
    belongs_to(:meter, Meter)
    belongs_to(:usage_balance, UsageBalance)

    field(:idempotency_key, :string)
    field(:quantity, :integer, default: 1)
    field(:value_key, :string)
    field(:metadata, :map, default: %{})
    field(:recorded_at, :utc_datetime_usec)

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  def changeset(%UsageEvent{} = struct, params \\ %{}) do
    struct
    |> cast(params, [
      :member_id,
      :meter_id,
      :usage_balance_id,
      :idempotency_key,
      :quantity,
      :value_key,
      :metadata,
      :recorded_at
    ])
    |> put_default_recorded_at()
    |> validate_required([:member_id, :meter_id, :idempotency_key, :quantity, :recorded_at])
    |> unique_constraint([:meter_id, :idempotency_key])
  end

  defp put_default_recorded_at(changeset) do
    case get_field(changeset, :recorded_at) do
      nil -> put_change(changeset, :recorded_at, DateTime.utc_now())
      _ -> changeset
    end
  end

  def table, do: :membership_usage_events
end
