alias Membership.{
  Feature,
  FeatureLimit,
  Member,
  Meter,
  Metering,
  Plan,
  PlanAllowance,
  Role
}

# 1. Core Features
{:ok, feature_author} = Feature.create("author_document", "Author Document")
{:ok, feature_settings} = Feature.create("change_settings", "Change Settings")
{:ok, feature_bonus_50k} = Feature.create("bonus_50k_tokens", "50k Bonus AI Tokens Pack")
{:ok, feature_ent_override} = Feature.create("enterprise_api_override", "Enterprise 1M API Override")
{:ok, feature_sandbox_cap} = Feature.create("sandbox_rate_cap", "Sandbox 500 API Safety Cap")

# 2. Plans
{:ok, bronze} = Plan.create("bronze", "Bronze Plan")
{:ok, silver} = Plan.create("silver", "Silver Plan")
{:ok, gold} = Plan.create("gold", "Gold Plan")

Feature.grant(feature_author, bronze)
Feature.grant(feature_settings, bronze)

Feature.grant(feature_author, silver)
Feature.grant(feature_settings, silver)

Feature.grant(feature_author, gold)
Feature.grant(feature_settings, gold)

# 3. Roles (with Role-granted FeatureLimit example)
{:ok, qa_role} = Role.create("internal_qa", "Internal QA")
Role.grant(qa_role, feature_ent_override)

# 4. Meters (sum, unique_count)
{:ok, api_meter} =
  Meter.create("api_calls", "API Calls", %{
    unit_label: "calls",
    aggregation_type: "sum",
    reset_period: "billing_cycle"
  })

{:ok, token_meter} =
  Meter.create("ai_tokens", "AI Tokens", %{
    unit_label: "tokens",
    aggregation_type: "sum",
    reset_period: "billing_cycle"
  })

{:ok, seats_meter} =
  Meter.create("active_seats", "Active Seats", %{
    unit_label: "seats",
    aggregation_type: "unique_count",
    reset_period: "monthly"
  })
# 5. Plan Allowances (Hard Block, Rollover Caps & Graduated Overage Tiers)
# Bronze: hard-blocked at 1,000 API calls & 10,000 AI tokens
Plan.set_allowance(bronze, api_meter, %{
  included_units: 1_000,
  overage_policy: "block"
})

Plan.set_allowance(bronze, token_meter, %{
  included_units: 10_000,
  overage_policy: "block"
})

# Silver: 10,000 API calls + 2,500 rollover cap + flat overages ($0.50 per 1,000 calls)
Plan.set_allowance(silver, api_meter, %{
  included_units: 10_000,
  overage_policy: "charge_overage",
  overage_unit_price_cents: 50,
  overage_batch_size: 1_000,
  rollover_cap_units: 2_500
})

# Gold: 100,000 API calls + graduated volume brackets + 10 included seats
Plan.set_allowance(gold, api_meter, %{
  included_units: 100_000,
  overage_policy: "charge_overage",
  rollover_cap_units: 25_000,
  overage_tiers: [
    %{"up_to" => 50_000, "unit_price_cents" => 40, "batch_size" => 1_000},
    %{"up_to" => nil, "unit_price_cents" => 20, "batch_size" => 1_000}
  ]
})

Plan.set_allowance(gold, seats_meter, %{
  included_units: 10,
  overage_policy: "charge_overage",
  overage_unit_price_cents: 1_500,
  overage_batch_size: 1
})

# 6. Feature Limits (Additive Bonus, Override, and Cap)
Feature.set_limit(feature_bonus_50k, token_meter, %{
  limit_units: 50_000,
  limit_mode: "additive"
})

Feature.set_limit(feature_ent_override, api_meter, %{
  limit_units: 1_000_000,
  limit_mode: "override"
})

Feature.set_limit(feature_sandbox_cap, api_meter, %{
  limit_units: 500,
  limit_mode: "cap"
})

# 7. Sample Demo Member with Active Cycle Balance & Prepaid Top-Up
repo = Membership.Repo.repo()

demo_member =
  case repo.get_by(Member, identifier: "demo_member_1") do
    nil -> %Member{} |> Member.changeset(%{identifier: "demo_member_1"}) |> repo.insert!()
    existing -> existing
  end

Member.grant(demo_member, silver)
Member.grant(demo_member, feature_bonus_50k, "required")

{period_start, period_end} = Metering.current_month_bounds()
Metering.sync_cycle_balances(demo_member, period_start, period_end)
Membership.grant_topup(demo_member, "api_calls", 1_000, idempotency_key: "seed-topup-1")
