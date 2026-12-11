import AiAnalysisAPI from '../../api/aiAnalysis';

// Estado por conversa (display_id): { configured, ai_analysis, my_feedback, history, isFetching, isRunning }
export const state = {
  records: {},
};

export const getters = {
  getByConversation: $state => conversationId =>
    $state.records[conversationId] || {
      configured: true,
      ai_analysis: null,
      my_feedback: null,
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

  // Voto "foi útil?" do agente atual na análise atual (true/false).
  async feedback({ commit }, { conversationId, helpful }) {
    const { data } = await AiAnalysisAPI.feedback(conversationId, helpful);
    commit('SET', { conversationId, my_feedback: data.my_feedback });
  },

  // Evento ai_analysis.updated (ActionCable). Uma análise nova (outro `at`)
  // ainda não tem voto; reaproveitada do cache mantém o `at` e o voto.
  // Ao terminar (done/error), recarrega para trazer o histórico atualizado.
  receive(
    { commit, dispatch, state: $state },
    { conversation_id: conversationId, ai_analysis: data }
  ) {
    const previousAt = $state.records[conversationId]?.ai_analysis?.at;
    const changes = { conversationId, ai_analysis: data, isRunning: false };
    if (data?.at !== previousAt) changes.my_feedback = null;
    commit('SET', changes);
    if (
      data?.status &&
      data.status !== 'processing' &&
      $state.records[conversationId]?.history
    ) {
      dispatch('fetch', conversationId);
    }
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
