defmodule Membership.Member.Server do
  use GenServer

  @moduledoc """
  GenServer storing active member state and runtime calculated permission rules.
  """

  @registry_name :active_memberships

  defstruct identifier: nil, features: []

  def child_spec(data) do
    %{
      id: __MODULE__,
      start: {__MODULE__, :start_link, [data]},
      type: :worker
    }
  end

  @impl true
  def init(init_arg) do
    {:ok, agent} = Agent.start_link(fn -> [] end)
    init_arg = Map.put(init_arg, :ref, agent)
    {:ok, init_arg}
  end

  def add_to_calculated_registry(member, data) do
    GenServer.call(via_tuple(member.identifier), {:add_to_calculated_registry, data})
  end

  def fetch_from_calculated_registry(member) do
    GenServer.call(via_tuple(member.identifier), :fetch_from_calculated_registry)
  end

  def fetch_from_calculated_registry(member, key) do
    GenServer.call(via_tuple(member.identifier), {:fetch_from_calculated_registry, key})
  end

  def start_link(data) do
    GenServer.start_link(__MODULE__, data, name: via_tuple(data.identifier))
  end

  def show(params) do
    GenServer.call(via_tuple(params.identifier), :show)
  end

  def shutdown(data) do
    GenServer.call(via_tuple(data.identifier), :shutdown)
  end

  @impl true
  def handle_call(:show, _from, state) do
    {:reply, {:ok, state}, state}
  end

  @impl true
  def handle_call(:shutdown, _from, state) do
    {:stop, :normal, :ok, state}
  end

  @impl true
  def handle_call({:add_to_calculated_registry, {key, val}}, _from, state) do
    Agent.update(state.ref, fn current ->
      Keyword.put(current, key, val)
    end)

    {:reply, {:ok, state}, state}
  end

  @impl true
  def handle_call({:fetch_from_calculated_registry, key}, _from, state) do
    reply =
      Agent.get(state.ref, fn entries ->
        Enum.find(entries, fn {x, _} -> x == key end)
      end) || []

    {:reply, reply, state}
  end

  @impl true
  def handle_call(:fetch_from_calculated_registry, _from, state) do
    {:reply, Agent.get(state.ref, & &1), state}
  end

  @impl true
  def handle_call(_msg, _from, state) do
    {:reply, state, state}
  end

  @impl true
  def handle_cast(:shutdown, state) do
    {:stop, :normal, state}
  end

  @impl true
  def handle_cast({:update, data}, state) do
    {:noreply, Map.put(data, :ref, state.ref)}
  end

  @impl true
  def handle_info(_msg, state), do: {:noreply, state}

  def via_tuple(id, registry \\ @registry_name) do
    {:via, Registry, {registry, id}}
  end
end
