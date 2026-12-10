defmodule Membership.MemberRoleAdmin do
  @behaviour Kaffy.ResourceAdmin

  alias Membership.{Member, MemberRoles, Role}

  def plural_name(_), do: "Member Roles"
  def index(conn), do: MemberRoles.index(conn)
  def build(_conn), do: %MemberRoles{}

  def get(%{"member_id" => m_id, "role_id" => r_id}) do
    Membership.Repo.repo().get_by!(MemberRoles, member_id: m_id, role_id: r_id)
  end

  def get(id) when is_binary(id) do
    [m_str, r_str] = String.split(id, ":")
    get(%{"member_id" => parse_id(m_str), "role_id" => parse_id(r_str)})
  end

  def create(attrs), do: %MemberRoles{} |> MemberRoles.changeset(attrs) |> Membership.Repo.repo().insert()
  def update(rec, attrs), do: rec |> MemberRoles.changeset(attrs) |> Membership.Repo.repo().update()
  def delete(rec), do: Membership.Repo.repo().delete(rec)
  def changeset(schema, params), do: MemberRoles.changeset(schema, params)

  def form_fields(_conn) do
    [
      member_id: %{type: :select, choices: Enum.map(Membership.Repo.repo().all(Member), &{&1.identifier, &1.id})},
      role_id: %{type: :select, choices: Enum.map(Membership.Repo.repo().all(Role), &{&1.name, &1.id})}
    ]
  end

  @impl true
  def ordering(_schema), do: [asc: :member_id]

  defp parse_id(str) do
    case Integer.parse(str) do
      {int, ""} -> int
      _ -> str
    end
  end

  defimpl String.Chars, for: Membership.MemberRoles do
    def to_string(s), do: "#{s.member_id}:#{s.role_id}"
  end
end
