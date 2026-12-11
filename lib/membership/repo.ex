defmodule Membership.Repo do
  @moduledoc """
  Ecto repository
  """
  defp env(key, default \\ nil) do
    Application.get_env(:ex_membership, key, default)
  end

  def repo() do
    env(:ecto_repo) || Membership.DefaultRepo
  end
end
