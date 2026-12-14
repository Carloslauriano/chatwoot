# MCP tools for ticket members (colaboradores) and the agent directory used to pick their ids.
module TicketsMcp::MemberTools
  Tool = TicketsMcp::ToolRegistry::Tool
  ID_PROPERTY = { 'id' => { 'type' => 'integer', 'description' => 'Ticket id' } }.freeze
  AGENT_FIELDS = %w[id name email role availability_status].freeze

  module_function

  def tools
    [list_agents, add_ticket_member, remove_ticket_member, link_ticket_conversation]
  end

  def list_agents
    Tool.new(
      name: 'list_agents',
      description: 'List the agents (users) of the account with id, name, email, role and availability. ' \
                   'Use the id as responsavel_id or colaborador_id.',
      properties: {}, required: [], verb: :get, path: 'agents', build: ->(_args) { {} },
      present: ->(agents) { agents.map { |agent| agent.slice(*AGENT_FIELDS) } }
    )
  end

  def add_ticket_member
    Tool.new(
      name: 'add_ticket_member',
      description: 'Add an agent as a member of a ticket (records timeline and audit). Get the id from list_agents.',
      properties: ID_PROPERTY.merge('colaborador_id' => { 'type' => 'integer', 'description' => 'Agent user id' }),
      required: %w[id colaborador_id], verb: :post, path: 'tickets/%<id>s/assignments',
      build: ->(args) { { body: { 'ticket_assignment' => { 'colaborador_id' => args['colaborador_id'] } } } }
    )
  end

  def remove_ticket_member
    Tool.new(
      name: 'remove_ticket_member',
      description: 'Remove a member from a ticket (records timeline and audit). assignment_id is the id of the entry ' \
                   'in the assignments list returned by get_ticket, not the agent id.',
      properties: ID_PROPERTY.merge('assignment_id' => { 'type' => 'integer', 'description' => 'Ticket assignment id' }),
      required: %w[id assignment_id], verb: :delete, path: 'tickets/%<id>s/assignments/%<assignment_id>s',
      build: ->(_args) { {} }
    )
  end

  def link_ticket_conversation
    Tool.new(
      name: 'link_ticket_conversation',
      description: 'Link a conversation to a ticket. Fails with 409 when the ticket is already resolved.',
      properties: ID_PROPERTY.merge(
        'conversation_id' => { 'type' => 'integer', 'description' => 'Conversation id, as returned by list_conversations' }
      ),
      required: %w[id conversation_id], verb: :post, path: 'tickets/%<id>s/link_conversation',
      build: ->(args) { { body: { 'conversation_id' => args['conversation_id'] } } }
    )
  end
end
