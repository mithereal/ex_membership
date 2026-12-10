defmodule Membership.Application do
  @moduledoc false
  use Application

  alias Membership.TestRepo

  @impl true
  def start(_type, args \\ []) do
    env =
      if Mix.env() == :test do
        [{TestRepo, args}]
      else
        []
      end

    children =
      [
        {Membership.plan_server(), []},
        {Membership.role_server(), []},
        {Registry, keys: :unique, name: :active_memberships},
        {Registry, keys: :unique, name: :module_permissions},
        {Membership.memberships_supervisor(), []},
        {Membership.permissions_supervisor(), []}
      ] ++ env

    opts = [strategy: :one_for_one, name: Membership.Supervisor]
    Supervisor.start_link(children, opts)
  end

  @version Mix.Project.config()[:version]
  def version, do: @version
end
