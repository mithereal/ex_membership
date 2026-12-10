defmodule Membership.Rating do
  @moduledoc """
  Default rating engine: freezes open usage balances prior to renewal and
  calculates flat or graduated/volume-tiered overage line items.
  """
  @behaviour Membership.Rating.Behaviour

  import Ecto.Query
  alias Membership.{FeatureLimit, Member, PlanAllowance, UsageBalance}

  @impl Membership.Rating.Behaviour
  def freeze_and_rate(member_or_actor, period_start, period_end) do
    repo = Membership.Repo.repo()

    with {:ok, member} <- resolve_member(member_or_actor) do
      repo.transaction(fn ->
        now = DateTime.utc_now()

        from(b in UsageBalance,
          where:
            b.member_id == ^member.id and b.status == "open" and
              b.period_start >= ^period_start and b.period_end <= ^period_end
        )
        |> repo.update_all(set: [status: "frozen", frozen_at: now])

        balances =
          from(b in UsageBalance,
            where:
              b.member_id == ^member.id and b.status == "frozen" and
                b.period_start >= ^period_start and b.period_end <= ^period_end,
            preload: [:meter]
          )
          |> repo.all()

        Enum.flat_map(balances, &rate_balance(repo, member, &1))
      end)
    end
  end

  @impl Membership.Rating.Behaviour
  def mark_billed(member_or_actor, period_start, period_end, invoice_ref) do
    repo = Membership.Repo.repo()

    with {:ok, member} <- resolve_member(member_or_actor) do
      from(b in UsageBalance,
        where:
          b.member_id == ^member.id and b.status == "frozen" and
            b.period_start >= ^period_start and b.period_end <= ^period_end
      )
      |> repo.update_all(
        set: [status: "billed", billed_at: DateTime.utc_now(), external_invoice_ref: to_string(invoice_ref)]
      )

      :ok
    end
  end

  defp rate_balance(repo, member, %UsageBalance{} = bal) do
    overage = UsageBalance.overage_units(bal)

    if overage <= 0 do
      []
    else
      case resolve_pricing(repo, member, bal) do
        %{overage_policy: "charge_overage", overage_tiers: [_ | _] = tiers} ->
          bal |> UsageBalance.changeset(%{billed_overage_units: overage}) |> repo.update!()
          rate_graduated_tiers(bal, overage, tiers)

        %{overage_policy: "charge_overage", overage_unit_price_cents: unit_cents, overage_batch_size: batch}
        when unit_cents > 0 ->
          batches = div(overage + batch - 1, batch)
          bal |> UsageBalance.changeset(%{billed_overage_units: overage}) |> repo.update!()

          [
            %{
              balance_id: bal.id,
              meter_slug: bal.meter.slug,
              description: "#{bal.meter.name} overage (#{overage} #{bal.meter.unit_label})",
              overage_units: overage,
              billable_batches: batches,
              unit_amount_cents: unit_cents,
              total_cents: batches * unit_cents
            }
          ]

        _ ->
          []
      end
    end
  end

  defp rate_graduated_tiers(bal, total_overage, tiers) do
    {items, _remaining, _prev_cap} =
      Enum.reduce(tiers, {[], total_overage, 0}, fn tier, {acc, rem, prev_cap} ->
        if rem <= 0 do
          {acc, 0, prev_cap}
        else
          up_to = Map.get(tier, "up_to")
          unit_cents = Map.fetch!(tier, "unit_price_cents")
          batch = Map.get(tier, "batch_size", 1)

          tier_capacity = if is_nil(up_to), do: rem, else: max(up_to - prev_cap, 0)
          units_in_tier = min(rem, tier_capacity)

          if units_in_tier > 0 and unit_cents > 0 do
            batches = div(units_in_tier + batch - 1, batch)

            item = %{
              balance_id: bal.id,
              meter_slug: bal.meter.slug,
              description: "#{bal.meter.name} overage tier (#{units_in_tier} #{bal.meter.unit_label})",
              overage_units: units_in_tier,
              billable_batches: batches,
              unit_amount_cents: unit_cents,
              total_cents: batches * unit_cents
            }

            {[item | acc], rem - units_in_tier, up_to || prev_cap}
          else
            {acc, rem - units_in_tier, up_to || prev_cap}
          end
        end
      end)

    Enum.reverse(items)
  end

  defp resolve_pricing(repo, member, bal) do
    feature_rate =
      FeatureLimit.for_feature_identifiers(member.features || [])
      |> Enum.find(fn fl ->
        fl.meter_id == bal.meter_id and fl.overage_policy == "charge_overage" and
          (fl.overage_tiers != [] or fl.overage_unit_price_cents > 0)
      end)

    feature_rate ||
      from(pa in PlanAllowance, where: pa.plan_id == ^bal.plan_id and pa.meter_id == ^bal.meter_id, limit: 1)
      |> repo.one()
  end

  defp resolve_member(%Member{id: id}) when not is_nil(id) do
    case Membership.Repo.repo().get(Member, id) do
      nil -> {:error, :member_not_found}
      m -> {:ok, m}
    end
  end

  defp resolve_member(%{member: %Member{} = m}), do: resolve_member(m)
  defp resolve_member(%{member_id: id}) when not is_nil(id), do: resolve_member(%Member{id: id})
  defp resolve_member(_), do: {:error, :invalid_member}
end
