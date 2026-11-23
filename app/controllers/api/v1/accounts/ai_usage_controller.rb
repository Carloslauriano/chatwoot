# Painel de consumo/gasto da IA (somente administrador).
class Api::V1::Accounts::AiUsageController < Api::V1::Accounts::BaseController
  before_action :check_authorization

  def index
    from = parse_date(params[:since], 30.days.ago.to_date)
    to = parse_date(params[:until], Time.zone.today)
    scope = Current.account.ai_usage_logs.between(from, to)

    render json: {
      since: from, until: to,
      totals: totals(scope),
      by_day: grouped(scope, 'DATE(created_at)'),
      by_model: grouped(scope, 'model'),
      by_feature: grouped(scope, 'feature'),
      by_user: by_user(scope),
      recent: recent(scope)
    }
  end

  private

  def totals(scope)
    calls = scope.count
    hits = scope.where(cache_hit: true).count
    { cost_usd: scope.sum(:cost_usd).to_f, tokens: scope.sum(:total_tokens), calls: calls, cache_hits: hits,
      errors: scope.where(status: 'error').count, cache_rate: calls.zero? ? 0 : (hits * 100.0 / calls).round(1) }
  end

  def grouped(scope, expression)
    rows = scope.group(Arel.sql(expression)).order(Arel.sql(expression))
                .pluck(Arel.sql(expression), Arel.sql('COUNT(*)'), Arel.sql('SUM(cost_usd)'), Arel.sql('SUM(total_tokens)'))
    rows.to_h { |key, calls, cost, tokens| [key.to_s, { calls: calls, cost_usd: cost.to_f, tokens: tokens.to_i }] }
  end

  def by_user(scope)
    rows = scope.where.not(user_id: nil).group(:user_id).pluck(:user_id, Arel.sql('COUNT(*)'), Arel.sql('SUM(cost_usd)'), Arel.sql('SUM(total_tokens)'))
    names = Current.account.users.where(id: rows.map(&:first)).pluck(:id, :name).to_h
    rows.map { |id, calls, cost, tokens| { user_id: id, name: names[id], calls: calls, cost_usd: cost.to_f, tokens: tokens.to_i } }
  end

  # Padrão 20; o seletor da tela pode pedir até 200.
  def recent_limit
    params[:recent_limit].to_i.clamp(20, 200)
  end

  # Log das últimas pesquisas (fórum) e chamadas aos MCPs, para acompanhar o uso.
  def recent(scope)
    rows = scope.where(feature: %w[search mcp solop]).order(created_at: :desc).limit(recent_limit)
    names = Current.account.users.where(id: rows.map(&:user_id).compact).pluck(:id, :name).to_h
    rows.map do |r|
      { at: r.created_at, feature: r.feature, query: r.query, results: r.results_count, duration_ms: r.duration_ms,
        cost_usd: r.cost_usd.to_f, status: r.status, error: r.error, user: names[r.user_id], conversation_id: r.conversation_id }
    end
  end

  def parse_date(value, default)
    Date.parse(value.to_s)
  rescue ArgumentError
    default
  end

  def check_authorization(_model = nil)
    authorize :ai_setting, :usage?
  end
end
