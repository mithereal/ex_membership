defmodule Membership.Meter do
  @moduledoc """
  Defines a trackable usage meter (Paddle Billing "Meter" parity).
  """
  use Membership.Schema

  @primary_key {:id, Membership.Config.key_type(), autogenerate: true}
  @foreign_key_type Membership.Config.key_type()

  @aggregation_types ~w(sum count max unique_count)
  @reset_periods ~w(billing_cycle monthly daily never)

  schema "membership_meters" do
    field(:slug, :string)
    field(:name, :string)
    field(:unit_label, :string, default: "units")
    field(:aggregation_type, :string, default: "sum")
    field(:reset_period, :string, default: "billing_cycle")
    field(:active, :boolean, default: true)
    field(:metadata, :map, default: %{})

    has_many(:plan_allowances, Membership.PlanAllowance)
    has_many(:usage_balances, Membership.UsageBalance)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(struct \\ %__MODULE__{}, params) do
    struct
    |> cast(params, [
      :slug,
      :name,
      :unit_label,
      :aggregation_type,
      :reset_period,
      :active,
      :metadata
    ])
    |> validate_required([:slug, :name])
    |> validate_inclusion(:aggregation_type, @aggregation_types)
    |> validate_inclusion(:reset_period, @reset_periods)
    |> unique_constraint(:slug)
  end

  def create(attrs) do
    repo = Membership.Repo.repo()

    %__MODULE__{}
    |> changeset(attrs)
    |> repo.insert()
  end

  def get_by_slug(meter_slug) when is_binary(meter_slug) do
    Membership.Repo.repo().get_by(__MODULE__, slug: meter_slug)
  end

  def get_by_slug(_), do: nil

  def get_by_slug!(meter_slug) when is_binary(meter_slug) do
    Membership.Repo.repo().get_by!(__MODULE__, slug: meter_slug)
  end

  def table, do: :membership_meters
end
