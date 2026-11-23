module Ai
  class UsageRecorder
    def self.record(account:, feature:, result: nil, user: nil, conversation: nil, attachment: nil, cache_hit: false, error: nil,
                   query: nil, results_count: nil, duration_ms: nil, model: nil)
      AiUsageLog.create!(
        account: account, user_id: user&.id, conversation_id: conversation&.id, attachment_id: attachment&.id,
        feature: feature, model: model.presence || result&.model,
        prompt_tokens: cache_hit ? 0 : result&.prompt_tokens.to_i,
        completion_tokens: cache_hit ? 0 : result&.completion_tokens.to_i,
        total_tokens: cache_hit ? 0 : result&.total_tokens.to_i,
        cost_usd: cache_hit ? 0 : result&.cost_usd.to_d,
        cache_hit: cache_hit, status: error ? 'error' : 'ok', error: error&.to_s&.truncate(500),
        query: query&.to_s&.truncate(300), results_count: results_count, duration_ms: duration_ms,
        created_at: Time.current
      )
    rescue StandardError => e
      # Falha de log nunca deve derrubar a análise.
      Rails.logger.warn "[Ai::UsageRecorder] #{e.class}: #{e.message}"
    end
  end
end
