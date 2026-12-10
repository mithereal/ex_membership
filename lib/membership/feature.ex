defmodule Membership.Feature do
  @moduledoc """
  Feature is the main representation of a single feature flag and its optional metered limits.
  """
  use Membership.Schema
  import Ecto.Query

  @primary_key {:id, Membership.Config.key_type(), autogenerate: true}
  @foreign_key_type Membership.Config.key_type()

  alias Membership.Feature
  alias Membership.PlanFeatures
  alias Membership.RoleFeatures
  alias Membership.Plan
  alias Membership.Role

  @typedoc "A Feature struct"
  @type t :: %Feature{}

  schema "membership_features" do
    field(:identifier, :string)
    field(:name, :string)

    has_many(:limits, Membership.FeatureLimit, foreign_key: :feature_id)

    many_to_many(:plans, Plan,
      join_through: PlanFeatures,
      on_replace: :delete
    )

    many_to_many(:roles, Role,
      join_through: RoleFeatures,
      on_replace: :delete
    )
  end

  def changeset(%Feature{} = struct, params \\ %{}) do
    struct
    |> cast(params, [:identifier, :name])
    |> cast_assoc(:plans, required: false)
    |> cast_assoc(:roles, required: false)
    |> validate_required([:identifier, :name])
    |> unique_constraint(:identifier, message: "Feature already exists")
  end

  def build(identifier, name) do
    changeset(%Feature{}, %{identifier: identifier, name: name})
    |> Ecto.Changeset.apply_changes()
  end

  def create(identifier, name) do
    repo = Membership.Repo.repo()

    changeset(%Feature{}, %{identifier: identifier, name: name})
    |> repo.insert_or_update()
  end

  def table, do: :membership_features

  def set_limit(%Feature{} = feature, %Membership.Meter{} = meter, attrs \\ %{}) do
    Membership.FeatureLimit.set(feature, meter, attrs)
  end

  def set_limit(%Feature{} = feature, meter_slug, attrs)
      when is_binary(meter_slug) or is_atom(meter_slug) do
    case Membership.Meter.get_by_slug(meter_slug) do
      nil -> {:error, :meter_not_found}
      meter -> Membership.FeatureLimit.set(feature, meter, attrs)
    end
  end

  @spec grant(Feature.t() | map(), Plan.t() | Role.t() | Feature.t()) :: any()
  def grant(%Feature{id: id} = _feature, %Plan{id: plan_id} = _plan) do
    repo = Membership.Repo.repo()
    feature = Feature |> repo.get!(id)
    plan = Plan |> repo.get!(plan_id)

    revoke(feature, plan)

    %PlanFeatures{plan_id: plan.id, feature_id: feature.id}
    |> repo.insert()

    Membership.plan_server().reload()
    {:ok, Feature |> repo.get!(id) |> repo.preload(:plans)}
  end

  def grant(%{feature: %Feature{} = feature}, %Plan{} = plan), do: grant(feature, plan)

  def grant(%{feature_id: id}, %Plan{} = plan) do
    Membership.Repo.repo() |> then(& &1.get!(Feature, id)) |> grant(plan)
  end

  def grant(%Plan{} = plan, %Feature{} = feature), do: grant(feature, plan)
  def grant(%{plan: %Plan{} = plan}, %Feature{} = feature), do: grant(feature, plan)
  def grant(%{plan_id: id}, %Feature{} = feature), do: grant(feature, %Plan{id: id})

  def grant(%Feature{id: id} = _feature, %Role{id: role_id} = _role) do
    repo = Membership.Repo.repo()
    feature = Feature |> repo.get!(id)
    role = Role |> repo.get!(role_id)

    revoke(feature, role)

    RoleFeatures.changeset(%RoleFeatures{}, %{role_id: role.id, feature_id: feature.id})
    |> repo.insert()

    Membership.role_server().reload()
    {:ok, Feature |> repo.get!(id) |> repo.preload(:roles)}
  end

  def grant(%{feature: %Feature{} = feature}, %Role{} = role), do: grant(feature, role)
  def grant(%{feature_id: id}, %Role{} = role), do: grant(%Feature{id: id}, role)
  def grant(%Role{} = role, %Feature{} = feature), do: grant(feature, role)
  def grant(_, _), do: raise(ArgumentError, message: "Bad arguments for giving grant")
  def grant(_, _, _), do: raise(ArgumentError, message: "Bad arguments for giving grant")

  @spec revoke(Feature.t() | Plan.t() | Role.t() | map(), Feature.t() | Plan.t() | Role.t()) ::
          any()
  def revoke(%Feature{id: id} = _, %Plan{id: plan_id} = _) do
    repo = Membership.Repo.repo()

    res =
      from(pa in PlanFeatures)
      |> where([pr], pr.feature_id == ^id and pr.plan_id == ^plan_id)
      |> repo.delete_all()

    Membership.plan_server().reload()
    res
  end

  def revoke(%{feature: %Feature{} = feature}, %Plan{} = plan), do: revoke(feature, plan)
  def revoke(%{feature_id: id}, %Plan{} = plan), do: revoke(%Feature{id: id}, plan)
  def revoke(%Plan{} = plan, %Feature{} = feature), do: revoke(feature, plan)
  def revoke(%{plan: %Plan{} = plan}, %Feature{} = feature), do: revoke(feature, plan)
  def revoke(%{plan_id: id}, %Feature{} = feature), do: revoke(%Plan{id: id}, feature)

  def revoke(%Feature{id: id} = _, %Role{id: role_id} = _) do
    repo = Membership.Repo.repo()

    res =
      from(pa in RoleFeatures)
      |> where([pr], pr.feature_id == ^id and pr.role_id == ^role_id)
      |> repo.delete_all()

    Membership.role_server().reload()
    res
  end

  def revoke(%Role{} = role, %Feature{} = feature), do: revoke(feature, role)
  def revoke(%{role: %Role{} = role}, %Feature{} = feature), do: revoke(role, feature)
  def revoke(%{role_id: id}, %Feature{} = feature), do: revoke(%Role{id: id}, feature)
  def revoke(_, _), do: raise(ArgumentError, message: "Bad arguments for revoking grant")
  def revoke(_, _, _), do: raise(ArgumentError, message: "Bad arguments for revoking grant")

  def load_plan_feature(plan, %{
        __struct__: _feature_name,
        id: feature_id,
        identifier: _identifier
      }) do
    repo = Membership.Repo.repo()

    PlanFeatures
    |> where([e], e.plan_id == ^plan.id and e.feature_id == ^feature_id)
    |> repo.one()
  end
end
