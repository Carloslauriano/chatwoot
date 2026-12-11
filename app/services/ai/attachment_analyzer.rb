# Ouve áudios e lê imagens de uma conversa via OpenRouter.
# O resultado fica em attachment.meta['ai_analysis'] e anexos já analisados
# NUNCA são enviados de novo (não gasta crédito).
module Ai
  class AttachmentAnalyzer
    MAX_BYTES = 20.megabytes
    AUDIO_FORMATS = { 'oga' => 'ogg', 'opus' => 'ogg', 'mpeg' => 'mp3', 'mpga' => 'mp3', 'weba' => 'webm' }.freeze

    AUDIO_PROMPT = <<~PROMPT.freeze
      Você ouve um áudio enviado por um cliente a um suporte técnico de ERP (Sistema RAM). Transcreva em português.
      Responda SOMENTE um JSON: {"text": "...transcrição...", "quality": "good|poor|unintelligible", "issue": "motivo se a qualidade não for good"}.
      Use "poor" se houver ruído/cortes que prejudiquem trechos e "unintelligible" se não for possível entender.
    PROMPT
    IMAGE_PROMPT = <<~PROMPT.freeze
      Você analisa uma imagem enviada por um cliente a um suporte técnico de ERP (Sistema RAM).
      Transcreva textos visíveis (mensagens de erro, códigos de rejeição, telas) e descreva o problema mostrado.
      Nunca transcreva ID, senha ou código de acesso remoto (AnyDesk, TeamViewer, RustDesk, Supremo etc.) nem outras
      senhas: escreva "[credencial de acesso remoto omitida]" no lugar.
      Responda SOMENTE um JSON: {"text": "...descrição e textos lidos...", "quality": "good|poor|unintelligible", "issue": "motivo se não for good"}.
    PROMPT

    def initialize(conversation:, user: nil, client: Ai::OpenrouterClient.new)
      @conversation = conversation
      @user = user
      @client = client
    end

    def attachments
      @conversation.messages.incoming.includes(attachments: { file_attachment: :blob }).flat_map(&:attachments)
                   .select { |a| a.audio? || a.image? }
    end

    # Retorna [{ id:, file_type:, text:, quality:, issue:, cached: }]
    def call
      attachments.map { |attachment| analyze(attachment) }
    end

    private

    def analyze(attachment)
      cached = attachment.meta&.dig('ai_analysis')
      if cached.present?
        Ai::UsageRecorder.record(account: @conversation.account, feature: attachment.file_type, user: @user,
                                 conversation: @conversation, attachment: attachment, cache_hit: true,
                                 model: cached['model'])
        return present(attachment, cached, cached: true)
      end

      analyze_with_lock(attachment)
    end

    def analyze_with_lock(attachment)
      lock = Redis::LockManager.new
      key = "AI_ATTACHMENT_ANALYSIS:#{attachment.id}"
      return present(attachment, attachment.reload.meta&.dig('ai_analysis') || {}, cached: true) unless lock.lock(key, 120)

      begin
        # Outra requisição pode ter terminado enquanto esperávamos o lock.
        again = attachment.reload.meta&.dig('ai_analysis')
        return present(attachment, again, cached: true) if again.present?

        call_model(attachment)
      ensure
        lock.unlock(key)
      end
    end

    def call_model(attachment)
      result = @client.chat(model: model_for(attachment), messages: [{ role: 'user', content: content_for(attachment) }],
                            response_format: { type: 'json_object' })
      data = parse(result.content)
      stored = data.merge('model' => result.model, 'at' => Time.current.iso8601)
      attachment.update!(meta: (attachment.meta || {}).merge('ai_analysis' => stored))
      attachment.message.send_update_event
      Ai::UsageRecorder.record(account: @conversation.account, feature: attachment.file_type, result: result, user: @user,
                               conversation: @conversation, attachment: attachment)
      present(attachment, stored, cached: false)
    rescue Ai::Error => e
      Ai::UsageRecorder.record(account: @conversation.account, feature: attachment.file_type, user: @user,
                               conversation: @conversation, attachment: attachment, error: e.message,
                               model: model_for(attachment))
      # Erro não é cacheado: a próxima tentativa pode funcionar.
      present(attachment, { 'text' => '', 'quality' => 'error', 'issue' => e.message }, cached: false)
    end

    def model_for(attachment)
      Ai::Settings.effective_model(attachment.audio? ? :audio : :vision)
    end

    def content_for(attachment)
      raise Ai::Error, 'Attachment file is missing' unless attachment.file.attached?
      raise Ai::Error, 'Attachment is too large to analyze' if attachment.file.blob.byte_size > MAX_BYTES

      data = Base64.strict_encode64(attachment.file.blob.download)
      if attachment.audio?
        [{ type: 'text', text: AUDIO_PROMPT }, { type: 'input_audio', input_audio: { data: data, format: audio_format(attachment) } }]
      else
        mime = attachment.file.blob.content_type.presence || 'image/jpeg'
        [{ type: 'text', text: IMAGE_PROMPT }, { type: 'image_url', image_url: { url: "data:#{mime};base64,#{data}" } }]
      end
    end

    def audio_format(attachment)
      ext = (attachment.extension.presence || attachment.file.blob.filename.extension).to_s.downcase
      AUDIO_FORMATS.fetch(ext, ext.presence || 'mp3')
    end

    def parse(content)
      json = JSON.parse(content.to_s.gsub(/\A```(?:json)?\s*|\s*```\z/, ''))
      { 'text' => json['text'].to_s, 'quality' => json['quality'].presence || 'good', 'issue' => json['issue'].to_s }
    rescue JSON::ParserError
      { 'text' => content.to_s, 'quality' => 'good', 'issue' => '' }
    end

    def present(attachment, data, cached:)
      { id: attachment.id, file_type: attachment.file_type, text: data['text'].to_s, quality: data['quality'] || 'good',
        issue: data['issue'].to_s, cached: cached }
    end
  end
end
