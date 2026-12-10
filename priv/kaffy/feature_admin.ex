defmodule Membership.FeatureAdmin do
  @moduledoc """
  Kaffy admin configuration for Membership.Feature.
  """
  alias Membership.Feature

  def plural_name(_), do: "Features"
  def singular_name(_), do: "Feature"

  def create_changeset(schema, attrs), do: Feature.changeset(schema, attrs)
  def update_changeset(schema, attrs), do: Feature.changeset(schema, attrs)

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
