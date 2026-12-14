# MCP tools for conversations ("chamados"). Messages are read-only and come 20 at a time;
# only priority and labels can be changed. Payloads are slimmed to keep the AI context small.
module TicketsMcp::ConversationTools
  Tool = TicketsMcp::ToolRegistry::Tool
  Presenter = TicketsMcp::ConversationPresenter
  ID_PROPERTY = { 'id' => { 'type' => 'integer', 'description' => 'Conversation id, as returned by list_conversations' } }.freeze
  STATUSES = %w[open resolved pending snoozed all].freeze
  PRIORITIES = %w[low medium high urgent none].freeze
  LIST_FILTERS = %w[status assignee_type team_id inbox_id labels page].freeze
  MESSAGES_PAGE_SIZE = 20 # MessageFinder always pages messages by 20

  module_function

  def tools
    [list_conversations, show_conversation, conversation_messages, set_conversation_priority, set_conversation_labels]
  end

  def list_conversations
    Tool.new(
      name: 'list_conversations',
      description: 'List conversations (chamados), 25 per page, with status, priority, labels, contact and assignee. ' \
                   'status: open (default), resolved (closed), pending, snoozed or all.',
      properties: {
        'status' => { 'type' => 'string', 'enum' => STATUSES },
        'assignee_type' => { 'type' => 'string', 'enum' => %w[me unassigned assigned all] },
        'team_id' => { 'type' => 'integer' },
        'inbox_id' => { 'type' => 'integer' },
        'labels' => { 'type' => 'array', 'items' => { 'type' => 'string' }, 'description' => 'Any of these labels' },
        'page' => { 'type' => 'integer', 'minimum' => 1, 'default' => 1 }
      },
      required: [], verb: :get, path: 'conversations',
      build: ->(args) { { query: args.slice(*LIST_FILTERS).compact_blank } },
      present: lambda { |body|
        data = body['data'] || {}
        { 'total' => data.dig('meta', 'all_count'), 'conversations' => Array(data['payload']).map { |c| Presenter.summary(c) } }
      }
    )
  end

  def show_conversation
    Tool.new(
      name: 'get_conversation', description: 'Get one conversation: status, priority, labels, contact, assignee and attributes.',
      properties: ID_PROPERTY, required: ['id'], verb: :get, path: 'conversations/%<id>s', build: ->(_args) { {} },
      present: lambda { |conversation|
        Presenter.summary(conversation).merge(
          'custom_attributes' => conversation['custom_attributes'],
          'additional_attributes' => (conversation['additional_attributes'] || {}).except('ai_analysis'),
          'first_reply_created_at' => Presenter.timestamp(conversation['first_reply_created_at']),
          'waiting_since' => Presenter.timestamp(conversation['waiting_since'])
        )
      }
    )
  end

  def conversation_messages
    Tool.new(
      name: 'get_conversation_messages',
      description: 'Read conversation messages, 20 at a time, oldest first within the page. Without before you get the ' \
                   'latest 20; pass next_before from the previous call to read the 20 before them. ' \
                   'next_before is null when there are no older messages.',
      properties: ID_PROPERTY.merge('before' => { 'type' => 'integer', 'description' => 'Message id; returns messages older than it' }),
      required: ['id'], verb: :get, path: 'conversations/%<id>s/messages',
      build: ->(args) { { query: args.slice('before').compact_blank } },
      present: lambda { |body|
        messages = Array(body['payload'])
        {
          'messages' => messages.map { |message| Presenter.message(message) },
          'next_before' => messages.size >= MESSAGES_PAGE_SIZE ? messages.first['id'] : nil
        }
      }
    )
  end

  def set_conversation_priority
    Tool.new(
      name: 'set_conversation_priority',
      description: 'Set the conversation priority. Use none to clear it.',
      properties: ID_PROPERTY.merge('priority' => { 'type' => 'string', 'enum' => PRIORITIES }),
      required: %w[id priority], verb: :post, path: 'conversations/%<id>s/toggle_priority',
      build: ->(args) { { body: { 'priority' => args['priority'] == 'none' ? nil : args['priority'] } } }
    )
  end

  def set_conversation_labels
    Tool.new(
      name: 'set_conversation_labels',
      description: 'Replace the whole label list of the conversation. Read the current labels first (get_conversation) ' \
                   'and send them together with the new ones, or they are removed. An empty list clears all labels.',
      properties: ID_PROPERTY.merge('labels' => { 'type' => 'array', 'items' => { 'type' => 'string' } }),
      required: %w[id], verb: :post, path: 'conversations/%<id>s/labels',
      build: lambda { |args|
        # labels is not in `required` because [] (clear all) is blank; still refuse a call that omits it.
        raise TicketsMcp::Dispatcher::InvalidArguments, 'Missing required arguments: labels' unless args.key?('labels')

        { body: { 'labels' => Array(args['labels']) } }
      }
    )
  end
end
