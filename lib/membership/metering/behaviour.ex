defmodule Membership.Metering.Behaviour do
  @moduledoc """
  Behaviour contracts allowing host applications to override or wrap
  ex_membership's metering engine, quota resolution, or rating logic.
  """

  @callback sync_cycle_balances(
              member_or_actor :: any(),
              period_start :: DateTime.t(),
              period_end :: DateTime.t()
            ) ::
              {:ok, [Membership.UsageBalance.t()]} | {:error, any()}

  @callback within_quota?(
              member_or_actor :: any(),
              meter_slug :: atom() | String.t(),
              units :: pos_integer()
            ) ::
              boolean()

  @callback record_usage(
              member_or_actor :: any(),
              meter_slug :: atom() | String.t(),
              quantity :: integer(),
              opts :: keyword()
            ) :: {:ok, Membership.UsageBalance.t()} | {:error, any()}

  @callback grant_topup(
              member_or_actor :: any(),
              meter_slug :: atom() | String.t(),
              units :: pos_integer(),
              opts :: keyword()
            ) :: {:ok, Membership.UsageBalance.t()} | {:error, any()}

  @callback summary(member_or_actor :: any()) ::
              {:ok, [map()]} | {:error, any()}
end

defmodule Membership.Metering.QuotaResolverBehaviour do
  @moduledoc """
  Allows a host application to customize how PlanAllowances and FeatureLimits
  combine into an effective quota for a member.
  """

  @callback effective_quota_for_member(
              repo :: module(),
              member :: Membership.Member.t(),
              meter_id :: any()
            ) :: %{
              required(:base_units) => integer(),
              required(:feature_bonus_units) => integer(),
              required(:total_units) => integer(),
              required(:overage_policy) => String.t(),
              required(:rollover_cap) => integer(),
              required(:primary_plan_id) => any()
            }
end

defmodule Membership.Rating.Behaviour do
  @moduledoc """
  Allows a host application to override or wrap period-end balance freezing
  and overage line-item rating.
  """

  @callback freeze_and_rate(
              member_or_actor :: any(),
              period_start :: DateTime.t(),
              period_end :: DateTime.t()
            ) :: {:ok, [map()]} | {:error, any()}

  @callback mark_billed(
              member_or_actor :: any(),
              period_start :: DateTime.t(),
              period_end :: DateTime.t(),
              invoice_ref :: String.t()
            ) :: :ok | {:error, any()}
end
