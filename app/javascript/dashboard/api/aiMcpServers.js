/* global axios */
import ApiClient from './ApiClient';

class AiMcpServersAPI extends ApiClient {
  constructor() {
    super('ai_mcp_servers', { accountScoped: true });
  }

  test(id) {
    return axios.post(`${this.url}/${id}/test`);
  }
}

export default new AiMcpServersAPI();
