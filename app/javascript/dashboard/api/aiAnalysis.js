/* global axios */
import ApiClient from './ApiClient';

class AiAnalysisAPI extends ApiClient {
  constructor() {
    super('conversations', { accountScoped: true });
  }

  show(conversationId) {
    return axios.get(`${this.url}/${conversationId}/ai_analysis`);
  }

  run(conversationId, { extraText = '', force = false } = {}) {
    return axios.post(`${this.url}/${conversationId}/ai_analysis`, {
      extra_text: extraText,
      force,
    });
  }

  feedback(conversationId, helpful) {
    return axios.put(`${this.url}/${conversationId}/ai_analysis/feedback`, {
      helpful,
    });
  }
}

export default new AiAnalysisAPI();
