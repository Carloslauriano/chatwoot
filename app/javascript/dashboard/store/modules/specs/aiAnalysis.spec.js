import { describe, it, expect, vi, beforeEach } from 'vitest';
import AiAnalysisAPI from 'dashboard/api/aiAnalysis';
import { actions, getters, mutations } from '../aiAnalysis';

vi.mock('dashboard/api/aiAnalysis', () => ({
  default: { show: vi.fn(), run: vi.fn(), feedback: vi.fn() },
}));

describe('aiAnalysis store', () => {
  let commit;

  beforeEach(() => {
    vi.clearAllMocks();
    commit = vi.fn();
  });

  it('starts a conversation without a vote', () => {
    const state = { records: {} };
    expect(getters.getByConversation(state)(1).my_feedback).toBeNull();
  });

  it('feedback saves the vote returned by the API', async () => {
    AiAnalysisAPI.feedback.mockResolvedValue({ data: { my_feedback: false } });

    await actions.feedback({ commit }, { conversationId: 7, helpful: false });

    expect(AiAnalysisAPI.feedback).toHaveBeenCalledWith(7, false);
    expect(commit).toHaveBeenCalledWith('SET', {
      conversationId: 7,
      my_feedback: false,
    });
  });

  it('feedback propagates API errors without changing the vote', async () => {
    AiAnalysisAPI.feedback.mockRejectedValue(new Error('boom'));

    await expect(
      actions.feedback({ commit }, { conversationId: 7, helpful: true })
    ).rejects.toThrow('boom');
    expect(commit).not.toHaveBeenCalled();
  });

  it('run resets isRunning when the request fails', async () => {
    AiAnalysisAPI.run.mockRejectedValue({
      response: { data: { error: 'nope' } },
    });

    await expect(
      actions.run({ commit }, { conversationId: 3 })
    ).rejects.toBeTruthy();
    expect(commit).toHaveBeenLastCalledWith(
      'SET',
      expect.objectContaining({ conversationId: 3, isRunning: false })
    );
  });

  describe('receive', () => {
    const state = {
      records: {
        5: {
          ai_analysis: { status: 'done', at: '2026-11-26T10:00:00Z' },
          my_feedback: true,
        },
      },
    };

    it('clears the vote when a new analysis arrives', () => {
      const analysis = { status: 'done', at: '2026-11-26T11:00:00Z' };
      actions.receive(
        { commit, state },
        { conversation_id: 5, ai_analysis: analysis }
      );

      expect(commit).toHaveBeenCalledWith('SET', {
        conversationId: 5,
        ai_analysis: analysis,
        isRunning: false,
        my_feedback: null,
      });
    });

    it('keeps the vote when the analysis was reused from cache', () => {
      const analysis = {
        status: 'done',
        at: '2026-11-26T10:00:00Z',
        reused: true,
      };
      actions.receive(
        { commit, state },
        { conversation_id: 5, ai_analysis: analysis }
      );

      expect(commit).toHaveBeenCalledWith('SET', {
        conversationId: 5,
        ai_analysis: analysis,
        isRunning: false,
      });
    });
  });

  it('SET merges data into the conversation record', () => {
    const state = { records: { 1: { my_feedback: null, isRunning: true } } };
    mutations.SET(state, { conversationId: 1, my_feedback: true });
    expect(state.records[1]).toEqual({ my_feedback: true, isRunning: true });
  });
});
