defmodule Membership.FeatureLimit do
  @moduledoc """
  Attaches a metered limit, quota grant, or graduated overage pricing directly
  to a Membership.Feature.
  """
  use Membership.Schema
  import Ecto.Query

  alias Membership.Feature
  alias Membership.Meter
  alias Membership.FeatureLimit

  @primary_key {:id, Membership.Config.key_type(), autogenerate: true}
  @foreign_key_type Membership.Config.key_type()

  @limit_modes ~w(additive override cap)
  @overage_policies ~w(block charge_overage notify_only)

  schema "membership_feature_limits" do
    belongs_to(:feature, Feature)
    belongs_to(:meter, Meter)

    field(:limit_units, :integer, default: 0)
    field(:limit_mode, :string, default: "additive")
    field(:overage_policy, :string, default: "block")
    field(:overage_unit_price_cents, :integer, default: 0)
    field(:overage_batch_size, :integer, default: 1)
    field(:overage_tiers, {:array, :map}, default: [])

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(%FeatureLimit{} = struct, params \\ %{}) do
    struct
    |> cast(params, [
      :feature_id,
      :meter_id,
      :limit_units,
      :limit_mode,
      :overage_policy,
      :overage_unit_price_cents,
      :overage_batch_size,
      :overage_tiers
    ])
    |> normalize_tiers()
    |> validate_required([:feature_id, :meter_id, :limit_units, :limit_mode])
    |> validate_inclusion(:limit_mode, @limit_modes)
    |> validate_inclusion(:overage_policy, @overage_policies)
    |> validate_number(:limit_units, greater_than_or_equal_to: 0)
    |> validate_number(:overage_batch_size, greater_than: 0)
    |> validate_tiers()
    |> unique_constraint([:feature_id, :meter_id])
  end

  def set(%Feature{id: feature_id}, %Meter{id: meter_id}, attrs \\ %{}) do
    repo = Membership.Repo.repo()

    existing =
      from(fl in FeatureLimit, where: fl.feature_id == ^feature_id and fl.meter_id == ^meter_id)
      |> repo.one()

    params = attrs |> Map.new() |> Map.merge(%{feature_id: feature_id, meter_id: meter_id})

    case existing do
      nil -> changeset(%FeatureLimit{}, params) |> repo.insert()
      record -> changeset(record, params) |> repo.update()
    end
  end

  def for_feature_identifiers(identifiers) when is_list(identifiers) do
    repo = Membership.Repo.repo()

    from(fl in FeatureLimit,
      join: f in Feature,
      on: fl.feature_id == f.id,
      where: f.identifier in ^identifiers,
      preload: [:meter, :feature]
    )
    |> repo.all()
  end

  defp normalize_tiers(changeset) do
    case get_change(changeset, :overage_tiers) do
      nil ->
        changeset

      tiers when is_list(tiers) ->
        normalized = Enum.map(tiers, fn tier -> Map.new(tier, fn {k, v} -> {to_string(k), v} end) end)
        put_change(changeset, :overage_tiers, normalized)

      _ ->
        changeset
    end
  end

  defp validate_tiers(changeset) do
    tiers = get_field(changeset, :overage_tiers) || []

    valid? =
      Enum.all?(tiers, fn
        %{"unit_price_cents" => price} = t when is_integer(price) and price >= 0 ->
          up_to = Map.get(t, "up_to")
          batch = Map.get(t, "batch_size", 1)
          (is_nil(up_to) or (is_integer(up_to) and up_to > 0)) and is_integer(batch) and batch > 0

        _ ->
          false
      end)

    if valid?, do: changeset, else: add_error(changeset, :overage_tiers, "invalid tier bracket format")
  end

  def table, do: :membership_feature_limits
end

