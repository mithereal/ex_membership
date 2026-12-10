defmodule Membership.Metering.Adapter do
  @moduledoc """
  Behaviour allowing a parent application to override metering, quota checks,
  top-ups, or rating logic while falling back to Membership's defaults.
  """
  @callback sync_cycle_balances(
              member :: any(),
              period_start :: DateTime.t(),
              period_end :: DateTime.t()
            ) ::
              {:ok, [any()]} | {:error, any()}
  @callback within_quota?(member :: any(), meter_slug :: atom() | String.t(), units :: integer()) ::
              boolean()
  @callback record_usage(
              member :: any(),
              meter_slug :: atom() | String.t(),
              quantity :: integer(),
              opts :: keyword()
            ) ::
              {:ok, any()} | {:error, any()}
  @callback grant_topup(
              member :: any(),
              meter_slug :: atom() | String.t(),
              units :: integer(),
              opts :: keyword()
            ) ::
              {:ok, any()} | {:error, any()}
  @callback freeze_and_rate(
              member :: any(),
              period_start :: DateTime.t(),
              period_end :: DateTime.t()
            ) ::
              {:ok, [map()]} | {:error, any()}
  @callback mark_billed(
              member :: any(),
              period_start :: DateTime.t(),
              period_end :: DateTime.t(),
              invoice_ref :: String.t()
            ) ::
              :ok | {:error, any()}

  def adapter do
    Application.get_env(:ex_membership, :metering_adapter, Membership.Metering.Default)
  end
end
