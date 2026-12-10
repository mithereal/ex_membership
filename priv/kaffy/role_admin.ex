defmodule Membership.RoleAdmin do
  @moduledoc """
  Kaffy admin configuration for Membership.Role.
  """
  alias Membership.Role

  def plural_name(_), do: "Roles"
  def singular_name(_), do: "Role"

  def create_changeset(schema, attrs), do: Role.changeset(schema, attrs)
  def update_changeset(schema, attrs), do: Role.changeset(schema, attrs)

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
