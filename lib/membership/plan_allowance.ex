defmodule Membership.PlanAllowance do
  @moduledoc """
  Configures included quota, rollover caps, flat batch rates, and graduated
  overage tiers for a Plan + Meter pair.
  """
  use Membership.Schema
  import Ecto.Query

  alias Membership.Plan
  alias Membership.Meter
  alias Membership.PlanAllowance

  @primary_key {:id, Membership.Config.key_type(), autogenerate: true}
  @foreign_key_type Membership.Config.key_type()

  @typedoc "A PlanAllowance struct"
  @type t :: %PlanAllowance{}

  @overage_policies ~w(block charge_overage notify_only)

  schema "membership_plan_allowances" do
    belongs_to(:plan, Plan)
    belongs_to(:meter, Meter)

    field(:included_units, :integer, default: 0)
    field(:overage_policy, :string, default: "block")
    field(:overage_unit_price_cents, :integer, default: 0)
    field(:overage_batch_size, :integer, default: 1)
    field(:overage_tiers, {:array, :map}, default: [])
    field(:rollover_cap_units, :integer, default: 0)
    field(:soft_limit_percent, :integer, default: 80)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(%PlanAllowance{} = struct, params \\ %{}) do
    struct
    |> cast(params, [
      :plan_id,
      :meter_id,
      :included_units,
      :overage_policy,
      :overage_unit_price_cents,
      :overage_batch_size,
      :overage_tiers,
      :rollover_cap_units,
      :soft_limit_percent
    ])
    |> normalize_tiers()
    |> validate_required([:plan_id, :meter_id, :included_units, :overage_policy])
    |> validate_inclusion(:overage_policy, @overage_policies)
    |> validate_number(:included_units, greater_than_or_equal_to: 0)
    |> validate_number(:overage_unit_price_cents, greater_than_or_equal_to: 0)
    |> validate_number(:overage_batch_size, greater_than: 0)
    |> validate_number(:rollover_cap_units, greater_than_or_equal_to: 0)
    |> validate_tiers()
    |> unique_constraint([:plan_id, :meter_id])
  end

  @doc """
  Assigns or updates a metered allowance on a Plan.
  """
  def set(%Plan{id: plan_id}, %Meter{id: meter_id}, attrs \\ %{}) do
    repo = Membership.Repo.repo()

    existing =
      from(pa in PlanAllowance, where: pa.plan_id == ^plan_id and pa.meter_id == ^meter_id)
      |> repo.one()

    params =
      attrs
      |> Map.new()
      |> Map.merge(%{plan_id: plan_id, meter_id: meter_id})

    case existing do
      nil -> changeset(%PlanAllowance{}, params) |> repo.insert()
      record -> changeset(record, params) |> repo.update()
    end
  end

  def for_plan(%Plan{id: plan_id}), do: for_plan(plan_id)

  def for_plan(plan_id) do
    repo = Membership.Repo.repo()

    from(pa in PlanAllowance, where: pa.plan_id == ^plan_id, preload: [:meter])
    |> repo.all()
  end

  defp normalize_tiers(changeset) do
    case get_change(changeset, :overage_tiers) do
      nil ->
        changeset

      tiers when is_list(tiers) ->
        normalized =
          Enum.map(tiers, fn tier ->
            Map.new(tier, fn {k, v} -> {to_string(k), v} end)
          end)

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

  def table, do: :membership_plan_allowances
end
