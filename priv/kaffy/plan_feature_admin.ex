defmodule Membership.PlanFeatureAdmin do
  @behaviour Kaffy.ResourceAdmin

  alias Membership.{Feature, Plan, PlanFeatures}

  def plural_name(_), do: "Plan Features"
  def index(conn), do: PlanFeatures.index(conn)
  def build(_conn), do: %PlanFeatures{}

  def get(%{"plan_id" => p_id, "feature_id" => f_id}) do
    Membership.Repo.repo().get_by!(PlanFeatures, plan_id: p_id, feature_id: f_id)
  end

  def get(id) when is_binary(id) do
    [p_str, f_str] = String.split(id, ":")
    get(%{"plan_id" => parse_id(p_str), "feature_id" => parse_id(f_str)})
  end

  def create(attrs), do: %PlanFeatures{} |> PlanFeatures.changeset(attrs) |> Membership.Repo.repo().insert()
  def update(rec, attrs), do: rec |> PlanFeatures.changeset(attrs) |> Membership.Repo.repo().update()
  def delete(rec), do: Membership.Repo.repo().delete(rec)
  def changeset(schema, params), do: PlanFeatures.changeset(schema, params)

  def form_fields(_conn) do
    [
      plan_id: %{type: :select, choices: Enum.map(Membership.Repo.repo().all(Plan), &{&1.identifier, &1.id})},
      feature_id: %{type: :select, choices: Enum.map(Membership.Repo.repo().all(Feature), &{&1.name, &1.id})}
    ]
  end

  @impl true
  def ordering(_schema), do: [asc: :plan_id]

  defp parse_id(str) do
    case Integer.parse(str) do
      {int, ""} -> int
      _ -> str
    end
  end

  defimpl String.Chars, for: Membership.PlanFeatures do
    def to_string(s), do: "#{s.plan_id}:#{s.feature_id}"
  end
end
