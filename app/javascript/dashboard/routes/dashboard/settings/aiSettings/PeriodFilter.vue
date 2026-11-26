<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import { daysAgo, today } from './usageFormat';

// Período { since, until } (YYYY-MM-DD) com atalhos de 7/30/90 dias.
const period = defineModel({ type: Object, required: true });
const emit = defineEmits(['change']);

const { t } = useI18n();
const PRESETS = [7, 30, 90];

const activePreset = computed(() =>
  PRESETS.find(
    days =>
      period.value.until === today() &&
      period.value.since === daysAgo(days - 1)
  )
);

const applyPreset = days => {
  period.value = { since: daysAgo(days - 1), until: today() };
  emit('change');
};

const setDate = (key, value) => {
  period.value = { ...period.value, [key]: value };
  emit('change');
};
</script>

<template>
  <div class="flex flex-wrap items-end gap-3">
    <div class="flex gap-1">
      <Button
        v-for="days in PRESETS"
        :key="days"
        :label="t('AI_SETTINGS.PERIOD_LAST_DAYS', { days })"
        size="sm"
        :variant="activePreset === days ? 'solid' : 'faded'"
        :color="activePreset === days ? 'blue' : 'slate'"
        @click="applyPreset(days)"
      />
    </div>
    <label class="flex flex-col gap-1">
      <span class="text-xs text-n-slate-11">
        {{ t('AI_SETTINGS.USAGE_SINCE') }}
      </span>
      <input
        :value="period.since"
        type="date"
        class="!mb-0"
        @change="setDate('since', $event.target.value)"
      />
    </label>
    <label class="flex flex-col gap-1">
      <span class="text-xs text-n-slate-11">
        {{ t('AI_SETTINGS.USAGE_UNTIL') }}
      </span>
      <input
        :value="period.until"
        type="date"
        class="!mb-0"
        @change="setDate('until', $event.target.value)"
      />
    </label>
  </div>
</template>
