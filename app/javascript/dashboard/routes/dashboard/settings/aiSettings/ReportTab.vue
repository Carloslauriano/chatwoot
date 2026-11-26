<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import AiSettingsAPI from 'dashboard/api/aiSettings';
import BarChart from 'shared/components/charts/BarChart.vue';
import PeriodFilter from './PeriodFilter.vue';
import MetricCard from './MetricCard.vue';
import UsageSection from './UsageSection.vue';
import {
  dayTimestamp,
  defaultPeriod,
  formatNumber,
  formatPercent,
} from './usageFormat';

// Relatório de adoção: % das conversas criadas no período que usaram IA, por dia e por time.
const { t, locale } = useI18n();
const intlLocale = computed(() => locale.value.replace('_', '-'));
const num = value => formatNumber(value, intlLocale.value);
const percent = value => formatPercent(value, intlLocale.value);

const period = ref(defaultPeriod());
const report = ref(null);
const isLoading = ref(false);

const loadReport = async () => {
  isLoading.value = true;
  try {
    const { data } = await AiSettingsAPI.usageReport(period.value);
    report.value = data;
  } catch (error) {
    useAlert(t('AI_SETTINGS.LOAD_ERROR'));
  } finally {
    isLoading.value = false;
  }
};

const totals = computed(() => report.value?.totals || {});

const cards = computed(() => [
  {
    label: t('AI_SETTINGS.REPORT.PCT_AI'),
    value: percent(totals.value.pct_ai),
    hint: t('AI_SETTINGS.REPORT.PCT_AI_HINT', {
      withAi: num(totals.value.with_ai),
      total: num(totals.value.conversations),
    }),
  },
  {
    label: t('AI_SETTINGS.REPORT.PCT_HELPFUL'),
    value: totals.value.votes ? percent(totals.value.pct_helpful) : '—',
    hint: t('AI_SETTINGS.REPORT.PCT_HELPFUL_HINT', {
      helpful: num(totals.value.helpful),
      votes: num(totals.value.votes),
    }),
    tone: totals.value.votes ? 'success' : 'default',
  },
]);

const days = computed(() => report.value?.by_day || []);
const chartData = computed(() => ({
  categories: days.value.map(d => d.date),
  series: [
    {
      id: 'conversations',
      label: t('AI_SETTINGS.REPORT.CONVERSATIONS'),
      color: 'rgb(var(--slate-8))',
      data: days.value.map(d => ({
        timestamp: dayTimestamp(d.date),
        value: d.conversations,
      })),
    },
    {
      id: 'with_ai',
      label: t('AI_SETTINGS.REPORT.WITH_AI'),
      color: 'rgb(var(--blue-9))',
      data: days.value.map(d => ({
        timestamp: dayTimestamp(d.date),
        value: d.with_ai,
      })),
    },
  ],
}));

const teams = computed(() =>
  (report.value?.by_team || []).map(row => ({
    ...row,
    label: row.name || t('AI_SETTINGS.REPORT.NO_TEAM'),
  }))
);

onMounted(loadReport);
</script>

<template>
  <div class="flex flex-col gap-8" :class="{ 'opacity-60': isLoading }">
    <PeriodFilter v-model="period" @change="loadReport" />

    <UsageSection
      :title="t('AI_SETTINGS.REPORT.SECTION_ADOPTION')"
      :description="t('AI_SETTINGS.REPORT.DESCRIPTION')"
    >
      <div class="grid gap-3 md:grid-cols-2">
        <MetricCard
          v-for="card in cards"
          :key="card.label"
          :label="card.label"
          :value="card.value"
          :hint="card.hint"
          :tone="card.tone"
        />
      </div>
    </UsageSection>

    <UsageSection :title="t('AI_SETTINGS.REPORT.PER_DAY')">
      <div class="p-4 rounded-xl border border-n-weak bg-n-solid-2">
        <div
          class="flex items-center justify-center h-60 px-2 overflow-hidden ps-8"
        >
          <BarChart
            v-if="days.length"
            :data="chartData"
            :aria-label="t('AI_SETTINGS.REPORT.PER_DAY')"
            :height="240"
            timeseries
          />
          <span v-else class="text-sm text-n-slate-10">
            {{ t('AI_SETTINGS.NO_DATA') }}
          </span>
        </div>
      </div>
    </UsageSection>

    <UsageSection :title="t('AI_SETTINGS.REPORT.PER_TEAM')">
      <div class="p-4 overflow-x-auto rounded-xl border border-n-weak bg-n-solid-2">
        <p v-if="!teams.length" class="text-sm text-n-slate-10">
          {{ t('AI_SETTINGS.NO_DATA') }}
        </p>
        <table v-else class="w-full text-sm">
          <thead>
            <tr class="text-left text-xs text-n-slate-11">
              <th class="py-2">{{ t('AI_SETTINGS.REPORT.COL_TEAM') }}</th>
              <th class="py-2 text-right">
                {{ t('AI_SETTINGS.REPORT.CONVERSATIONS') }}
              </th>
              <th class="py-2 text-right">
                {{ t('AI_SETTINGS.REPORT.WITH_AI') }}
              </th>
              <th class="py-2 w-1/4">{{ t('AI_SETTINGS.REPORT.COL_PCT_AI') }}</th>
              <th class="py-2 text-right">
                {{ t('AI_SETTINGS.REPORT.COL_VOTES') }}
              </th>
              <th class="py-2 text-right">
                {{ t('AI_SETTINGS.REPORT.PCT_HELPFUL') }}
              </th>
            </tr>
          </thead>
          <tbody>
            <tr
              v-for="row in teams"
              :key="row.team_id ?? 'none'"
              class="border-t border-n-weak"
            >
              <td
                class="py-2"
                :class="{ 'italic text-n-slate-11': !row.name }"
              >
                {{ row.label }}
              </td>
              <td class="py-2 text-right tabular-nums">
                {{ num(row.conversations) }}
              </td>
              <td class="py-2 text-right tabular-nums">
                {{ num(row.with_ai) }}
              </td>
              <td class="py-2">
                <div class="flex items-center gap-2">
                  <div class="flex-1 h-1.5 rounded-full bg-n-alpha-black2">
                    <div
                      class="h-full rounded-full bg-n-blue-9"
                      :style="{ width: `${Math.min(row.pct_ai, 100)}%` }"
                    />
                  </div>
                  <span class="w-12 text-right tabular-nums text-n-slate-11">
                    {{ percent(row.pct_ai) }}
                  </span>
                </div>
              </td>
              <td class="py-2 text-right tabular-nums">
                {{ num(row.votes) }}
              </td>
              <td class="py-2 text-right tabular-nums">
                {{ row.votes ? percent(row.pct_helpful) : '—' }}
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </UsageSection>
  </div>
</template>
