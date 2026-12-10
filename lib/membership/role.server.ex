defmodule Membership.Role.Server do
  use GenServer

  @update_check_time 50_000
  @name :membership_roles

  require Logger

  def child_spec(data) do
    %{
      id: __MODULE__,
      start: {__MODULE__, :start_link, [data]},
      type: :worker
    }
  end

  @impl true
  def init(_init_arg) do
    ref =
      case :ets.whereis(@name) do
        :undefined ->
          :ets.new(@name, [
            :set,
            :named_table,
            :public,
            read_concurrency: true,
            write_concurrency: false
          ])

        existing ->
          existing
      end

    {:ok, %{ref: ref}, {:continue, :start_task}}
  end

  def start_link(data) do
    GenServer.start_link(__MODULE__, data, name: @name)
  end

  def reload do
    GenServer.cast(@name, :load)
  end

  @impl true
  def handle_cast(:load, state) do
    :ets.insert(@name, Membership.Role.all())
    {:noreply, state}
  end

  @impl true
  def handle_info(:check_update, state) do
    Logger.debug("Reloading Roles.")
    :ets.insert(@name, Membership.Role.all())
    Process.send_after(self(), :check_update, @update_check_time)
    {:noreply, state}
  end

  @impl true
  def handle_continue(:start_task, state) do
    :ets.insert(@name, Membership.Role.all())
    Process.send_after(self(), :check_update, @update_check_time)
    {:noreply, state}
  end
end
