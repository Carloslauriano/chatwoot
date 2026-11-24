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

const record = computed(() => getByConversation.value(props.conversationId));
const analysis = computed(() => record.value.ai_analysis);
const isProcessing = computed(
  () => record.value.isRunning || analysis.value?.status === 'processing'
);
const result = computed(() => analysis.value?.result);
const attachments = computed(() => analysis.value?.attachments || []);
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
          :label="t('CONVERSATION.AI_ANALYSIS.ANALYZE')"
          size="sm"
          :is-loading="isProcessing"
          @click="run(false)"
        />
        <Button
          v-if="analysis?.status === 'done'"
          :label="t('CONVERSATION.AI_ANALYSIS.REANALYZE')"
          size="sm"
          variant="faded"
          color="slate"
          :disabled="isProcessing"
          @click="run(true)"
        />
      </div>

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
    </template>
  </div>
</template>
