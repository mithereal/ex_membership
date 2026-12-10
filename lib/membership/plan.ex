defmodule Membership.Plan do
  @moduledoc """
  Plan is the main representation of a single plan, its features, and its metered allowances.
  """
  use Membership.Schema
  import Ecto.Query

  alias Membership.Feature
  alias Membership.Plan
  alias Membership.PlanFeatures

  @typedoc "A plan struct"
  @type t :: %Plan{}

  @params ~w(identifier name)a
  @required_fields ~w(identifier name)a

  @primary_key {:id, Membership.Config.key_type(), autogenerate: true}
  @foreign_key_type Membership.Config.key_type()

  schema "membership_plans" do
    field(:identifier, :string)
    field(:name, :string)

    has_many(:allowances, Membership.PlanAllowance, foreign_key: :plan_id)

    many_to_many(:features, Feature,
      join_through: PlanFeatures,
      on_replace: :delete
    )
  end

  def changeset(%Plan{} = struct, %Plan{} = params) do
    changeset(struct, %{id: params.id, identifier: params.identifier, name: params.name})
  end

  def changeset(%Plan{} = struct, params) do
    struct
    |> cast(params, @params)
    |> cast_assoc(:features, required: false)
    |> validate_required(@required_fields)
    |> unique_constraint(:identifier, message: "Plan already exists")
  end

  def build(identifier, name, features \\ []) do
    changeset(%Plan{}, %{identifier: identifier, name: name, features: features})
    |> Ecto.Changeset.apply_changes()
  end

  def create(identifier, name, features \\ []) do
    repo = Membership.Repo.repo()

    {:ok, plan} =
      changeset(%Plan{}, %{identifier: identifier, name: name})
      |> repo.insert_or_update()

    Enum.each(features, fn f ->
      {:ok, feature} = Feature.create(f.identifier, f.name)
      grant(plan, feature)
    end)

    {:ok, plan}
  end

  def create(%Plan{} = plan), do: create(plan.identifier, plan.name, plan.features)

  def table, do: :membership_plans

  def set_allowance(%Plan{} = plan, %Membership.Meter{} = meter, attrs \\ %{}) do
    Membership.PlanAllowance.set(plan, meter, attrs)
  end

  def set_allowance(%Plan{} = plan, meter_slug, attrs)
      when is_binary(meter_slug) or is_atom(meter_slug) do
    case Membership.Meter.get_by_slug(meter_slug) do
      nil -> {:error, :meter_not_found}
      meter -> Membership.PlanAllowance.set(plan, meter, attrs)
    end
  end

  @spec grant(Plan.t() | map(), Plan.t() | Feature.t()) :: any()
  def grant(%Plan{id: id} = _plan, %Feature{id: feature_id} = _feature) do
    repo = Membership.Repo.repo()
    plan = Plan |> repo.get!(id)
    feature = Feature |> repo.get!(feature_id)

    revoke(feature, plan)

    res =
      %PlanFeatures{plan_id: plan.id, feature_id: feature.id}
      |> repo.insert()

    Membership.plan_server().reload()
    res
  end

  def grant(%{plan: %Plan{} = plan}, %Feature{} = feature), do: grant(plan, feature)

  def grant(%{plan_id: id}, %Feature{} = feature) do
    Membership.Repo.repo() |> then(& &1.get!(Plan, id)) |> grant(feature)
  end

  def grant(%Feature{id: feature_id} = _feature, %Plan{id: id} = _plan) do
    repo = Membership.Repo.repo()
    plan = Plan |> repo.get!(id)
    feature = Feature |> repo.get!(feature_id)

    revoke(feature, plan)

    res =
      %PlanFeatures{plan_id: plan.id, feature_id: feature.id}
      |> repo.insert()

    Membership.plan_server().reload()
    res
  end

  def grant(%{feature: feature}, %Plan{} = plan), do: grant(plan, feature)
  def grant(%{feature_id: id}, %Plan{} = plan), do: grant(plan, %Feature{id: id})
  def grant(_, _), do: raise(ArgumentError, message: "Bad arguments for giving grant")
  def grant(_, _, _), do: raise(ArgumentError, message: "Bad arguments for giving grant")
  @spec revoke(Plan.t() | map(), Plan.t() | Feature.t()) :: any()
  def revoke(%Plan{id: id} = _, %Feature{} = feature) do
    repo = Membership.Repo.repo()

    res =
      from(pa in PlanFeatures)
      |> where([pr], pr.plan_id == ^id and pr.feature_id == ^feature.id)
      |> repo.delete_all()

    Membership.plan_server().reload()
    res
  end

  def revoke(%{plan: %Plan{} = plan}, %Feature{} = feature), do: revoke(plan, feature)
  def revoke(%{plan_id: id}, %Feature{} = feature), do: revoke(%Plan{id: id}, feature)

  def revoke(%Feature{id: id} = _, %Plan{} = plan) do
    repo = Membership.Repo.repo()

    res =
      from(pa in PlanFeatures)
      |> where([pr], pr.feature_id == ^id and pr.plan_id == ^plan.id)
      |> repo.delete_all()

    Membership.plan_server().reload()
    res
  end

  def revoke(%{feature: %Feature{} = feature}, %Plan{} = plan), do: revoke(plan, feature)
  def revoke(%{feature_id: id}, %Plan{} = plan), do: revoke(%Feature{id: id}, plan)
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

  def all do
    repo = Membership.Repo.repo()

    repo.all(Membership.Plan)
    |> repo.preload(:features)
    |> Enum.map(fn x ->
      features = Enum.map(x.features, fn f -> f.identifier end)
      {x.identifier, features}
    end)
  end
end
