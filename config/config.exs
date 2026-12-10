# This file is responsible for configuring your application
# and its dependencies with the aid of the Mix.Config module.
import Config

config :ex_membership,
  ecto_repo: nil,
  primary_key_type: :uuid
  # 1. Override only how PlanAllowances + FeatureLimits calculate effective quota:
  # quota_resolver: MyApp.Billing.CustomQuotaResolver,

  # 2. Or override/wrap the entire metering engine (e.g., to dual-write to Bling/Stripe):
  # metering: MyApp.Billing.CustomMetering,

 # 3. Or override/wrap period-end rating (e.g., custom currency or tax rounding):
 # rating: MyApp.Billing.CustomRating
 # member_server: MyApp.Membership.MemberServer,
 # permission_server: MyApp.Membership.PermissionServer,
 # plan_server: MyApp.Membership.PlanServer,
 # memberships_supervisor: MyApp.Membership.MembershipsSupervisor,
 # permissions_supervisor: MyApp.Membership.PermissionsSupervisor

if File.exists?(Path.join(Path.dirname(__ENV__.file), "#{Mix.env()}.exs")) do
  import_config "#{Mix.env()}.exs"
end
