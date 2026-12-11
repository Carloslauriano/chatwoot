class Api::V1::Accounts::Conversations::MessagesController < Api::V1::Accounts::Conversations::BaseController
  before_action :ensure_api_inbox, only: :update
  before_action :ensure_conversation_prioritized, only: :create

  def index
    @messages = message_finder.perform
  end

  def create
    user = Current.user || @resource
    mb = Messages::MessageBuilder.new(user, conversation_for_new_message, params)
    @message = mb.perform
  rescue StandardError => e
    render_could_not_create_error(e.message)
  end

  def update
    Messages::StatusUpdateService.new(message, permitted_params[:status], permitted_params[:external_error]).perform
    @message = message
  end

  def destroy
    ActiveRecord::Base.transaction do
      # keeps the forward marker so replies to a deleted forward stay out of this conversation
      message.update!(content: I18n.t('conversations.messages.deleted'), content_type: :text,
                      content_attributes: message.content_attributes.slice('forwarded_message_id').merge(deleted: true))
      message.attachments.destroy_all
    end
  end

  def retry
    return if message.blank?

    ::SendReplyJob.perform_later(message.id) if claim_message_retry
  rescue StandardError => e
    render_could_not_create_error(e.message)
  end

  def translate
    return head :ok if already_translated_content_available?

    translated_content = translate_message

    if translated_content.present?
      translations = {}
      translations[permitted_params[:target_language]] = translated_content
      translations = message.translations.merge!(translations) if message.translations.present?
      message.update!(translations: translations, translation_provider: translation_provider)
    end

    render json: { content: translated_content }
  rescue Integrations::GoogleTranslate::Client::InvalidCredentials => e
    render_could_not_create_error(e.message)
  rescue Google::Cloud::Error => e
    # `details` carries the clean human message; `message` includes gRPC debug noise
    render_could_not_create_error(e.details.presence || e.message)
  end

  private

  def conversation_for_new_message
    return @conversation unless reopens_via_resolved_api_conversation?

    # Unlike native channels (WhatsApp, Facebook, Instagram), which re-resolve the target conversation
    # on every inbound event, API inboxes are addressed by a conversation_id the caller already holds.
    # If that conversation is resolved and the inbox is set to open a new conversation instead of
    # reopening, honor that here the same way ConversationBuilder does for POST /conversations -
    # otherwise this endpoint would silently reopen the resolved conversation the caller was pointed at.
    @conversation = ConversationBuilder.new(params: params, contact_inbox: @conversation.contact_inbox).perform
  end

  def reopens_via_resolved_api_conversation?
    params[:message_type] == 'incoming' &&
      @conversation.inbox.api? &&
      @conversation.resolved? &&
      !@conversation.inbox.lock_to_single_conversation?
  end

  def translation_provider
    'google_translate'
  end

  def translate_message
    hook = Current.account.hooks.find_by(app_id: 'google_translate')
    Integrations::GoogleTranslate::ProcessorService.new(hook: hook).translate_message(message, permitted_params[:target_language]) if hook
  end

  def message
    @message ||= @conversation.messages.find(permitted_params[:id])
  end

  def message_finder
    @message_finder ||= MessageFinder.new(@conversation, params)
  end

  def claim_message_retry
    message.with_lock do
      next false unless message.failed?

      Messages::StatusUpdateService.new(message, 'sent').perform
      clear_source_id unless @conversation.inbox.api? || @conversation.inbox.web_widget?
      true
    end
  end

  def clear_source_id
    Rails.logger.info "Cleared older source ID #{message.source_id} for message #{message.id}" if message.source_id.present?
    message.update!(source_id: nil)
  end

  def permitted_params
    params.permit(:id, :target_language, :status, :external_error)
  end

  def already_translated_content_available?
    message.translations.present? && message.translations[permitted_params[:target_language]].present?
  end

  # API inbox check
  def ensure_api_inbox
    # Only API inboxes can update messages
    render json: { error: 'Message status update is only allowed for API inboxes' }, status: :forbidden unless @conversation.inbox.api?
  end

  def ensure_conversation_prioritized
    return unless Current.originated_from_ui == true
    return if ActiveModel::Type::Boolean.new.cast(params[:private])
    return unless @conversation.priority_gate_blocked_for_reply?

    render json: { error: I18n.t('errors.conversations.workflow.priority_required_for_reply') }, status: :unprocessable_entity
  end
end

Api::V1::Accounts::Conversations::MessagesController.prepend_mod_with('Api::V1::Accounts::Conversations::MessagesController')
