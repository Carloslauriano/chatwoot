# Leitura/escrita das configs globais da IA (InstallationConfig). A chave é de
# toda a instalação e nunca é devolvida em claro para o frontend.
module Ai
  class Settings
    KEYS = {
      api_key: 'AI_OPENROUTER_API_KEY',
      base_url: 'AI_OPENROUTER_BASE_URL',
      audio_model: 'AI_AUDIO_MODEL',
      vision_model: 'AI_VISION_MODEL',
      analysis_model: 'AI_ANALYSIS_MODEL',
      forum_enabled: 'AI_FORUM_SEARCH_ENABLED',
      auto_analysis: 'AI_AUTO_ANALYSIS_ENABLED',
      erp_lookup_url: 'AI_ERP_LOOKUP_URL',
      audio_model_auto: 'AI_AUDIO_MODEL_AUTO',
      vision_model_auto: 'AI_VISION_MODEL_AUTO',
      analysis_model_auto: 'AI_ANALYSIS_MODEL_AUTO'
    }.freeze
    SECRETS = %i[api_key].freeze
    DEFAULT_BASE_URL = 'https://openrouter.ai/api/v1'.freeze
    DEFAULT_MODEL = 'google/gemini-2.5-flash'.freeze
    # Cadastro de clientes do servidor RAM (XData), de onde sai a versão do ERP do cliente.
    DEFAULT_ERP_LOOKUP_URL = 'http://ramnuvem.com:7777'.freeze
    DEFAULTS = {
      base_url: DEFAULT_BASE_URL,
      audio_model: DEFAULT_MODEL,
      vision_model: DEFAULT_MODEL,
      analysis_model: DEFAULT_MODEL,
      forum_enabled: 'true',
      auto_analysis: 'true',
      erp_lookup_url: DEFAULT_ERP_LOOKUP_URL,
      audio_model_auto: 'false',
      vision_model_auto: 'false',
      analysis_model_auto: 'false'
    }.freeze
    # Roteador do OpenRouter: escolhe o melhor modelo para cada pedido.
    AUTO_MODEL = 'openrouter/auto'.freeze

    class << self
      KEYS.each_key do |name|
        define_method(name) { GlobalConfigService.load(KEYS[name], DEFAULTS[name]).presence || DEFAULTS[name] }
      end

      def base_url
        raw = GlobalConfigService.load(KEYS[:base_url], DEFAULT_BASE_URL).presence || DEFAULT_BASE_URL
        raw.to_s.chomp('/')
      end

      # Pesquisa paga no fórum ACBr: liga/desliga na tela de configurações.
      def forum_search_enabled?
        %w[true 1].include?(forum_enabled.to_s.downcase)
      end

      # Análise automática (cliente parou de escrever ou atendente respondeu): liga/desliga na tela de configurações.
      def auto_analysis_enabled?
        %w[true 1].include?(auto_analysis.to_s.downcase)
      end

      def erp_lookup_base_url
        erp_lookup_url.to_s.chomp('/')
      end

      def auto_model?(kind)
        %w[true 1].include?(public_send(:"#{kind}_model_auto").to_s.downcase)
      end

      # kind: :audio, :vision ou :analysis. Com o automático ligado o campo de modelo vira só o "base" guardado.
      def effective_model(kind)
        auto_model?(kind) ? AUTO_MODEL : public_send(:"#{kind}_model")
      end

      def configured?
        api_key.present?
      end

      def mask(value)
        return nil if value.blank?

        value = value.to_s
        value.length <= 8 ? '********' : "#{value[0, 4]}…#{value[-4, 4]}"
      end

      def to_h
        {
          configured: configured?,
          api_key_masked: mask(api_key),
          base_url: base_url,
          audio_model: audio_model,
          vision_model: vision_model,
          analysis_model: analysis_model,
          forum_enabled: forum_search_enabled?,
          auto_analysis: auto_analysis_enabled?,
          erp_lookup_url: erp_lookup_base_url,
          audio_model_auto: auto_model?(:audio),
          vision_model_auto: auto_model?(:vision),
          analysis_model_auto: auto_model?(:analysis),
          auto_model: AUTO_MODEL,
          defaults: DEFAULTS
        }
      end

      # Segredos em branco/mascarados são ignorados para não apagar o valor salvo.
      def update!(attrs)
        attrs.each do |name, value|
          name = name.to_sym
          next unless KEYS.key?(name)

          value = value.to_s.strip
          next if SECRETS.include?(name) && (value.blank? || value.include?('…'))

          config = InstallationConfig.find_or_initialize_by(name: KEYS[name])
          config.value = value
          config.locked = false
          config.save!
        end
        GlobalConfig.clear_cache
      end
    end
  end
end
