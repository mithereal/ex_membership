defmodule Membership.Role do
  @moduledoc """
  Role is the main representation of feature flags assigned to a role.
  """

  use Membership.Schema
  import Ecto.Query

  alias Membership.Role
  alias Membership.Feature
  alias Membership.RoleFeatures

  @primary_key {:id, Membership.Config.key_type(), autogenerate: true}
  @foreign_key_type Membership.Config.key_type()

  @typedoc "A Role struct"
  @type t :: %Role{}

  schema "membership_roles" do
    field(:identifier, :string)
    field(:name, :string)

    many_to_many(:features, Feature,
      join_through: RoleFeatures,
      on_replace: :delete
    )
  end

  def changeset(%Role{} = struct, params \\ %{}) do
    struct
    |> cast(params, [:identifier, :name])
    |> cast_assoc(:features, required: false)
    |> validate_required([:identifier, :name])
    |> unique_constraint(:identifier, message: "Role already exists")
  end

  def build(identifier, name) do
    changeset(%Role{}, %{identifier: identifier, name: name})
    |> Ecto.Changeset.apply_changes()
  end

  def create(identifier, name, features \\ []) do
    repo = Membership.Repo.repo()

    {:ok, role} =
      changeset(%Role{}, %{identifier: identifier, name: name})
      |> repo.insert_or_update()

    Enum.each(features, fn f ->
      {:ok, feature} = Feature.create(f.identifier, f.name)
      grant(role, feature)
    end)

    {:ok, role}
  end

  def table, do: :membership_roles

  @spec grant(Role.t() | map(), Role.t() | Feature.t()) :: any()
  def grant(%Role{id: id} = _role, %Feature{id: feature_id} = _feature) do
    repo = Membership.Repo.repo()
    role = Role |> repo.get!(id)
    feature = Feature |> repo.get!(feature_id)

    revoke(feature, role)

    res =
      %RoleFeatures{role_id: role.id, feature_id: feature.id}
      |> repo.insert()

    Membership.role_server().reload()
    res
  end

  def grant(%{role: %Role{} = role}, %Feature{} = feature), do: grant(role, feature)

  def grant(%{role_id: id}, %Feature{} = feature) do
    Membership.Repo.repo() |> then(& &1.get!(Role, id)) |> grant(feature)
  end

  def grant(%Feature{id: feature_id} = _feature, %Role{id: id} = _role) do
    repo = Membership.Repo.repo()
    role = Role |> repo.get!(id)
    feature = Feature |> repo.get!(feature_id)

    revoke(feature, role)

    res =
      %RoleFeatures{role_id: role.id, feature_id: feature.id}
      |> repo.insert()

    Membership.role_server().reload()
    res
  end

  def grant(%{feature: feature}, %Role{} = role), do: grant(role, feature)
  def grant(%{feature_id: id}, %Role{} = role), do: grant(role, %Feature{id: id})
  def grant(_, _), do: raise(ArgumentError, message: "Bad arguments for giving grant")
  def grant(_, _, _), do: raise(ArgumentError, message: "Bad arguments for giving grant")
  @spec revoke(Role.t() | map(), Role.t() | Feature.t()) :: any()
  def revoke(%Role{id: id} = _, %Feature{} = feature) do
    repo = Membership.Repo.repo()

    res =
      from(pa in RoleFeatures)
      |> where([pr], pr.role_id == ^id and pr.feature_id == ^feature.id)
      |> repo.delete_all()

    Membership.role_server().reload()
    res
  end

  def revoke(%{role: %Role{} = role}, %Feature{} = feature), do: revoke(role, feature)
  def revoke(%{role_id: id}, %Feature{} = feature), do: revoke(%Role{id: id}, feature)

  def revoke(%Feature{id: id} = _, %Role{} = role) do
    repo = Membership.Repo.repo()

    res =
      from(pa in RoleFeatures)
      |> where([pr], pr.feature_id == ^id and pr.role_id == ^role.id)
      |> repo.delete_all()

    Membership.role_server().reload()
    res
  end

  def revoke(%{feature: %Feature{} = feature}, %Role{} = role), do: revoke(role, feature)
  def revoke(%{feature_id: id}, %Role{} = role), do: revoke(%Feature{id: id}, role)
  def revoke(_, _), do: raise(ArgumentError, message: "Bad arguments for revoking grant")
  def revoke(_, _, _), do: raise(ArgumentError, message: "Bad arguments for revoking grant")

  def load_role_feature(role, %{
        __struct__: _feature_name,
        id: feature_id,
        identifier: _identifier
      }) do
    repo = Membership.Repo.repo()

    RoleFeatures
    |> where([e], e.role_id == ^role.id and e.feature_id == ^feature_id)
    |> repo.one()
  end

  def all do
    repo = Membership.Repo.repo()

    repo.all(Membership.Role)
    |> repo.preload(:features)
    |> Enum.map(fn x ->
      features = Enum.map(x.features, fn f -> f.identifier end)
      {x.identifier, features}
    end)
  end
end
