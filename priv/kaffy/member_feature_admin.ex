defmodule Membership.MemberFeatureAdmin do
  @behaviour Kaffy.ResourceAdmin

  alias Membership.{Feature, Member, MemberFeatures}

  def plural_name(_), do: "Member Features"
  def index(conn), do: MemberFeatures.index(conn)
  def build(_conn), do: %MemberFeatures{}

  def get(%{"member_id" => m_id, "feature_id" => f_id}) do
    Membership.Repo.repo().get_by!(MemberFeatures, member_id: m_id, feature_id: f_id)
  end

  def get(id) when is_binary(id) do
    [m_str, f_str] = String.split(id, ":")
    get(%{"member_id" => parse_id(m_str), "feature_id" => parse_id(f_str)})
  end

  def create(attrs), do: %MemberFeatures{} |> MemberFeatures.changeset(attrs) |> Membership.Repo.repo().insert()
  def update(rec, attrs), do: rec |> MemberFeatures.changeset(attrs) |> Membership.Repo.repo().update()
  def delete(rec), do: Membership.Repo.repo().delete(rec)
  def changeset(schema, params), do: MemberFeatures.changeset(schema, params)

  def form_fields(_conn) do
    [
      member_id: %{type: :select, choices: Enum.map(Membership.Repo.repo().all(Member), &{&1.identifier, &1.id})},
      feature_id: %{type: :select, choices: Enum.map(Membership.Repo.repo().all(Feature), &{&1.name, &1.id})},
      permission: %{type: :select, choices: [{"Required", "required"}, {"Deny", "deny"}]}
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

  defimpl String.Chars, for: Membership.MemberFeatures do
    def to_string(s), do: "#{s.member_id}:#{s.feature_id}"
  end
end
