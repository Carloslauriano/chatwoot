# Slim views of the conversation/message REST payloads returned to the MCP client.
module TicketsMcp::ConversationPresenter
  MESSAGE_TYPES = { 0 => 'incoming', 1 => 'outgoing', 2 => 'activity', 3 => 'template' }.freeze

  module_function

  def summary(conversation)
    meta = conversation['meta'] || {}
    {
      'id' => conversation['id'], 'status' => conversation['status'], 'priority' => conversation['priority'],
      'labels' => conversation['labels'], 'inbox_id' => conversation['inbox_id'],
      'contact' => meta['sender']&.slice('id', 'name'), 'assignee' => meta['assignee']&.slice('id', 'name'),
      'team' => meta['team']&.slice('id', 'name'),
      'created_at' => timestamp(conversation['created_at']), 'last_activity_at' => timestamp(conversation['last_activity_at'])
    }
  end

  def message(message)
    {
      'id' => message['id'], 'created_at' => timestamp(message['created_at']),
      'type' => MESSAGE_TYPES.fetch(message['message_type'], message['message_type']), 'private' => message['private'],
      'sender' => message['sender']&.slice('type', 'name'), 'content' => message['content'],
      'attachments' => message['attachments']&.map { |attachment| attachment.slice('file_type', 'extension', 'file_size').compact }
    }.compact
  end

  def timestamp(value)
    value.to_i.positive? ? Time.zone.at(value.to_i).iso8601 : nil
  end
end
