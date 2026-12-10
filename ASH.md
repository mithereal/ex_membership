# Using `Membership` with Ash Framework

`Membership` works out of the box with **Ash Framework** (`Ash.Policy.Authorizer`, `Ash.Resource.Change`, and `Ash.Notifier`) with zero extra dependencies.

Because `Membership` resolves `%Membership.Member{}` from any struct holding a `:member` association or `:member_id` foreign key, your Ash `actor` (e.g., `%MyApp.Accounts.User{}`) can be passed directly into all `Membership` policy checks and metering calls.

---

## 1. Link Your Ash Actor Resource to `Membership.Member`

Add a `:member_id` foreign key (or `belongs_to :member, Membership.Member` if exposed as an Ash resource) on your `User` or `Account` resource, and create a `Membership.Member` record when a user registers:

```elixir
defmodule MyApp.Accounts.User do
  use Ash.Resource,
    domain: MyApp.Accounts,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "users"
    repo MyApp.Repo
  end

  attributes do
    uuid_primary_key :id
    attribute :email, :ci_string, allow_nil?: false, public?: true
    attribute :member_id, :uuid, public?: true
  end

  actions do
    defaults [:read]

    create :register do
      accept [:email]

      change before_action(fn changeset, _context ->
        {:ok, member} =
          %Membership.Member{}
          |> Membership.Member.changeset(%{identifier: Ecto.UUID.generate()})
          |> MyApp.Repo.insert()

        Ash.Changeset.force_change_attribute(changeset, :member_id, member.id)
      end)
    end
  end
end
```

---

## 2. Create a Reusable `Ash.Policy.SimpleCheck`

Create a single check module in your application to authorize Ash actions by **plan**, **role**, **feature**, or **metered quota**:

```elixir
defmodule MyApp.Policies.MembershipCheck do
  use Ash.Policy.SimpleCheck

  @impl true
  def describe(opts) do
    "actor satisfies membership condition #{inspect(opts)}"
  end

  @impl true
  def match?(nil, _context, _opts), do: false

  def match?(actor, _context, opts) do
    cond do
      plan = opts[:plan] ->
        Membership.has_plan?(actor, plan)

      role = opts[:role] ->
        Membership.has_role?(actor, role)

      feature = opts[:feature] ->
        Membership.has_feature?(actor, feature)

      meter = opts[:within_quota] ->
        units = resolve_units(opts[:units])
        Membership.within_quota?(actor, meter, units)

      true ->
        false
    end
  end

  defp resolve_units(nil), do: 1
  defp resolve_units(units) when is_integer(units), do: units
end
```

### Use It in Your Resource `policies` Block

```elixir
defmodule MyApp.Posts.Post do
  use Ash.Resource,
    domain: MyApp.Posts,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer]

  # ... attributes & actions ...

  policies do
    # Allow creation if actor is on :enterprise plan OR has remaining :monthly_posts quota
    policy action_type(:create) do
      authorize_if {MyApp.Policies.MembershipCheck, plan: :enterprise}
      authorize_if {MyApp.Policies.MembershipCheck, within_quota: :monthly_posts, units: 1}
    end

    # Gate specific actions by feature flag or role
    policy action(:publish) do
      authorize_if {MyApp.Policies.MembershipCheck, feature: :publish_posts}
    end

    policy action(:destroy) do
      authorize_if {MyApp.Policies.MembershipCheck, role: :admin}
      authorize_if {MyApp.Policies.MembershipCheck, feature: :delete_posts}
    end
  end
end
```

---

## 3. Deduct Metered Usage After Action Success (`Ash.Resource.Change`)

> **Important:** Never call `Membership.record_usage/4` inside `match?/3` of a policy check. Ash evaluates policy checks multiple times per request and during `Ash.can?/3` dry-runs.

Instead, create a reusable `Ash.Resource.Change` module that records usage in an `after_action` hook once the database transaction succeeds, using the record's ID for idempotency:

```elixir
defmodule MyApp.Changes.RecordMeterUsage do
  use Ash.Resource.Change

  @impl true
  def change(changeset, opts, context) do
    meter = Keyword.fetch!(opts, :meter)
    units_arg = Keyword.get(opts, :units_from_argument)
    fixed_units = Keyword.get(opts, :units, 1)

    Ash.Changeset.after_action(changeset, fn cs, record ->
      if actor = context.actor do
        units =
          if units_arg do
            Ash.Changeset.get_argument(cs, units_arg) || fixed_units
          else
            fixed_units
          end

        {:ok, _balance} =
          Membership.record_usage(actor, meter, units,
            idempotency_key: "#{record.__struct__}:#{record.id}:#{cs.action.name}"
          )
      end

      {:ok, record}
    end)
  end
end
```

### Attach It to Any Fixed or Variable-Unit Ash Action

```elixir
actions do
  # Fixed 1-unit deduction
  create :create do
    accept [:title, :body]
    change {MyApp.Changes.RecordMeterUsage, meter: "monthly_posts", units: 1}
  end

  # Variable-unit deduction (e.g., AI tokens or uploaded bytes)
  create :generate_completion do
    argument :token_count, :integer, allow_nil?: false
    change {MyApp.Changes.RecordMeterUsage, meter: "ai_tokens", units_from_argument: :token_count}
  end
end
```

---

## 4. Filtering `read` Queries with `Ash.Policy.FilterCheck`

When authorizing `read` actions (such as `Ash.read/2` or GraphQL/JSON:API list endpoints), use an `Ash.Policy.FilterCheck` to return a query filter expression based on the actor's plans or features—without loading every record into memory first:

```elixir
defmodule MyApp.Policies.MembershipFilterCheck do
  use Ash.Policy.FilterCheck

  @impl true
  def describe(opts), do: "filters records based on membership #{inspect(opts)}"

  @impl true
  def filter(nil, _context, _opts), do: expr(false)

  def filter(actor, _context, opts) do
    cond do
      # Bypass filter if actor holds a privileged plan or feature
      (plan = opts[:bypass_plan]) && Membership.has_plan?(actor, plan) ->
        expr(true)

      (feature = opts[:bypass_feature]) && Membership.has_feature?(actor, feature) ->
        expr(true)

      # Otherwise fall back to a visibility attribute (e.g., public or owned records)
      true ->
        expr(visibility == :public or owner_id == ^actor.id)
    end
  end
end
```

### Use `FilterCheck` in Your Resource `policies` Block

```elixir
policies do
  policy action_type(:read) do
    authorize_if {MyApp.Policies.MembershipFilterCheck,
                  bypass_plan: :enterprise,
                  bypass_feature: :view_all_posts}
  end
end
```


## 5. Performance & Parent-App Overrides

* **Preload `:member` on the Actor:** In your Phoenix authentication plug (`AshAuthentication` or custom plug), preload `:member` onto `conn.assigns.current_user` once per request so `Membership` avoids repeated database lookups during policy evaluation.
* **Custom Metering / Billing Overrides:** Because `Membership.within_quota?/3` and `Membership.record_usage/4` delegate through `Membership.metering()`, any custom `:metering` module configured in your host application (`config :ex_membership, metering: MyApp.Billing.CustomMetering`) automatically handles all Ash policy checks and `RecordMeterUsage` hooks.
