import { flushPromises, shallowMount } from '@vue/test-utils';
import Button from 'dashboard/components-next/button/Button.vue';
import AiAnalysisPanel from './AiAnalysisPanel.vue';

const testState = vi.hoisted(() => ({ dispatch: vi.fn(), record: null }));

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
// O AccordionItem puxa estilos SCSS que não interessam a este teste.
vi.mock('dashboard/components/Accordion/AccordionItem.vue', () => ({
  default: { name: 'AccordionItem', template: '<div />' },
}));
vi.mock('dashboard/composables/store', async () => {
  const { ref } = await import('vue');
  testState.record = ref({});
  return {
    useStore: () => ({ dispatch: testState.dispatch }),
    useMapGetter: () => ref(() => testState.record.value),
  };
});

const mountPanel = record => {
  testState.record.value = {
    configured: true,
    isRunning: false,
    my_feedback: null,
    ...record,
  };
  return shallowMount(AiAnalysisPanel, { props: { conversationId: 1 } });
};

const buttonLabels = wrapper =>
  wrapper.findAllComponents(Button).map(button => button.props('label'));

const analyzeButtons = wrapper =>
  buttonLabels(wrapper).filter(label =>
    [
      'CONVERSATION.AI_ANALYSIS.ANALYZE',
      'CONVERSATION.AI_ANALYSIS.REANALYZE',
    ].includes(label)
  );

describe('AiAnalysisPanel', () => {
  beforeEach(() => {
    testState.dispatch.mockReset();
    testState.dispatch.mockResolvedValue();
  });

  it('shows only "Analisar" before the first analysis', () => {
    const wrapper = mountPanel({ ai_analysis: null });
    expect(analyzeButtons(wrapper)).toEqual([
      'CONVERSATION.AI_ANALYSIS.ANALYZE',
    ]);
  });

  it('shows only "Reanalisar" for an analyzed conversation and forces a new run', async () => {
    const wrapper = mountPanel({
      ai_analysis: { status: 'done', at: '2026-11-26T10:00:00Z', result: {} },
    });
    expect(analyzeButtons(wrapper)).toEqual([
      'CONVERSATION.AI_ANALYSIS.REANALYZE',
    ]);

    const reanalyze = wrapper
      .findAllComponents(Button)
      .find(b => b.props('label') === 'CONVERSATION.AI_ANALYSIS.REANALYZE');
    await reanalyze.vm.$emit('click');
    await flushPromises();

    expect(testState.dispatch).toHaveBeenCalledWith(
      'aiAnalysis/run',
      expect.objectContaining({ conversationId: 1, force: true })
    );
  });

  it('votes on a finished analysis', async () => {
    const wrapper = mountPanel({
      ai_analysis: { status: 'done', at: '2026-11-26T10:00:00Z', result: {} },
    });
    const thumbsDown = wrapper
      .findAllComponents(Button)
      .find(b => b.props('icon') === 'i-lucide-thumbs-down');

    await thumbsDown.vm.$emit('click');
    await flushPromises();

    expect(testState.dispatch).toHaveBeenCalledWith('aiAnalysis/feedback', {
      conversationId: 1,
      helpful: false,
    });
  });

  it('does not show the vote bar without a finished analysis', () => {
    const wrapper = mountPanel({ ai_analysis: { status: 'processing' } });
    const icons = wrapper
      .findAllComponents(Button)
      .map(button => button.props('icon'));
    expect(icons).not.toContain('i-lucide-thumbs-up');
  });
});
