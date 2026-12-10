defmodule Membership.Permissions.Supervisor do
  use DynamicSupervisor

  @moduledoc """
  DynamicSupervisor managing per-module ETS permission workers (delegates to `Membership.permission_server()`).
  """

  @name :module_permissions_supervisor
  @registry_name :module_permissions

  def child_spec(opts \\ []) do
    %{
      id: __MODULE__,
      start: {__MODULE__, :start_link, [opts]},
      type: :supervisor
    }
  end

  def start_link(init_arg \\ []) do
    DynamicSupervisor.start_link(__MODULE__, init_arg, name: @name)
  end

  @impl true
  def init(_) do
    DynamicSupervisor.init(strategy: :one_for_one)
  end

  def start(data) do
    server = Membership.permission_server()
    DynamicSupervisor.start_child(@name, {server, data})
  end

  def stop(id, registry_name \\ @registry_name) do
    case Registry.lookup(registry_name, id) do
      [] ->
        :ok

      [{pid, _}] ->
        DynamicSupervisor.terminate_child(@name, pid)
        :ok
    end
  end

  def update_children do
    list()
    |> Enum.each(fn id ->
      Membership.permission_server().via_tuple(id)
      |> GenServer.cast(:update)
    end)
  end

  def whereis(id, registry_name \\ @registry_name) do
    case Registry.lookup(registry_name, id) do
      [{pid, _}] -> pid
      [] -> nil
    end
  end

  def find_or_create(id) do
    if process_exists?(id), do: {:ok, id}, else: start(id)
  end

  def exists?(id, registry_name \\ @registry_name), do: whereis(id, registry_name) != nil
  def process_exists?(hash, registry_name \\ @registry_name), do: exists?(hash, registry_name)

  def list(registry_name \\ @registry_name) do
    DynamicSupervisor.which_children(@name)
    |> Enum.map(fn {_, pid, _, _} ->
      Registry.keys(registry_name, pid) |> List.first()
    end)
    |> Enum.reject(&is_nil/1)
    |> Enum.sort()
  end
end
