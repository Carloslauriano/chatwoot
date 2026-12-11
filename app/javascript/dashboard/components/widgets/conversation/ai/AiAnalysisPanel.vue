<script setup>
import { computed, onMounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import Button from 'dashboard/components-next/button/Button.vue';
import AccordionItem from 'dashboard/components/Accordion/AccordionItem.vue';

const props = defineProps({
  conversationId: { type: [Number, String], required: true },
});

const { t } = useI18n();
const store = useStore();
const getByConversation = useMapGetter('aiAnalysis/getByConversation');
const extraText = ref('');
const openItems = ref({});
const showHistory = ref(false);

const record = computed(() => getByConversation.value(props.conversationId));
const analysis = computed(() => record.value.ai_analysis);
const isProcessing = computed(
  () => record.value.isRunning || analysis.value?.status === 'processing'
);
const result = computed(() => analysis.value?.result);
const isDone = computed(() => analysis.value?.status === 'done');
const myFeedback = computed(() => record.value.my_feedback ?? null);
const isVoting = ref(false);
const attachments = computed(() => analysis.value?.attachments || []);
const isAutomatic = computed(() =>
  String(analysis.value?.trigger || '').startsWith('auto')
);
// Análises anteriores: a primeira do histórico é a que está na tela.
const history = computed(() => (record.value.history || []).slice(1));

const formatAt = value => (value ? new Date(value).toLocaleString() : '');
const historyLabel = entry => {
  const parts = [formatAt(entry.at)];
  if (String(entry.trigger || '').startsWith('auto')) {
    parts.push(t('CONVERSATION.AI_ANALYSIS.AUTOMATIC'));
  }
  if (entry.erp_version) {
    parts.push(
      t('CONVERSATION.AI_ANALYSIS.ERP_VERSION', { version: entry.erp_version })
    );
  }
  return parts.join(' · ');
};
const poorAudio = computed(() =>
  attachments.value.filter(
    a =>
      a.file_type === 'audio' &&
      ['poor', 'unintelligible', 'error'].includes(a.quality)
  )
);

const itemTitle = item => {
  const parts = [
    item.file_type === 'audio'
      ? t('CONVERSATION.AI_ANALYSIS.AUDIO')
      : t('CONVERSATION.AI_ANALYSIS.IMAGE'),
    `#${item.id}`,
  ];
  if (['poor', 'unintelligible', 'error'].includes(item.quality)) {
    parts.push(t('CONVERSATION.AI_ANALYSIS.POOR_LABEL'));
  } else if (item.cached) {
    parts.push(t('CONVERSATION.AI_ANALYSIS.CACHED'));
  }
  return parts.join(' · ');
};

const load = () => store.dispatch('aiAnalysis/fetch', props.conversationId);

const run = async (force = false) => {
  try {
    await store.dispatch('aiAnalysis/run', {
      conversationId: props.conversationId,
      extraText: extraText.value,
      force,
    });
  } catch (error) {
    useAlert(
      error?.response?.data?.error || t('CONVERSATION.AI_ANALYSIS.ERROR')
    );
  }
};

const vote = async helpful => {
  if (myFeedback.value === helpful) return;
  isVoting.value = true;
  try {
    await store.dispatch('aiAnalysis/feedback', {
      conversationId: props.conversationId,
      helpful,
    });
  } catch (error) {
    useAlert(
      error?.response?.data?.error ||
        t('CONVERSATION.AI_ANALYSIS.FEEDBACK.ERROR')
    );
  } finally {
    isVoting.value = false;
  }
};

onMounted(load);
watch(() => props.conversationId, load);
defineExpose({ run });
</script>

<template>
  <div class="flex flex-col gap-3 px-4 pb-3 text-sm text-n-slate-12">
    <p v-if="!record.configured" class="text-n-slate-11">
      {{ t('CONVERSATION.AI_ANALYSIS.NOT_CONFIGURED') }}
    </p>
    <template v-else>
      <div class="flex gap-2">
        <Button
          :label="
            isDone
              ? t('CONVERSATION.AI_ANALYSIS.REANALYZE')
              : t('CONVERSATION.AI_ANALYSIS.ANALYZE')
          "
          size="sm"
          :icon="isDone ? 'i-lucide-refresh-ccw' : 'i-lucide-sparkles'"
          :is-loading="isProcessing"
          @click="run(isDone)"
        />
      </div>

      <p
        v-if="isAutomatic && analysis?.status === 'done'"
        class="text-xs text-n-slate-11"
      >
        {{ t('CONVERSATION.AI_ANALYSIS.AUTOMATIC_HINT') }}
      </p>

      <p v-if="analysis?.status === 'error'" class="text-n-ruby-11">
        {{ analysis.error }}
      </p>

      <div
        v-if="poorAudio.length"
        class="p-2 rounded-lg bg-n-amber-3 text-n-amber-11"
      >
        {{ t('CONVERSATION.AI_ANALYSIS.POOR_AUDIO') }}
      </div>

      <div v-if="attachments.length" class="flex flex-col gap-1">
        <span class="text-xs text-n-slate-11">
          {{ t('CONVERSATION.AI_ANALYSIS.ATTACHMENTS') }}
        </span>
        <AccordionItem
          v-for="item in attachments"
          :key="item.id"
          :title="itemTitle(item)"
          :is-open="!!openItems[item.id]"
          compact
          @toggle="openItems[item.id] = !openItems[item.id]"
        >
          <p class="px-2 pb-2 whitespace-pre-wrap">
            {{ item.text || item.issue }}
          </p>
        </AccordionItem>
      </div>

      <div class="flex flex-col gap-1">
        <label class="text-xs text-n-slate-11">
          {{ t('CONVERSATION.AI_ANALYSIS.EXTRA_LABEL') }}
        </label>
        <textarea
          v-model="extraText"
          rows="3"
          class="w-full !mb-0 text-sm"
          :placeholder="t('CONVERSATION.AI_ANALYSIS.EXTRA_PLACEHOLDER')"
        />
        <Button
          :label="t('CONVERSATION.AI_ANALYSIS.SEARCH')"
          size="sm"
          variant="faded"
          :disabled="isProcessing || !extraText.trim()"
          @click="run(false)"
        />
      </div>

      <div v-if="result" class="flex flex-col gap-2">
        <div
          v-if="isDone"
          class="flex items-center justify-between gap-2 px-2 py-1.5 rounded-lg bg-n-alpha-2"
        >
          <span class="text-xs text-n-slate-11">
            {{ t('CONVERSATION.AI_ANALYSIS.FEEDBACK.QUESTION') }}
          </span>
          <div class="flex gap-1">
            <Button
              icon="i-lucide-thumbs-up"
              size="xs"
              :variant="myFeedback === true ? 'solid' : 'ghost'"
              :color="myFeedback === true ? 'teal' : 'slate'"
              :title="t('CONVERSATION.AI_ANALYSIS.FEEDBACK.HELPFUL')"
              :aria-label="t('CONVERSATION.AI_ANALYSIS.FEEDBACK.HELPFUL')"
              :aria-pressed="myFeedback === true"
              :disabled="isVoting || isProcessing"
              @click="vote(true)"
            />
            <Button
              icon="i-lucide-thumbs-down"
              size="xs"
              :variant="myFeedback === false ? 'solid' : 'ghost'"
              :color="myFeedback === false ? 'ruby' : 'slate'"
              :title="t('CONVERSATION.AI_ANALYSIS.FEEDBACK.NOT_HELPFUL')"
              :aria-label="t('CONVERSATION.AI_ANALYSIS.FEEDBACK.NOT_HELPFUL')"
              :aria-pressed="myFeedback === false"
              :disabled="isVoting || isProcessing"
              @click="vote(false)"
            />
          </div>
        </div>
        <p v-if="result.erp_version" class="text-xs text-n-slate-11">
          {{
            t('CONVERSATION.AI_ANALYSIS.ERP_VERSION', {
              version: result.erp_version,
            })
          }}
        </p>
        <p
          v-if="result.needs_erp_version"
          class="p-2 rounded-lg bg-n-amber-3 text-n-amber-11"
        >
          {{ t('CONVERSATION.AI_ANALYSIS.NEEDS_ERP_VERSION') }}
        </p>
        <p v-if="result.summary" class="font-medium">{{ result.summary }}</p>
        <ul v-if="result.problems?.length" class="pl-4 list-disc">
          <li v-for="(problem, i) in result.problems" :key="i">
            {{ problem }}
          </li>
        </ul>
        <p v-if="result.probable_cause" class="text-n-slate-11">
          {{ result.probable_cause }}
        </p>
        <ol v-if="result.steps?.length" class="pl-4 list-decimal">
          <li v-for="(step, i) in result.steps" :key="i">{{ step }}</li>
        </ol>
        <ul v-if="result.sources?.length" class="flex flex-col gap-1">
          <li v-for="(source, i) in result.sources" :key="i">
            <a
              v-if="source.url"
              :href="source.url"
              target="_blank"
              rel="noopener noreferrer"
              class="text-n-brand underline"
            >
              {{ source.title || source.url }}
            </a>
            <span v-else>{{ source.title }}</span>
            <span class="text-xs text-n-slate-11 uppercase">
              {{ `· ${source.origin}` }}
            </span>
          </li>
        </ul>
        <p
          v-if="result.no_procedure && result.notice"
          class="p-2 rounded-lg bg-n-amber-3 text-n-amber-11"
        >
          {{ result.notice }}
        </p>
      </div>

      <AccordionItem
        v-if="history.length"
        :title="
          t('CONVERSATION.AI_ANALYSIS.HISTORY', { count: history.length })
        "
        :is-open="showHistory"
        compact
        @toggle="showHistory = !showHistory"
      >
        <ul class="flex flex-col gap-2 px-2 pb-2">
          <li v-for="entry in history" :key="entry.id" class="flex flex-col">
            <span class="text-xs text-n-slate-11">
              {{ historyLabel(entry) }}
            </span>
            <span v-if="entry.status === 'error'" class="text-n-ruby-11">
              {{ entry.error }}
            </span>
            <span v-else>{{ entry.summary }}</span>
          </li>
        </ul>
      </AccordionItem>
    </template>
  </div>
</template>
