/* global axios */
import ApiClient from './ApiClient';

class AiSettingsAPI extends ApiClient {
  constructor() {
    super('ai_settings', { accountScoped: true });
  }

  get() {
    return axios.get(this.url);
  }

  save(payload) {
    return axios.patch(this.url, payload);
  }

  test() {
    return axios.post(`${this.url}/test`);
  }

  usage(params) {
    return axios.get(`${this.baseUrl()}/ai_usage`, { params });
  }

  usageReport(params) {
    return axios.get(`${this.baseUrl()}/ai_usage/report`, { params });
  }
}

export default new AiSettingsAPI();
