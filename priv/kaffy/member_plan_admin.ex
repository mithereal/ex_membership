defmodule Membership.MemberPlanAdmin do
  @behaviour Kaffy.ResourceAdmin

  alias Membership.{Member, MemberPlans, Plan}

  def plural_name(_), do: "Member Plans"
  def index(conn), do: MemberPlans.index(conn)
  def build(_conn), do: %MemberPlans{}

  def get(%{"member_id" => m_id, "plan_id" => p_id}) do
    Membership.Repo.repo().get_by!(MemberPlans, member_id: m_id, plan_id: p_id)
  end

  def get(id) when is_binary(id) do
    [m_str, p_str] = String.split(id, ":")
    get(%{"member_id" => parse_id(m_str), "plan_id" => parse_id(p_str)})
  end

  def create(attrs), do: %MemberPlans{} |> MemberPlans.changeset(attrs) |> Membership.Repo.repo().insert()
  def update(rec, attrs), do: rec |> MemberPlans.changeset(attrs) |> Membership.Repo.repo().update()
  def delete(rec), do: Membership.Repo.repo().delete(rec)
  def changeset(schema, params), do: MemberPlans.changeset(schema, params)

  def form_fields(_conn) do
    [
      member_id: %{type: :select, choices: Enum.map(Membership.Repo.repo().all(Member), &{&1.identifier, &1.id})},
      plan_id: %{type: :select, choices: Enum.map(Membership.Repo.repo().all(Plan), &{&1.name, &1.id})}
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

  defimpl String.Chars, for: Membership.MemberPlans do
    def to_string(s), do: "#{s.member_id}:#{s.plan_id}"
  end
end
