defmodule Membership.Phoenix.Components do
  use Phoenix.Component

  slot(:inner_block, required: true)

  def plans(assigns) do
    ~H"""
    <section class="plans">
      <div class="flex flex-wrap items-center justify-center max-w-4xl mx-auto gap-4 sm:gap-0">
        <div class="h-screen w-screen p-10">
          {render_slot(@inner_block)}
        </div>
      </div>
    </section>
    """
  end

  attr(:price, :float, required: true, doc: "price")
  attr(:name, :string, required: true, doc: "name")
  attr(:url, :string, required: true, doc: "url")
  slot(:inner_block, required: false)

  def plan(assigns) do
    ~H"""
    <div class="w-full p-6 rounded-lg shadow-xl sm:w-1/2 bg-gradient-to-br sm:p-8">
      <div class="flex flex-col items-start justify-between gap-4 mb-6 lg:flex-row">
        <div>
          <h3 class="text-2xl font-semibold jakarta sm:text-4xl">{@name}</h3>
        </div>
      </div>
      <div class="mb-4 space-x-2">
        <span class="text-4xl font-bold">{@price}</span>
      </div>
      <ul class="mb-6 space-y-2 text-indigo-100">
        {render_slot(@inner_block)}
      </ul>
      <a
        href={@url}
        class="block px-8 py-3 text-sm font-semibold text-center transition duration-100 bg-black rounded-lg outline-none bg-opacity-20 hover:bg-opacity-30 md:text-base"
      >
        Get Started for Free
      </a>
    </div>
    """
  end

  attr(:price, :float, required: true, doc: "price")
  attr(:name, :string, required: true, doc: "name")
  attr(:url, :string, required: true, doc: "url")
  slot(:inner_block, required: false)

  def highlighted_plan(assigns) do
    ~H"""
    <div class="w-full p-6 rounded-lg shadow-xl sm:w-1/2 bg-gradient-to-br from-blue-600 to-purple-600 sm:p-8">
      <div class="flex flex-col items-start justify-between gap-4 mb-6 lg:flex-row">
        <div>
          <h3 class="text-2xl font-semibold text-amber-300 jakarta sm:text-4xl">{@name}</h3>
        </div>
      </div>
      <div class="mb-4 space-x-2">
        <span class="text-4xl font-bold">{@price}</span>
      </div>
      <ul class="mb-6 space-y-2 text-indigo-100">
        {render_slot(@inner_block)}
      </ul>
      <a
        href={@url}
        class="block px-8 py-3 text-sm font-semibold text-center text-white transition duration-100 bg-white rounded-lg outline-none bg-opacity-20 hover:bg-opacity-30 md:text-base"
      >
        Get Started for Free
      </a>
    </div>
    """
  end

  attr(:name, :string, required: true, doc: "feature name")

  def feature(assigns) do
    ~H"""
    <li class="flex items-center gap-1.5">
      <svg xmlns="http://w3.org" class="flex-shrink-0 w-5 h-5" viewBox="0 0 20 20" fill="blue">
        <path
          fill-rule="evenodd"
          d="M10 18a8 8 0 100-16 8 8 0 000 16zm3.707-9.293a1 1 0 00-1.414-1.414L9 10.586 7.707 9.293a1 1 0 00-1.414 1.414l2 2a1 1 0 001.414 0l4-4z"
          clip-rule="evenodd"
        >
        </path>
      </svg>
      <span class="text-amber-950">{@name}</span>
    </li>
    """
  end

  attr(:name, :string, required: true, doc: "feature name")

  def highlighted_feature(assigns) do
    ~H"""
    <li class="flex items-center gap-1.5">
      <svg xmlns="http://w3.org" class="flex-shrink-0 w-5 h-5" viewBox="0 0 20 20" fill="currentColor">
        <path
          fill-rule="evenodd"
          d="M10 18a8 8 0 100-16 8 8 0 000 16zm3.707-9.293a1 1 0 00-1.414-1.414L9 10.586 7.707 9.293a1 1 0 00-1.414 1.414l2 2a1 1 0 001.414 0l4-4z"
          clip-rule="evenodd"
        >
        </path>
      </svg>
      <span>{@name}</span>
    </li>
    """
  end
  attr(:balance, :map, required: true, doc: "Summary map or Membership.UsageBalance struct")

  def quota_bar(assigns) do
    bal = assigns.balance
    allowance = Map.get(bal, :allowance_units, 0)
    bonus = Map.get(bal, :feature_bonus_units, 0)
    topup = Map.get(bal, :topup_units, 0)
    rollover = Map.get(bal, :rollover_units, 0)
    consumed = Map.get(bal, :consumed_units, 0)
    total = max(allowance + bonus + topup + rollover, 0)
    overage = max(consumed - total, 0)
    pct = if total > 0, do: min(round(consumed * 100 / total), 100), else: 100

    bar_color =
      cond do
        overage > 0 -> "bg-red-600"
        pct >= 80 -> "bg-amber-500"
        true -> "bg-blue-600"
      end

    assigns =
      assigns
      |> assign(:total, total)
      |> assign(:consumed, consumed)
      |> assign(:overage, overage)
      |> assign(:pct, pct)
      |> assign(:bar_color, bar_color)
      |> assign(:topup, topup)
      |> assign(:rollover, rollover)
      |> assign(:bonus, bonus)
      |> assign(:meter_name, Map.get(bal, :meter_name, "Usage"))
      |> assign(:unit_label, Map.get(bal, :unit_label, "units"))

    ~H"""
    <div class="p-4 border rounded-lg shadow-sm bg-white space-y-2">
      <div class="flex items-center justify-between text-sm font-medium">
        <span>{@meter_name}</span>
        <span>{@consumed} / {@total} {@unit_label}</span>
      </div>

      <div class="w-full h-2.5 bg-gray-200 rounded-full overflow-hidden">
        <div class={"h-2.5 rounded-full transition-all #{@bar_color}"} style={"width: #{@pct}%"}></div>
      </div>

      <div class="flex flex-wrap gap-2 text-xs text-gray-600">
        <span :if={@bonus > 0} class="px-2 py-0.5 rounded bg-purple-100 text-purple-800">
          +{@bonus} feature bonus
        </span>
        <span :if={@topup > 0} class="px-2 py-0.5 rounded bg-emerald-100 text-emerald-800">
          +{@topup} top-up
        </span>
        <span :if={@rollover > 0} class="px-2 py-0.5 rounded bg-sky-100 text-sky-800">
          +{@rollover} rollover
        </span>
        <span :if={@overage > 0} class="px-2 py-0.5 rounded bg-red-100 text-red-800 font-semibold">
          {@overage} overage {@unit_label}
        </span>
      </div>
    </div>
    """
  end

  attr(:balances, :list, required: true, doc: "List of summary items from Membership.Metering.summary/1")
  attr(:title, :string, default: "Usage & Quotas")

  def usage_summary(assigns) do
    ~H"""
    <section class="space-y-4">
      <h3 class="text-lg font-semibold">{@title}</h3>
      <p :if={@balances == []} class="text-sm text-gray-500">No active metered balances.</p>
      <div class="grid gap-4 sm:grid-cols-2">
        <.quota_bar :for={bal <- @balances} balance={bal} />
      </div>
    </section>
    """
  end
end
