defmodule Membership.MemberAdmin do
  @moduledoc """
  Kaffy admin configuration for Membership.Member.
  """
  alias Membership.Member

  def plural_name(_), do: "Members"
  def singular_name(_), do: "Member"

  def create_changeset(schema, attrs), do: Member.changeset(schema, attrs)
  def update_changeset(schema, attrs), do: Member.changeset(schema, attrs)

  def index(_) do
    [
      id: %{name: "ID"},
      identifier: %{name: "Identifier"},
      features: %{name: "Effective Features", value: &Enum.join(&1.features || [], ", ")}
    ]
  end

  def form_fields(_) do
    [
      identifier: nil
    ]
  end

  def ordering(_), do: [asc: :identifier]
end
