defmodule Membership.Metering do
  @moduledoc """
  Default runtime engine for metered usage tracking, plan + feature quota resolution,
  one-time prepaid top-ups, balance initialization, and quota gating.
  """
  @behaviour Membership.Metering.Behaviour
  @behaviour Membership.Metering.QuotaResolverBehaviour

  import Ecto.Query

  alias Membership.{FeatureLimit, Member, Meter, PlanAllowance, UsageBalance, UsageEvent}

  defp quota_resolver do
    Application.get_env(:ex_membership, :quota_resolver, __MODULE__)
  end

  @impl Membership.Metering.Behaviour
  def sync_cycle_balances(member_or_actor, period_start, period_end) do
    repo = Membership.Repo.repo()

    with {:ok, member} <- resolve_member(member_or_actor) do
      member = repo.preload(member, plans: [allowances: :meter])
      feature_limits = FeatureLimit.for_feature_identifiers(member.features || [])

      meter_ids =
        (Enum.flat_map(member.plans, fn p -> Enum.map(p.allowances, & &1.meter_id) end) ++
           Enum.map(feature_limits, & &1.meter_id))
        |> Enum.uniq()

      balances =
        Enum.map(meter_ids, fn meter_id ->
          quota = quota_resolver().effective_quota_for_member(repo, member, meter_id)
          rollover = compute_rollover(repo, member.id, meter_id, period_start, quota.rollover_cap)

          upsert_balance(repo, %{
            member_id: member.id,
            meter_id: meter_id,
            plan_id: quota.primary_plan_id,
            period_start: period_start,
            period_end: period_end,
            allowance_units: quota.base_units,
            feature_bonus_units: quota.feature_bonus_units,
            rollover_units: rollover,
            status: "open"
          })
        end)

      {:ok, balances}
    end
  end

  @impl Membership.Metering.Behaviour
  def within_quota?(member_or_actor, meter_slug, units \\ 1) do
    repo = Membership.Repo.repo()

    with {:ok, member} <- resolve_member(member_or_actor),
         %Meter{id: meter_id, active: true} <- Meter.get_by_slug(meter_slug) do
      quota = quota_resolver().effective_quota_for_member(repo, member, meter_id)
      balance = fetch_open_balance(repo, member.id, meter_id)

      case {balance, quota.overage_policy} do
        {_, p} when p in ["charge_overage", "notify_only"] -> true
        {nil, _} -> quota.total_units >= units
        {%UsageBalance{} = bal, _} -> UsageBalance.remaining_units(bal) >= units
      end
    else
      _ -> false
    end
  end

  @impl Membership.Metering.Behaviour
  def grant_topup(member_or_actor, meter_slug, units, opts \\ [])
      when is_integer(units) and units > 0 do
    repo = Membership.Repo.repo()
    now = Keyword.get(opts, :recorded_at, DateTime.utc_now())
    idem_key = Keyword.get(opts, :idempotency_key)

    with {:ok, member} <- resolve_member(member_or_actor),
         %Meter{active: true} = meter <- Meter.get_by_slug(meter_slug) do
      repo.transaction(fn ->
        balance = ensure_open_balance!(repo, member, meter, now)

        if idem_key do
          # Record a 0-consumption topup audit event to guarantee idempotency on webhook retries
          cs =
            UsageEvent.changeset(%UsageEvent{}, %{
              member_id: member.id,
              meter_id: meter.id,
              usage_balance_id: balance.id,
              idempotency_key: "topup:#{idem_key}",
              quantity: 0,
              metadata:
                Map.merge(Keyword.get(opts, :metadata, %{}), %{
                  "type" => "topup",
                  "units" => units
                }),
              recorded_at: now
            })

          case repo.insert(cs,
                 on_conflict: :nothing,
                 conflict_target: [:meter_id, :idempotency_key]
               ) do
            {:ok, %UsageEvent{id: nil}} -> balance
            {:ok, _} -> increment_topup!(repo, balance.id, units)
            {:error, err} -> repo.rollback(err)
          end
        else
          increment_topup!(repo, balance.id, units)
        end
      end)
    else
      nil -> {:error, :meter_not_found}
      {:error, reason} -> {:error, reason}
    end
  end

  @impl Membership.Metering.Behaviour
  def record_usage(member_or_actor, meter_slug, quantity \\ 1, opts \\ []) do
    repo = Membership.Repo.repo()
    now = Keyword.get(opts, :recorded_at, DateTime.utc_now())
    idempotency_key = Keyword.get_lazy(opts, :idempotency_key, fn -> Ecto.UUID.generate() end)
    value_key = Keyword.get(opts, :value_key)
    metadata = Keyword.get(opts, :metadata, %{})

    with {:ok, member} <- resolve_member(member_or_actor),
         %Meter{active: true} = meter <- Meter.get_by_slug(meter_slug) do
      repo.transaction(fn ->
        balance = ensure_open_balance!(repo, member, meter, now)

        changeset =
          UsageEvent.changeset(%UsageEvent{}, %{
            member_id: member.id,
            meter_id: meter.id,
            usage_balance_id: balance.id,
            idempotency_key: to_string(idempotency_key),
            quantity: quantity,
            value_key: value_key,
            metadata: metadata,
            recorded_at: now
          })

        case repo.insert(changeset,
               on_conflict: :nothing,
               conflict_target: [:meter_id, :idempotency_key]
             ) do
          {:ok, %UsageEvent{id: nil}} ->
            balance

          {:ok, %UsageEvent{}} ->
            updated = apply_aggregation!(repo, meter, balance, quantity, value_key)
            emit_threshold_telemetry(member, meter, updated)
            updated

          {:error, err} ->
            repo.rollback(err)
        end
      end)
    else
      nil -> {:error, :meter_not_found}
      {:error, reason} -> {:error, reason}
    end
  end

  @impl Membership.Metering.Behaviour
  def summary(member_or_actor) do
    repo = Membership.Repo.repo()

    with {:ok, member} <- resolve_member(member_or_actor) do
      balances =
        from(b in UsageBalance,
          where: b.member_id == ^member.id and b.status == "open",
          preload: [:meter, :plan]
        )
        |> repo.all()

      items =
        Enum.map(balances, fn bal ->
          %{
            meter_slug: bal.meter.slug,
            meter_name: bal.meter.name,
            unit_label: bal.meter.unit_label,
            period_start: bal.period_start,
            period_end: bal.period_end,
            allowance_units: bal.allowance_units,
            feature_bonus_units: bal.feature_bonus_units,
            topup_units: bal.topup_units,
            rollover_units: bal.rollover_units,
            consumed_units: bal.consumed_units,
            remaining_units: UsageBalance.remaining_units(bal),
            overage_units: UsageBalance.overage_units(bal),
            status: bal.status
          }
        end)

      {:ok, items}
    end
  end

  @impl Membership.Metering.QuotaResolverBehaviour
  def effective_quota_for_member(repo, %Member{} = member, meter_id) do
    member = repo.preload(member, :plans)
    plan_ids = Enum.map(member.plans, & &1.id)

    plan_allowances =
      from(pa in PlanAllowance, where: pa.plan_id in ^plan_ids and pa.meter_id == ^meter_id)
      |> repo.all()

    feature_limits =
      FeatureLimit.for_feature_identifiers(member.features || [])
      |> Enum.filter(&(&1.meter_id == meter_id))

    base_units = Enum.sum(Enum.map(plan_allowances, & &1.included_units))

    override_units =
      feature_limits |> Enum.filter(&(&1.limit_mode == "override")) |> Enum.map(& &1.limit_units)

    additive_units =
      feature_limits
      |> Enum.filter(&(&1.limit_mode == "additive"))
      |> Enum.map(& &1.limit_units)
      |> Enum.sum()

    cap_units =
      feature_limits |> Enum.filter(&(&1.limit_mode == "cap")) |> Enum.map(& &1.limit_units)

    starting_units = if override_units == [], do: base_units, else: Enum.max(override_units)
    uncapped_total = starting_units + additive_units

    final_total =
      if cap_units == [], do: uncapped_total, else: min(uncapped_total, Enum.min(cap_units))

    policies =
      Enum.map(plan_allowances, & &1.overage_policy) ++
        Enum.map(feature_limits, & &1.overage_policy)

    policy =
      cond do
        "charge_overage" in policies -> "charge_overage"
        "notify_only" in policies -> "notify_only"
        true -> "block"
      end

    %{
      base_units: starting_units,
      feature_bonus_units: final_total - starting_units,
      total_units: final_total,
      overage_policy: policy,
      rollover_cap: Enum.max(Enum.map(plan_allowances, & &1.rollover_cap_units), fn -> 0 end),
      primary_plan_id:
        case plan_allowances do
          [first | _] -> first.plan_id
          _ -> nil
        end
    }
  end

  def current_month_bounds(now \\ DateTime.utc_now()), do: default_period_bounds("monthly", now)

  defp increment_topup!(repo, balance_id, units) do
    {1, [updated]} =
      from(b in UsageBalance, where: b.id == ^balance_id, select: b)
      |> repo.update_all(inc: [topup_units: units])

    updated
  end

  defp resolve_member(%Member{id: id}) when not is_nil(id) do
    case Membership.Repo.repo().get(Member, id) do
      nil -> {:error, :member_not_found}
      member -> {:ok, member}
    end
  end

  defp resolve_member(%{member: %Member{} = member}), do: resolve_member(member)
  defp resolve_member(%{member_id: id}) when not is_nil(id), do: resolve_member(%Member{id: id})
  defp resolve_member(_), do: {:error, :invalid_member}

  defp fetch_open_balance(repo, member_id, meter_id) do
    from(b in UsageBalance,
      where: b.member_id == ^member_id and b.meter_id == ^meter_id and b.status == "open",
      order_by: [desc: b.period_start],
      limit: 1
    )
    |> repo.one()
  end

  defp ensure_open_balance!(repo, member, meter, now) do
    case fetch_open_balance(repo, member.id, meter.id) do
      %UsageBalance{} = bal ->
        bal

      nil ->
        {period_start, period_end} = default_period_bounds(meter.reset_period, now)
        quota = quota_resolver().effective_quota_for_member(repo, member, meter.id)

        upsert_balance(repo, %{
          member_id: member.id,
          meter_id: meter.id,
          plan_id: quota.primary_plan_id,
          period_start: period_start,
          period_end: period_end,
          allowance_units: quota.base_units,
          feature_bonus_units: quota.feature_bonus_units,
          rollover_units: 0,
          status: "open"
        })
    end
  end

  defp upsert_balance(repo, attrs) do
    existing =
      from(b in UsageBalance,
        where:
          b.member_id == ^attrs.member_id and b.meter_id == ^attrs.meter_id and
            b.period_start == ^attrs.period_start
      )
      |> repo.one()

    case existing do
      nil ->
        %UsageBalance{} |> UsageBalance.changeset(attrs) |> repo.insert!()

      bal ->
        bal
        |> UsageBalance.changeset(
          Map.take(attrs, [
            :allowance_units,
            :feature_bonus_units,
            :rollover_units,
            :plan_id,
            :period_end
          ])
        )
        |> repo.update!()
    end
  end

  defp apply_aggregation!(repo, %Meter{aggregation_type: "sum"}, balance, quantity, _vk) do
    {1, [updated]} =
      from(b in UsageBalance, where: b.id == ^balance.id, select: b)
      |> repo.update_all(inc: [consumed_units: quantity])

    updated
  end

  defp apply_aggregation!(repo, %Meter{aggregation_type: "count"}, balance, _qty, _vk) do
    {1, [updated]} =
      from(b in UsageBalance, where: b.id == ^balance.id, select: b)
      |> repo.update_all(inc: [consumed_units: 1])

    updated
  end

  defp apply_aggregation!(repo, %Meter{aggregation_type: "max"}, balance, quantity, _vk) do
    if quantity > balance.consumed_units,
      do: balance |> UsageBalance.changeset(%{consumed_units: quantity}) |> repo.update!(),
      else: balance
  end

  defp apply_aggregation!(
         repo,
         %Meter{aggregation_type: "unique_count"},
         balance,
         _qty,
         value_key
       ) do
    distinct_count =
      from(e in UsageEvent,
        where: e.usage_balance_id == ^balance.id and not is_nil(e.value_key),
        select: count(e.value_key, :distinct)
      )
      |> repo.one()

    balance
    |> UsageBalance.changeset(%{consumed_units: distinct_count || if(value_key, do: 1, else: 0)})
    |> repo.update!()
  end

  defp compute_rollover(_repo, _member_id, _meter_id, _period_start, 0), do: 0

  defp compute_rollover(repo, member_id, meter_id, period_start, rollover_cap) do
    prev =
      from(b in UsageBalance,
        where:
          b.member_id == ^member_id and b.meter_id == ^meter_id and b.period_end <= ^period_start,
        order_by: [desc: b.period_end],
        limit: 1
      )
      |> repo.one()

    case prev do
      nil -> 0
      %UsageBalance{} = b -> min(UsageBalance.remaining_units(b), rollover_cap)
    end
  end

  defp default_period_bounds("daily", now) do
    s = %{now | hour: 0, minute: 0, second: 0, microsecond: {0, 6}}
    {s, DateTime.add(s, 86_400, :second)}
  end

  defp default_period_bounds("never", now),
    do: {now, DateTime.add(now, 365 * 100 * 86_400, :second)}

  defp default_period_bounds(_monthly_or_cycle, now) do
    s = %{now | day: 1, hour: 0, minute: 0, second: 0, microsecond: {0, 6}}

    next_month =
      if s.month == 12, do: %{s | year: s.year + 1, month: 1}, else: %{s | month: s.month + 1}

    {s, next_month}
  end

  defp emit_threshold_telemetry(member, meter, balance) do
    total = UsageBalance.total_available(balance)

    if total > 0 do
      pct = div(balance.consumed_units * 100, total)

      if pct >= 80 do
        :telemetry.execute(
          [:ex_membership, :meter, :threshold_crossed],
          %{consumed_units: balance.consumed_units, percent: pct},
          %{member_id: member.id, meter_slug: meter.slug, balance_id: balance.id}
        )
      end
    end
  end
end
