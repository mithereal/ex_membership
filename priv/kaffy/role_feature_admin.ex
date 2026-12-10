defmodule Membership.RoleFeatureAdmin do
  @behaviour Kaffy.ResourceAdmin

  alias Membership.{Feature, Role, RoleFeatures}

  def plural_name(_), do: "Role Features"
  def index(conn), do: RoleFeatures.index(conn)
  def build(_conn), do: %RoleFeatures{}

  def get(%{"role_id" => r_id, "feature_id" => f_id}) do
    Membership.Repo.repo().get_by!(RoleFeatures, role_id: r_id, feature_id: f_id)
  end

  def get(id) when is_binary(id) do
    [r_str, f_str] = String.split(id, ":")
    get(%{"role_id" => parse_id(r_str), "feature_id" => parse_id(f_str)})
  end

  def create(attrs), do: %RoleFeatures{} |> RoleFeatures.changeset(attrs) |> Membership.Repo.repo().insert()
  def update(rec, attrs), do: rec |> RoleFeatures.changeset(attrs) |> Membership.Repo.repo().update()
  def delete(rec), do: Membership.Repo.repo().delete(rec)
  def changeset(schema, params), do: RoleFeatures.changeset(schema, params)

  def form_fields(_conn) do
    [
      role_id: %{type: :select, choices: Enum.map(Membership.Repo.repo().all(Role), &{&1.identifier, &1.id})},
      feature_id: %{type: :select, choices: Enum.map(Membership.Repo.repo().all(Feature), &{&1.name, &1.id})}
    ]
  end

  @impl true
  def ordering(_schema), do: [asc: :role_id]

  defp parse_id(str) do
    case Integer.parse(str) do
      {int, ""} -> int
      _ -> str
    end
  end

  defimpl String.Chars, for: RoleFeatures do
    def to_string(s), do: "#{s.role_id}:#{s.feature_id}"
  end
end