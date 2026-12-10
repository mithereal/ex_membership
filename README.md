# 🛡 Membership 🛡

[![Coverage Status](https://coveralls.io)](https://coveralls.io)
![CircleCI](https://shields.io)
[![Version](https://shields.io)](https://hex.pm)
![GitHub](https://shields.io)

`Membership` is a turnkey membership, entitlement, and metered usage toolkit for Elixir and Ecto.
It combines granular ACLs (`Member`, `Plan`, `Role`, `Feature`) backed by ETS registries with Paddle-style metered allowances, feature-level limits, prepaid top-ups, and cycle-end overage rating.

## Features

- [x] `Member` -> `[Feature]`, `[Plan]`, and `[Role]` permission schemas
- [x] Runtime `calculated` permissions & `within_quota` DSL backed by ETS
- [x] **Meters & Plan Allowances** (`sum`, `count`, `max`, `unique_count`, rollover caps)
- [x] **Feature-Level Limits** (`additive` bonus packs, `override` limits, and `cap` ceilings)
- [x] **Idempotent Usage Tracking & Prepaid Top-Ups** (`record_usage/4`, `grant_topup/4`)
- [x] **Pre-Renewal Freeze & Graduated Overage Rating** (`freeze_and_rate/3` for Paddle, Braintree, and Stripe)
- [x] **Configurable Module Overrides** (`metering`, `rating`, `quota_resolver`, servers & supervisors)

## Installation

Add `:ex_membership` to your dependencies in `mix.exs`:

```elixir
def deps do
  [
    {:ex_membership, ">= 1.1.0"}
  ]
end
```

Configure your Repo and primary key strategy in `config/config.exs`:

```elixir
config :ex_membership,
  ecto_repos: [MyRepo],
  ecto_repo: MyRepo,
  primary_key_type: :uuid
```

Generate and run the migrations:

```bash
mix membership.install          # Generates both base ACL and metering migrations
mix membership.install --metering-only # Only generates the metering & feature limits migration
mix ecto.migrate
mix membership.components       # Optional Phoenix components
```

## Usage with Ecto

Link your application's `User` or `Account` schema to `Membership.Member`:

```elixir
defmodule Sample.User do
  use Ecto.Schema

  schema "users" do
    field :username, :string
    belongs_to :member, Membership.Member
    timestamps()
  end
end
```

`Membership` automatically resolves `%Membership.Member{}`, `%AnyStruct{member: %Membership.Member{}}`, or `%AnyStruct{member_id: id}` across all permission and metering functions.
## Metered Usage, Allowances & Feature Limits

### 1. Define Meters & Plan Allowances

```elixir
{:ok, api_meter} =
  Membership.Meter.create("api_calls", "API Calls", %{
    unit_label: "calls",
    aggregation_type: "sum",        # "sum" | "count" | "max" | "unique_count"
    reset_period: "billing_cycle"   # "billing_cycle" | "monthly" | "daily" | "never"
  })

{:ok, pro} = Membership.Plan.create("pro", "Pro Plan")

# Flat or graduated overage pricing + unused balance rollover
Membership.Plan.set_allowance(pro, api_meter, %{
  included_units: 10_000,
  overage_policy: "charge_overage", # "block" | "charge_overage" | "notify_only"
  rollover_cap_units: 2_500,
  overage_tiers: [
    %{"up_to" => 50_000, "unit_price_cents" => 40, "batch_size" => 1_000},
    %{"up_to" => nil, "unit_price_cents" => 20, "batch_size" => 1_000}
  ]
})
```

### 2. Attach Limits Directly to Features

Any `Membership.Feature` (whether granted via a `Plan`, `Role`, or directly to a `Member`) can modify metered quotas using `additive`, `override`, or `cap` modes:

```elixir
{:ok, bonus_pack} = Membership.Feature.create("bonus_50k", "50k Bonus API Calls")
Membership.Feature.set_limit(bonus_pack, api_meter, %{limit_units: 50_000, limit_mode: "additive"})

{:ok, sandbox_cap} = Membership.Feature.create("sandbox_cap", "Sandbox Safety Cap")
Membership.Feature.set_limit(sandbox_cap, api_meter, %{limit_units: 500, limit_mode: "cap"})
```

### 3. Gate Requests, Record Usage & Grant Top-Ups

```elixir
# O(1) quota check (works in controllers, Ash policies, or `permissions` DSL)
if Membership.within_quota?(user, "api_calls", 1) do
  # Idempotent usage recording (duplicate idempotency_keys are safely ignored)
  {:ok, balance} = Membership.record_usage(user, "api_calls", 1, idempotency_key: request_id)
end

# One-time prepaid unit top-up (idempotent when idempotency_key is provided)
{:ok, balance} = Membership.grant_topup(user, "api_calls", 5_000, idempotency_key: "topup_#{order_id}")

# Inspect all open balances for UI/dashboards
{:ok, balances} = Membership.Metering.summary(user)
```

### 4. Pre-Renewal Freeze & Overage Rating (Paddle / Braintree / Stripe)

Right before a subscription renews, freeze open balances and calculate gateway-ready overage line items:

```elixir
{:ok, line_items} = Membership.freeze_and_rate(user, period_start, period_end)
# => [%{meter_slug: "api_calls", description: "...", overage_units: 2500, billable_batches: 3, unit_amount_cents: 40, total_cents: 120}]

# After pushing add-ons / charges to your payment gateway:
:ok = Membership.Rating.mark_billed(user, period_start, period_end, external_invoice_id)
```
## Using with Ash Framework Policies

Use an `Ash.Policy.SimpleCheck` to gate actions with `Membership.within_quota?/3`, `Membership.has_plan?/3`, or `Membership.has_feature?/2`, and record usage in an `after_action` hook:

```elixir
defmodule MyApp.Policies.MembershipQuotaCheck do
  use Ash.Policy.SimpleCheck

  @impl true
  def describe(opts), do: "member satisfies quota #{inspect(opts)}"

  @impl true
  def match?(nil, _context, _opts), do: false
  def match?(actor, _context, opts) do
    Membership.within_quota?(actor, opts[:meter], opts[:units] || 1)
  end
end
```

## Overriding Modules in a Parent App

Host applications can swap or wrap any metering, rating, quota resolution, or supervision module in `config/config.exs`:

```elixir
config :ex_membership,
  metering: MyApp.Billing.CustomMetering,
  rating: MyApp.Billing.CustomRating,
  quota_resolver: MyApp.Billing.CustomQuotaResolver,
  member_server: MyApp.Membership.MemberServer,
  permission_server: MyApp.Membership.PermissionServer,
  plan_server: MyApp.Membership.PlanServer,
  role_server: MyApp.Membership.RoleServer,
  memberships_supervisor: MyApp.Membership.MembershipsSupervisor,
  permissions_supervisor: MyApp.Membership.PermissionsSupervisor
```

## Kaffy Configuration

Add `++ Membership.kaffy_resources()` to your Kaffy resources configuration in `config/config.exs`:

```elixir
config :kaffy,
  resources: [
    # ...your app resources...
  ] ++ Membership.kaffy_resources()
```

## Using with Ash Framework Policies

See the full **[Ash Framework Integration Guide](ASH.md)** for complete examples of `Ash.Policy.SimpleCheck`, post-action metered usage deduction (`Ash.Resource.Change`), variable-unit tracking (e.g., AI tokens), and parent-app overrides.


## License

[MIT © Jason Clark](mailto:mithereal@gmail.com)
