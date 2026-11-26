# Painel de consumo/gasto da IA (somente administrador).
class Api::V1::Accounts::AiUsageController < Api::V1::Accounts::BaseController
  before_action :check_authorization

  # Conversa "com IA" = tem ao menos um registro em ai_usage_logs (qualquer recurso, qualquer data).
  WITH_AI_SQL = 'EXISTS (SELECT 1 FROM ai_usage_logs WHERE ai_usage_logs.conversation_id = conversations.id)'.freeze

  def index
    from, to = period
    scope = Current.account.ai_usage_logs.between(from, to)

    render json: {
      since: from, until: to,
      totals: totals(scope),
      feedback: feedback_summary(scope, from, to),
      by_day: grouped(scope, 'DATE(created_at)'),
      by_model: grouped(scope, 'model'),
      by_feature: grouped(scope, 'feature'),
      by_user: by_user(scope),
      recent: recent(scope)
    }
  end

  # Relatório de adoção: % das conversas criadas no período que usaram IA e % de votos úteis, no total, por dia e por time.
  def report
    from, to = period
    conversations = Current.account.conversations.where(created_at: from.beginning_of_day..to.end_of_day)
    votes = Current.account.ai_feedbacks.joins(:conversation).where(conversation_id: conversations.select(:id))

    render json: {
      since: from, until: to,
      totals: report_totals(conversations, votes),
      by_day: report_by_day(conversations),
      by_team: report_by_team(conversations, votes)
    }
  end

  private

  def period
    [parse_date(params[:since], 30.days.ago.to_date), parse_date(params[:until], Time.zone.today)]
  end

  def pct(part, total)
    total.to_i.zero? ? 0 : (part * 100.0 / total).round(1)
  end

  # Bloco da aba Uso: quantas conversas analisadas receberam voto e quantos votos foram úteis.
  def feedback_summary(scope, from, to)
    analyzed_ids = scope.where.not(conversation_id: nil).select(:conversation_id)
    analyzed = scope.where.not(conversation_id: nil).distinct.count(:conversation_id)
    voted = Current.account.ai_feedbacks.where(conversation_id: analyzed_ids).distinct.count(:conversation_id)
    period_votes = Current.account.ai_feedbacks.between(from, to)
    votes = period_votes.count
    helpful = period_votes.where(helpful: true).count

    { analyzed: analyzed, voted: voted, pct_voted: pct(voted, analyzed),
      votes: votes, helpful: helpful, not_helpful: votes - helpful, pct_helpful: pct(helpful, votes) }
  end

  def report_totals(conversations, votes)
    total = conversations.count
    with_ai = conversations.where(Arel.sql(WITH_AI_SQL)).count
    vote_count = votes.count
    helpful = votes.where(helpful: true).count

    { conversations: total, with_ai: with_ai, pct_ai: pct(with_ai, total),
      votes: vote_count, helpful: helpful, pct_helpful: pct(helpful, vote_count) }
  end

  def report_by_day(conversations)
    day = 'DATE(conversations.created_at)'
    conversations.group(Arel.sql(day)).order(Arel.sql(day))
                 .pluck(Arel.sql(day), Arel.sql('COUNT(*)'), Arel.sql("COUNT(*) FILTER (WHERE #{WITH_AI_SQL})"))
                 .map { |date, total, with_ai| { date: date.to_s, conversations: total, with_ai: with_ai } }
  end

  def votes_by_team(votes)
    votes.group('conversations.team_id')
         .pluck(Arel.sql('conversations.team_id'), Arel.sql('COUNT(*)'), Arel.sql('COUNT(*) FILTER (WHERE ai_feedbacks.helpful)'))
         .to_h { |team_id, count, helpful| [team_id, [count, helpful]] }
  end

  # team_id nil = conversas sem time (o frontend mostra "Sem time").
  def report_by_team(conversations, votes)
    usage = conversations.group(:team_id).pluck(:team_id, Arel.sql('COUNT(*)'), Arel.sql("COUNT(*) FILTER (WHERE #{WITH_AI_SQL})"))
    vote_rows = votes_by_team(votes)
    names = Current.account.teams.where(id: usage.map(&:first).compact).pluck(:id, :name).to_h

    usage.map do |team_id, total, with_ai|
      vote_count, helpful = vote_rows.fetch(team_id, [0, 0])
      { team_id: team_id, name: names[team_id], conversations: total, with_ai: with_ai, pct_ai: pct(with_ai, total),
        votes: vote_count, helpful: helpful, pct_helpful: pct(helpful, vote_count) }
    end.sort_by { |row| -row[:conversations] }
  end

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
