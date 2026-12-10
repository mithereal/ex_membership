defmodule Membership.PlanAdmin do
  @moduledoc """
  Kaffy admin configuration for Membership.Plan.
  """
  alias Membership.Plan

  def plural_name(_), do: "Plans"
  def singular_name(_), do: "Plan"

  def create_changeset(schema, attrs), do: Plan.changeset(schema, attrs)
  def update_changeset(schema, attrs), do: Plan.changeset(schema, attrs)

  def index(_) do
    [
      identifier: %{name: "Identifier"},
      name: %{name: "Name"}
    ]
  end

  def form_fields(_) do
    [
      identifier: nil,
      name: nil
    ]
  end

  def ordering(_), do: [asc: :identifier]
end
