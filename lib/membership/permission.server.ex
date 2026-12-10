defmodule Membership.Permission.Server do
  use GenServer

  @moduledoc """
  GenServer managing per-module ETS permission tables.
  """

  @registry_name :module_permissions
  @default []

  def child_spec(data) do
    %{
      id: __MODULE__,
      start: {__MODULE__, :start_link, [data]},
      type: :worker
    }
  end

  @impl true
  def init(init_arg) when is_binary(init_arg) do
    init(String.to_atom(init_arg))
  end

  @impl true
  def init(init_arg) when is_atom(init_arg) do
    table =
      case :ets.whereis(init_arg) do
        :undefined ->
          :ets.new(init_arg, [
            :set,
            :named_table,
            :public,
            read_concurrency: true,
            write_concurrency: false
          ])

        ref ->
          ref
      end

    {:ok, %{ref: table}}
  end

  def start_link(data) do
    GenServer.start_link(__MODULE__, data, name: via_tuple(data))
  end

  def via_tuple(id, registry \\ @registry_name) do
    {:via, Registry, {registry, id}}
  end

  def insert(module, name, value) do
    GenServer.cast(via_tuple(module), {:insert, {name, value}})
  end

  def add(module, name, value) do
    GenServer.cast(via_tuple(module), {:add, {name, value}})
  end

  @impl true
  def handle_cast({:insert, value}, state) do
    :ets.insert(state.ref, value)
    {:noreply, state}
  end

  @impl true
  def handle_cast({:add, {name, value}}, state) do
    current =
      case lookup(name, state.ref) do
        {:ok, nil} -> @default
        {:ok, val} -> val
      end

    :ets.insert(state.ref, {name, Enum.uniq(current ++ [value])})
    {:noreply, state}
  end

  def lookup(name, ref \\ __MODULE__) do
    case :ets.lookup(ref, name) do
      [{^name, value}] -> {:ok, value}
      [] -> {:ok, nil}
    end
  end
end
