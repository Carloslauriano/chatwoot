import AiAnalysisAPI from '../../api/aiAnalysis';

// Estado por conversa (display_id): { configured, ai_analysis, isFetching, isRunning }
export const state = {
  records: {},
};

export const getters = {
  getByConversation: $state => conversationId =>
    $state.records[conversationId] || {
      configured: true,
      ai_analysis: null,
      isFetching: false,
      isRunning: false,
    },
};

export const actions = {
  async fetch({ commit }, conversationId) {
    commit('SET', { conversationId, isFetching: true });
    try {
      const { data } = await AiAnalysisAPI.show(conversationId);
      commit('SET', { conversationId, ...data, isFetching: false });
    } catch (error) {
      commit('SET', { conversationId, isFetching: false });
    }
  },

  async run({ commit }, { conversationId, extraText = '', force = false }) {
    commit('SET', { conversationId, isRunning: true });
    try {
      const { data } = await AiAnalysisAPI.run(conversationId, {
        extraText,
        force,
      });
      commit('SET', { conversationId, ...data });
    } catch (error) {
      commit('SET', {
        conversationId,
        isRunning: false,
        ai_analysis: {
          status: 'error',
          error: error?.response?.data?.error || error.message,
        },
      });
      throw error;
    }
  },

  // Evento ai_analysis.updated (ActionCable)
  receive({ commit }, { conversation_id: conversationId, ai_analysis: data }) {
    commit('SET', { conversationId, ai_analysis: data, isRunning: false });
  },
};

export const mutations = {
  SET($state, { conversationId, ...data }) {
    $state.records = {
      ...$state.records,
      [conversationId]: { ...($state.records[conversationId] || {}), ...data },
    };
  },
};

export default {
  namespaced: true,
  state,
  getters,
  actions,
  mutations,
};
