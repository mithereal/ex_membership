defmodule Membership.Registry do
  @moduledoc false

  use GenServer

  @default []

  def start_link(args) do
    {:ok, pid} = GenServer.start_link(__MODULE__, %{table: nil})
    GenServer.call(pid, {:init_table, to_table_atom(args.identifier)})
    {:ok, pid}
  end

  @impl true
  def init(stack), do: {:ok, stack}

  @impl true
  def handle_call({:init_table, identifier}, _from, _state) do
    table =
      case :ets.whereis(identifier) do
        :undefined -> :ets.new(identifier, [:named_table, :set, :public, read_concurrency: true])
        existing -> existing
      end

    {:reply, table, %{table: table}}
  end

  def insert(identifier, name, value) do
    :ets.insert(to_table_atom(identifier), {name, value})
  end

  def add(identifier, name, value) do
    table = to_table_atom(identifier)

    current =
      case lookup(table, name) do
        {:ok, nil} -> @default
        {:ok, list} -> list
      end

    :ets.insert(table, {name, Enum.uniq(current ++ [value])})
  end

  def lookup(identifier, name) do
    case :ets.lookup(to_table_atom(identifier), name) do
      [{^name, value}] -> {:ok, value}
      [] -> {:ok, nil}
    end
  end

  def lookup(name) when is_binary(name) do
    Membership.member_server().show(%{identifier: name})
  end

  def lookup(name) when is_atom(name) do
    :ets.lookup(__MODULE__, name)
  end

  defp to_table_atom(id) when is_atom(id), do: id
  defp to_table_atom(id) when is_binary(id), do: String.to_atom(id)
end
