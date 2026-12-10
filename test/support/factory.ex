defmodule Membership.Factory do
  use ExMachina.Ecto, repo: Membership.TestRepo

  alias Membership.{
    Feature,
    FeatureLimit,
    Member,
    Meter,
    Plan,
    PlanAllowance,
    Role
  }

  def member_factory do
    %Member{
      id: id_sequence(),
      identifier: identifier_sequence()
    }
  end

  def plan_factory do
    plan = Faker.Color.En.name()

    %Plan{
      id: id_sequence(),
      identifier: sequence(:plan, &"#{plan}_#{&1}"),
      name: sequence(:plan_name, &"Generated plan-#{&1}")
    }
  end

  def role_factory do
    role = Faker.Color.En.name()

    %Role{
      id: id_sequence(),
      identifier: sequence(:role, &"#{role}_#{&1}"),
      name: sequence(:role_name, &"Generated role-#{&1}")
    }
  end

  def feature_factory do
    feature = Faker.Company.bullshit_suffix()

    %Feature{
      id: id_sequence(),
      identifier: sequence(:feature, &"#{feature}_#{&1}"),
      name: sequence(:feature_name, &"Generated feature-#{&1}")
    }
  end

  def meter_factory do
    %Meter{
      id: id_sequence(),
      slug: sequence(:meter_slug, &"meter_#{&1}"),
      name: sequence(:meter_name, &"Generated Meter #{&1}"),
      unit_label: "units",
      aggregation_type: "sum",
      reset_period: "billing_cycle",
      active: true
    }
  end

  def plan_allowance_factory do
    %PlanAllowance{
      id: id_sequence(),
      plan: build(:plan),
      meter: build(:meter),
      included_units: 1_000,
      overage_policy: "block",
      overage_unit_price_cents: 0,
      overage_batch_size: 1,
      overage_tiers: [],
      rollover_cap_units: 0
    }
  end

  def feature_limit_factory do
    %FeatureLimit{
      id: id_sequence(),
      feature: build(:feature),
      meter: build(:meter),
      limit_units: 500,
      limit_mode: "additive",
      overage_policy: "block",
      overage_unit_price_cents: 0,
      overage_batch_size: 1,
      overage_tiers: []
    }
  end

  def id_sequence do
    case Membership.Config.key_type() do
      :binary_id -> Ecto.UUID.generate()
      :integer -> sequence(:int_id, & &1)
      _ -> sequence(:id, &"#{&1}")
    end
  end

  def identifier_sequence do
    case Membership.Config.key_type() do
      :binary_id -> Ecto.UUID.generate()
      _ -> sequence(:identifier, &"member_#{&1}")
    end
  end
end
