# Changelog

All notable changes to `ex_membership` will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com),
and this project adheres to [Semantic Versioning](https://semver.org).

## - 2026-12-09

### Added
- **Metered Usage & Allowances (`Membership.Meter`, `Membership.PlanAllowance`):**
  - Added `Membership.Meter` supporting `:sum`, `:count`, `:max`, and `:unique_count` aggregation modes and `:billing_cycle`, `:monthly`, `:daily`, and `:never` reset periods.
  - Added `Membership.PlanAllowance` (`Plan.set_allowance/3`) with included units, unused balance rollover caps (`rollover_cap_units`), soft-limit telemetry thresholds, flat batch rates, and graduated/volume `overage_tiers`.
- **Feature-Level Quota Limits (`Membership.FeatureLimit`):**
  - Added `Membership.FeatureLimit` (`Feature.set_limit/3`) allowing any `Feature` (granted via `Plan`, `Role`, or directly to a `Member`) to modify quotas via `:additive`, `:override`, or `:cap` modes and define custom overage pricing.
- **Materialized Usage Balances, Prepaid Top-Ups & Idempotent Event Ledger (`Membership.UsageBalance`, `Membership.UsageEvent`, `Membership.Metering`):**
  - Added `Membership.within_quota?/3` and the `within_quota` DSL macro inside `permissions` blocks for O(1) quota gating.
  - Added idempotent `Membership.record_usage/4` deduplicated by `(meter_id, idempotency_key)` and `:telemetry` threshold notifications (`[:ex_membership, :meter, :threshold_crossed]`).
  - Added `Membership.grant_topup/4` for one-time prepaid consumable unit packs (`topup_units`).
  - Added `Membership.Metering.summary/1` for inspecting active member balances, rollovers, top-ups, and overages.
- **Pre-Renewal Freeze & Overage Rating (`Membership.Rating`):**
  - Added `Membership.freeze_and_rate/3` and `Membership.Rating.mark_billed/4` to freeze open cycle balances prior to renewal and compute flat or graduated overage line items (compatible with Paddle Billing, Braintree add-ons, and Stripe invoices).
- **Configurable Module Overrides (`Membership.Metering.Behaviour`, `Membership.Rating.Behaviour`):**
  - Added `Application` config resolvers for `:metering`, `:rating`, `:quota_resolver`, `:member_server`, `:permission_server`, `:plan_server`, `:role_server`, `:memberships_supervisor`, and `:permissions_supervisor`.
- **Mix Installer, Phoenix Components, Kaffy Admins & Ash Documentation:**
  - Updated `mix membership.install` (with `--metering-only` flag) and `priv/setup_metering.exs` supporting both `:uuid` and `:serial` key types.
  - Added `quota_bar/1` and `usage_summary/1` LiveView components to `Membership.Phoenix.Components`.
  - Added Kaffy admin modules (`MeterAdmin`, `PlanAllowanceAdmin`, `FeatureLimitAdmin`, `UsageBalanceAdmin`, `UsageEventAdmin`) and updated `mix membership.kaffy` and `Membership.kaffy_resources/0`.
  - Added `ASH.md` guide covering `Ash.Policy.SimpleCheck`, `Ash.Policy.FilterCheck`, and post-action `Ash.Resource.Change` usage recording.

### Fixed
- Fixed `Membership.Member.Server.show/1` to return `{:ok, state}` and updated `add_to_calculated_registry/2` to merge rules with `Keyword.put/3` instead of overwriting prior rules.
- Fixed `Membership.Plan.Server` and `Membership.Role.Server` to populate ETS immediately on boot (`handle_continue`) and reload ETS on both `grant/2` and `revoke/2`.
- Fixed `Membership.Feature.revoke/2` on `Role` associations to filter by `role_id` instead of `plan_id`.
- Fixed `Membership.load_and_store_member!/2` to accept binary UUID primary keys alongside integer IDs.
- Fixed Kaffy composite join admins (`MemberFeatureAdmin`, `MemberPlanAdmin`, `MemberRoleAdmin`, `PlanFeatureAdmin`, `RoleFeatureAdmin`) to resolve `Membership.Repo.repo()` at runtime and support both UUID and integer composite keys.

## - 2024-01-01

### Added
- Initial release with `Member`, `Plan`, `Role`, and `Feature` schemas, ETS-backed permission servers, runtime `calculated` permissions DSL, Phoenix pricing components, and Kaffy admin integration.
