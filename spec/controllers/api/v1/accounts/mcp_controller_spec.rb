# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Tickets MCP API', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:token_headers) { { 'api_access_token' => agent.access_token.token } }
  let(:url) { "/api/v1/accounts/#{account.id}/mcp" }
  let!(:status) { create(:ticket_status, account: account) }

  def rpc(method, params = {}, headers: token_headers, id: 1)
    post url, params: { jsonrpc: '2.0', id: id, method: method, params: params }.to_json,
              headers: headers.merge('CONTENT_TYPE' => 'application/json')
  end

  def tool_call(name, arguments = {})
    rpc('tools/call', { name: name, arguments: arguments })
    response.parsed_body['result']
  end

  def tool_json(result)
    JSON.parse(result['content'].first['text'])
  end

  describe 'protocol' do
    it 'answers initialize' do
      rpc('initialize', { protocolVersion: '2025-03-26' })

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['result']).to include('protocolVersion' => '2025-03-26')
    end

    it 'accepts notifications without a body response' do
      post url, params: { jsonrpc: '2.0', method: 'notifications/initialized' }.to_json,
                headers: token_headers.merge('CONTENT_TYPE' => 'application/json')

      expect(response).to have_http_status(:accepted)
    end

    it 'never lists archive or delete tools' do
      rpc('tools/list')

      names = response.parsed_body['result']['tools'].pluck('name')
      expect(names).to include('list_tickets', 'create_ticket', 'update_ticket', 'add_ticket_comment')
      expect(names.grep(/archive|delete|destroy/)).to be_empty
      # Removing a ticket member is the only removal exposed; tickets themselves are never removed.
      expect(names.grep(/remove/)).to eq(['remove_ticket_member'])
    end

    it 'returns an error for unknown tools such as archive_ticket' do
      rpc('tools/call', { name: 'archive_ticket', arguments: { id: 1 } })

      expect(response.parsed_body['error']['code']).to eq(-32_602)
    end

    it 'rejects GET' do
      get url, headers: token_headers

      expect(response).to have_http_status(:method_not_allowed)
    end
  end

  describe 'authentication' do
    it 'rejects an invalid token' do
      rpc('tools/list', headers: { 'api_access_token' => 'nope' })

      expect(response).to have_http_status(:unauthorized)
    end

    it 'rejects a user that does not belong to the account' do
      outsider = create(:user)

      rpc('tools/list', headers: { 'api_access_token' => outsider.access_token.token })

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe 'ticket tools' do
    let!(:ticket) { create(:ticket, account: account, responsavel: agent) }

    it 'lists and reads tickets' do
      list = tool_json(tool_call('list_tickets', { q: 'Nota' }))
      expect(list.to_s).to include(ticket.titulo)

      show = tool_call('get_ticket', { id: ticket.id })
      expect(show['isError']).to be(false)
      expect(tool_json(show)['id']).to eq(ticket.id)
    end

    it 'does not return archived tickets even if archived is passed' do
      ticket.update!(archived: true)

      result = tool_call('list_tickets', { archived: true })

      expect(result['isError']).to be(false)
      expect(tool_json(result).to_s).not_to include(ticket.titulo)
    end

    it 'creates, updates, changes status and comments' do
      created = tool_call('create_ticket', { titulo: 'Via MCP', descricao: 'IA', responsavel_id: agent.id })
      expect(created['isError']).to be(false)
      id = tool_json(created)['id']

      updated = tool_call('update_ticket', { id: id, prioridade: 'alta', archived: true })
      expect(updated['isError']).to be(false)
      expect(Ticket.find(id)).to have_attributes(prioridade: 'alta', archived: false)

      moved = tool_call('change_ticket_status', { id: id, ticket_status_id: status.id })
      expect(moved['isError']).to be(false)
      expect(Ticket.find(id).ticket_status_id).to eq(status.id)

      comment = tool_call('add_ticket_comment', { id: id, texto: 'ok' })
      expect(comment['isError']).to be(false)
      expect(Ticket.find(id).ticket_timeline_events.where(tipo_evento: :comentario).count).to eq(1)
    end

    it 'reports validation errors as tool errors' do
      result = tool_call('create_ticket', { titulo: 'x', descricao: 'y', responsavel_id: 0 })

      expect(result['isError']).to be(true)
    end

    it 'cannot reach tickets of another account' do
      other = create(:ticket)

      result = tool_call('get_ticket', { id: other.id })

      expect(result['isError']).to be(true)
    end

    it 'reports missing required arguments' do
      rpc('tools/call', { name: 'get_ticket', arguments: {} })

      expect(response.parsed_body['error']['code']).to eq(-32_602)
    end

    describe 'timer tools' do
      it 'lists the timer tools' do
        rpc('tools/list')

        names = response.parsed_body['result']['tools'].pluck('name')
        expect(names).to include('start_ticket_timer', 'stop_ticket_timer', 'add_ticket_worklog')
      end

      it 'starts a timer for the token user' do
        result = tool_call('start_ticket_timer', { id: ticket.id })

        expect(result['isError']).to be(false)
        expect(ActiveTimer.where(ticket_id: ticket.id, colaborador_id: agent.id).count).to eq(1)
      end

      it 'stops with finalizado and records a timer worklog' do
        tool_call('start_ticket_timer', { id: ticket.id })

        result = tool_call('stop_ticket_timer', { id: ticket.id, decisao: 'finalizado' })

        expect(result['isError']).to be(false)
        expect(ActiveTimer.where(ticket_id: ticket.id)).to be_empty
        expect(ticket.worklogs.last.origem).to eq('timer')
      end

      it 'stops with pausado without creating a worklog' do
        tool_call('start_ticket_timer', { id: ticket.id })

        result = tool_call('stop_ticket_timer', { id: ticket.id, decisao: 'pausado' })

        expect(result['isError']).to be(false)
        expect(ActiveTimer.where(ticket_id: ticket.id)).to be_empty
        expect(ticket.worklogs.count).to eq(0)
      end

      it 'returns a tool error when stopping without a running timer' do
        result = tool_call('stop_ticket_timer', { id: ticket.id, decisao: 'pausado' })

        expect(result['isError']).to be(true)
      end

      it 'adds a manual worklog' do
        result = tool_call('add_ticket_worklog', { id: ticket.id, inicio: 1.hour.ago.iso8601, duracao_segundos: 1800, motivo: 'MCP' })

        expect(result['isError']).to be(false)
        expect(ticket.worklogs.last).to have_attributes(origem: 'manual', duracao_segundos: 1800, colaborador_id: agent.id)
      end

      it 'cannot start a timer on a ticket of another account' do
        other = create(:ticket)

        result = tool_call('start_ticket_timer', { id: other.id })

        expect(result['isError']).to be(true)
      end
    end
  end

  describe 'member tools' do
    let!(:ticket) { create(:ticket, account: account, responsavel: agent) }
    let(:colleague) { create(:user, account: account, role: :agent) }

    it 'lists agents with slim fields' do
      agents = tool_json(tool_call('list_agents'))

      expect(agents.pluck('id')).to include(agent.id)
      expect(agents.first.keys).to match_array(%w[id name email role availability_status])
    end

    it 'adds and removes a ticket member' do
      added = tool_call('add_ticket_member', { id: ticket.id, colaborador_id: colleague.id })
      expect(added['isError']).to be(false)
      assignment = ticket.ticket_assignments.find_by!(colaborador_id: colleague.id)

      removed = tool_call('remove_ticket_member', { id: ticket.id, assignment_id: assignment.id })
      expect(removed['isError']).to be(false)
      expect(ticket.ticket_assignments.where(colaborador_id: colleague.id)).to be_empty
    end

    it 'rejects a non integer assignment_id' do
      rpc('tools/call', { name: 'remove_ticket_member', arguments: { id: ticket.id, assignment_id: 'x' } })

      expect(response.parsed_body['error']['code']).to eq(-32_602)
    end
  end

  describe 'conversation tools' do
    let(:inbox) { create(:inbox, account: account) }
    let!(:open_conversation) { create(:conversation, account: account, inbox: inbox, status: :open) }
    let!(:resolved_conversation) { create(:conversation, account: account, inbox: inbox, status: :resolved) }

    before { create(:inbox_member, user: agent, inbox: inbox) }

    it 'lists conversations by status with a slim payload' do
      result = tool_json(tool_call('list_conversations', { status: 'resolved' }))

      expect(result['conversations'].pluck('id')).to eq([resolved_conversation.display_id])
      expect(result['conversations'].first.keys).to include('status', 'priority', 'labels', 'contact')
      expect(result['conversations'].first).not_to have_key('messages')
    end

    it 'hides the ai analysis from get_conversation' do
      open_conversation.update!(additional_attributes: { 'ai_analysis' => { 'texto' => 'x' }, 'browser' => 'y' })

      result = tool_json(tool_call('get_conversation', { id: open_conversation.display_id }))

      expect(result['additional_attributes']).to eq('browser' => 'y')
    end

    it 'reads messages 20 at a time with next_before' do
      create_list(:message, 25, conversation: open_conversation, account: account, inbox: inbox)

      first_page = tool_json(tool_call('get_conversation_messages', { id: open_conversation.display_id }))
      expect(first_page['messages'].size).to eq(20)
      expect(first_page['next_before']).to eq(first_page['messages'].first['id'])

      second_page = tool_json(tool_call('get_conversation_messages',
                                        { id: open_conversation.display_id, before: first_page['next_before'] }))
      expect(second_page['messages'].size).to eq(5)
      expect(second_page['next_before']).to be_nil
    end

    it 'sets and clears the priority' do
      tool_call('set_conversation_priority', { id: open_conversation.display_id, priority: 'high' })
      expect(open_conversation.reload.priority).to eq('high')

      tool_call('set_conversation_priority', { id: open_conversation.display_id, priority: 'none' })
      expect(open_conversation.reload.priority).to be_nil
    end

    it 'replaces the labels and refuses a call without labels' do
      result = tool_call('set_conversation_labels', { id: open_conversation.display_id, labels: %w[nfe pedido] })
      expect(result['isError']).to be(false)
      expect(open_conversation.reload.label_list).to match_array(%w[nfe pedido])

      rpc('tools/call', { name: 'set_conversation_labels', arguments: { id: open_conversation.display_id } })
      expect(response.parsed_body['error']['code']).to eq(-32_602)
      expect(open_conversation.reload.label_list).to match_array(%w[nfe pedido])
    end

    it 'cannot read conversations of an inbox the agent does not belong to' do
      other = create(:conversation, account: account, inbox: create(:inbox, account: account))

      result = tool_call('get_conversation_messages', { id: other.display_id })

      expect(result['isError']).to be(true)
    end
  end
end
