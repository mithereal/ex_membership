defmodule Membership.Application do
  @moduledoc false
  use Application

  @impl true
  def start(_type, args \\ []) do
    repo_child =
      case Membership.Repo.repo() do
        repo when repo in [Membership.DefaultRepo, Membership.TestRepo] ->
          [{repo, args}]

        _external_repo ->
          []
      end

    children =
      repo_child ++
        [
          {Membership.plan_server(), []},
          {Membership.role_server(), []},
          {Registry, keys: :unique, name: :active_memberships},
          {Registry, keys: :unique, name: :module_permissions},
          {Membership.memberships_supervisor(), []},
          {Membership.permissions_supervisor(), []}
        ]

    opts = [strategy: :one_for_one, name: Membership.Supervisor]
    Supervisor.start_link(children, opts)
  end

  @version Mix.Project.config()[:version]
  def version, do: @version
end
