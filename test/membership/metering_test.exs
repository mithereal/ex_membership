defmodule Membership.MeteringTest do
  use Membership.EctoCase

  alias Membership.{
    FeatureLimit,
    Member,
    Metering,
    PlanAllowance,
    Rating,
    UsageBalance
  }

  setup do
    meter = insert(:meter, slug: "api_calls", name: "API Calls", unit_label: "calls")
    plan = insert(:plan, identifier: "pro", name: "Pro")
    member = insert(:member)

    %{meter: meter, plan: plan, member: member}
  end

  describe "PlanAllowance, idempotent usage & grant_topup/4" do
    test "enforces quota, deduplicates idempotent events, and stacks topups", %{
      meter: meter,
      plan: plan,
      member: member
    } do
      {:ok, _} = PlanAllowance.set(plan, meter, %{included_units: 100, overage_policy: "block"})
      Member.grant(member, plan)

      assert Membership.within_quota?(member, "api_calls", 100)
      refute Membership.within_quota?(member, "api_calls", 101)

      {:ok, bal1} = Membership.record_usage(member, "api_calls", 60, idempotency_key: "req-1")
      {:ok, bal2} = Membership.record_usage(member, "api_calls", 60, idempotency_key: "req-1")
      assert bal1.consumed_units == 60
      assert bal2.consumed_units == 60
      refute Membership.within_quota?(member, "api_calls", 41)

      {:ok, bal3} = Membership.grant_topup(member, "api_calls", 50, idempotency_key: "topup-1")
      {:ok, bal4} = Membership.grant_topup(member, "api_calls", 50, idempotency_key: "topup-1")
      assert bal3.topup_units == 50
      assert bal4.topup_units == 50
      assert UsageBalance.remaining_units(bal4) == 90
      assert Membership.within_quota?(member, "api_calls", 90)
    end
  end

  describe "FeatureLimit modifiers" do
    test "applies additive, override, and cap modifiers", %{
      meter: meter,
      plan: plan,
      member: member
    } do
      {:ok, _} = PlanAllowance.set(plan, meter, %{included_units: 1_000, overage_policy: "block"})
      Member.grant(member, plan)

      bonus_feat = insert(:feature, identifier: "bonus_500", name: "Bonus 500")
      {:ok, _} = FeatureLimit.set(bonus_feat, meter, %{limit_units: 500, limit_mode: "additive"})
      Member.grant(member, bonus_feat, "required")

      assert Membership.within_quota?(member, "api_calls", 1_500)
      refute Membership.within_quota?(member, "api_calls", 1_501)

      override_feat = insert(:feature, identifier: "ent_override", name: "Override")
      {:ok, _} = FeatureLimit.set(override_feat, meter, %{limit_units: 5_000, limit_mode: "override"})
      Member.grant(member, override_feat, "required")
      assert Membership.within_quota?(member, "api_calls", 5_500)

      cap_feat = insert(:feature, identifier: "sandbox_cap", name: "Cap")
      {:ok, _} = FeatureLimit.set(cap_feat, meter, %{limit_units: 2_000, limit_mode: "cap"})
      Member.grant(member, cap_feat, "required")
      assert Membership.within_quota?(member, "api_calls", 2_000)
      refute Membership.within_quota?(member, "api_calls", 2_001)
    end
  end
  describe "Cycle rollovers & graduated overage rating" do
    test "carries unused units up to rollover_cap_units", %{
      meter: meter,
      plan: plan,
      member: member
    } do
      {:ok, _} = PlanAllowance.set(plan, meter, %{included_units: 1_000, rollover_cap_units: 300})
      Member.grant(member, plan)

      p1_start = ~U[2026-01-01 00:00:00.000000Z]
      p1_end = ~U[2026-02-01 00:00:00.000000Z]
      {:ok, _} = Metering.sync_cycle_balances(member, p1_start, p1_end)
      {:ok, _} = Membership.record_usage(member, "api_calls", 400, recorded_at: ~U[2026-01-15 00:00:00.000000Z])

      p2_end = ~U[2026-03-01 00:00:00.000000Z]
      {:ok, [feb_bal]} = Metering.sync_cycle_balances(member, p1_end, p2_end)
      assert feb_bal.rollover_units == 300
      assert UsageBalance.total_available(feb_bal) == 1_300
    end

    test "freeze_and_rate calculates graduated overage tiers and marks billed", %{
      meter: meter,
      plan: plan,
      member: member
    } do
      tiers = [
        %{"up_to" => 1_000, "unit_price_cents" => 100, "batch_size" => 1_000},
        %{"up_to" => nil, "unit_price_cents" => 50, "batch_size" => 1_000}
      ]

      {:ok, _} =
        PlanAllowance.set(plan, meter, %{
          included_units: 500,
          overage_policy: "charge_overage",
          overage_tiers: tiers
        })

      Member.grant(member, plan)
      {p_start, p_end} = Metering.current_month_bounds()

      {:ok, _} = Membership.record_usage(member, "api_calls", 3_000)
      {:ok, items} = Membership.freeze_and_rate(member, p_start, p_end)

      assert length(items) == 2
      assert Enum.map(items, & &1.total_cents) == [100, 100]
      assert :ok == Rating.mark_billed(member, p_start, p_end, "inv_test_123")
    end
  end

  describe "Parent app module overrides" do
    test "delegates metering calls to configured :metering module", %{member: member} do
      defmodule CustomTestMetering do
        @behaviour Membership.Metering.Behaviour
        def within_quota?(_member, :special_override, _units), do: true
        def within_quota?(m, slug, u), do: Membership.Metering.within_quota?(m, slug, u)
        def record_usage(m, s, q, o), do: Membership.Metering.record_usage(m, s, q, o)
        def grant_topup(m, s, u, o), do: Membership.Metering.grant_topup(m, s, u, o)
        def sync_cycle_balances(m, s, e), do: Membership.Metering.sync_cycle_balances(m, s, e)
        def summary(m), do: Membership.Metering.summary(m)
      end

      prev = Application.get_env(:ex_membership, :metering)
      Application.put_env(:ex_membership, :metering, CustomTestMetering)

      try do
        assert Membership.within_quota?(member, :special_override, 999_999)
      after
        if prev do
          Application.put_env(:ex_membership, :metering, prev)
        else
          Application.delete_env(:ex_membership, :metering)
        end
      end
    end
  end
end
