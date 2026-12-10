defmodule Membership.UsageEventAdmin do
  @moduledoc """
  Kaffy admin configuration for Membership.UsageEvent (read-only audit log).
  """
  alias Membership.UsageEvent

  def plural_name(_), do: "Usage Events"
  def singular_name(_), do: "Usage Event"

  def authorized?(_, _), do: true
  def create_changeset(schema, attrs), do: UsageEvent.changeset(schema, attrs)
  def update_changeset(schema, attrs), do: UsageEvent.changeset(schema, attrs)

  def index(_) do
    [
      idempotency_key: %{name: "Idempotency Key"},
      member_id: %{name: "Member ID"},
      meter_id: %{name: "Meter ID"},
      quantity: %{name: "Quantity"},
      value_key: %{name: "Value Key"},
      recorded_at: %{name: "Recorded At"}
    ]
  end

  def ordering(_), do: [desc: :recorded_at]
end