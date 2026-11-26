<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import AiSettingsAPI from 'dashboard/api/aiSettings';
import BarChart from 'shared/components/charts/BarChart.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import PeriodFilter from './PeriodFilter.vue';
import MetricCard from './MetricCard.vue';
import UsageSection from './UsageSection.vue';
import {
  dayTimestamp,
  defaultPeriod,
  formatNumber,
  formatPercent,
  formatUsd,
} from './usageFormat';

const { t, locale } = useI18n();
const intlLocale = computed(() => locale.value.replace('_', '-'));
const num = value => formatNumber(value, intlLocale.value);
const percent = value => formatPercent(value, intlLocale.value);
const money = value => formatUsd(value, intlLocale.value);
const axisMoney = value => `$${Number(value || 0).toFixed(3)}`;

const period = ref(defaultPeriod());
const usage = ref(null);
const isLoading = ref(false);
const RECENT_OPTIONS = [20, 50, 100, 200];
const recentLimit = ref(20);
const openErrors = ref({});

const loadUsage = async () => {
  isLoading.value = true;
  try {
    const { data } = await AiSettingsAPI.usage({
      ...period.value,
      recent_limit: recentLimit.value,
    });
    usage.value = data;
    openErrors.value = {};
  } catch (error) {
    useAlert(t('AI_SETTINGS.LOAD_ERROR'));
  } finally {
    isLoading.value = false;
  }
};

const featureLabel = key => t(`AI_SETTINGS.FEATURES.${key}`, key);

const cards = computed(() => {
  const totals = usage.value?.totals || {};
  return [
    { label: t('AI_SETTINGS.TOTAL_COST'), value: money(totals.cost_usd) },
    { label: t('AI_SETTINGS.TOTAL_CALLS'), value: num(totals.calls) },
    { label: t('AI_SETTINGS.TOTAL_TOKENS'), value: num(totals.tokens) },
    { label: t('AI_SETTINGS.CACHE_RATE'), value: percent(totals.cache_rate) },
    {
      label: t('AI_SETTINGS.ERRORS'),
      value: num(totals.errors),
      tone: totals.errors ? 'danger' : 'default',
    },
  ];
});

const feedback = computed(() => usage.value?.feedback || {});
const feedbackCards = computed(() => {
  const f = feedback.value;
  return [
    {
      label: t('AI_SETTINGS.FEEDBACK.VOTED'),
      value: percent(f.pct_voted),
      hint: t('AI_SETTINGS.FEEDBACK.VOTED_HINT', {
        voted: num(f.voted),
        analyzed: num(f.analyzed),
      }),
    },
    {
      label: t('AI_SETTINGS.FEEDBACK.HELPFUL'),
      value: t('AI_SETTINGS.FEEDBACK.HELPFUL_VALUE', {
        helpful: num(f.helpful),
        votes: num(f.votes),
      }),
      hint: t('AI_SETTINGS.FEEDBACK.HELPFUL_HINT', {
        pct: percent(f.pct_helpful),
        notHelpful: num(f.not_helpful),
      }),
      tone: f.votes ? 'success' : 'default',
    },
  ];
});

const chartData = computed(() => ({
  categories: Object.keys(usage.value?.by_day || {}),
  series: [
    {
      id: 'cost',
      label: t('AI_SETTINGS.TOTAL_COST'),
      color: 'rgb(var(--blue-9))',
      data: Object.entries(usage.value?.by_day || {}).map(([day, v]) => ({
        timestamp: dayTimestamp(day),
        value: v.cost_usd,
      })),
    },
  ],
}));

// Ranking com barra proporcional ao custo (às chamadas só se nada tiver custo), sempre na mesma escala.
const ranking = (map, labelFn = k => k) => {
  const rows = Object.entries(map || {}).map(([k, v]) => ({
    name: labelFn(k),
    ...v,
  }));
  const byCost = rows.some(r => r.cost_usd > 0);
  const metric = r => (byCost ? r.cost_usd : r.calls);
  const max = Math.max(...rows.map(metric), 0) || 1;
  return rows
    .map(r => ({ ...r, pct: Math.round((metric(r) / max) * 100) }))
    .sort((x, y) => y.pct - x.pct || y.calls - x.calls);
};

const rankings = computed(() => [
  {
    title: t('AI_SETTINGS.BY_FEATURE'),
    rows: ranking(usage.value?.by_feature, featureLabel),
  },
  {
    title: t('AI_SETTINGS.BY_MODEL'),
    rows: ranking(usage.value?.by_model, k => k || t('AI_SETTINGS.NO_MODEL')),
  },
  {
    title: t('AI_SETTINGS.BY_USER'),
    rows: ranking(
      Object.fromEntries(
        (usage.value?.by_user || []).map(u => [u.name || u.user_id, u])
      )
    ),
  },
]);

const time = iso8601 => new Date(iso8601).toLocaleString(intlLocale.value);

onMounted(loadUsage);
</script>

<template>
  <div class="flex flex-col gap-8" :class="{ 'opacity-60': isLoading }">
    <PeriodFilter v-model="period" @change="loadUsage" />

    <UsageSection :title="t('AI_SETTINGS.SECTION_SUMMARY')">
      <div class="grid grid-cols-2 gap-3 md:grid-cols-5">
        <MetricCard
          v-for="card in cards"
          :key="card.label"
          :label="card.label"
          :value="card.value"
          :tone="card.tone"
        />
      </div>
    </UsageSection>

    <UsageSection
      :title="t('AI_SETTINGS.FEEDBACK.TITLE')"
      :description="t('AI_SETTINGS.FEEDBACK.DESCRIPTION')"
    >
      <div class="grid gap-3 md:grid-cols-2">
        <MetricCard
          v-for="card in feedbackCards"
          :key="card.label"
          :label="card.label"
          :value="card.value"
          :hint="card.hint"
          :tone="card.tone"
        />
      </div>
    </UsageSection>

    <UsageSection :title="t('AI_SETTINGS.COST_PER_DAY')">
      <div class="p-4 rounded-xl border border-n-weak bg-n-solid-2">
        <div
          class="flex items-center justify-center h-60 px-2 overflow-hidden ps-8"
        >
          <BarChart
            v-if="chartData.series[0].data.length"
            :data="chartData"
            :aria-label="t('AI_SETTINGS.COST_PER_DAY')"
            :format-value="axisMoney"
            :height="240"
            timeseries
          />
          <span v-else class="text-sm text-n-slate-10">
            {{ t('AI_SETTINGS.NO_DATA') }}
          </span>
        </div>
      </div>
    </UsageSection>

    <UsageSection :title="t('AI_SETTINGS.SECTION_BREAKDOWN')">
      <div class="grid gap-4 md:grid-cols-3">
        <div
          v-for="group in rankings"
          :key="group.title"
          class="p-4 rounded-xl border border-n-weak bg-n-solid-2"
        >
          <h4 class="mb-3 text-sm font-medium text-n-slate-12">
            {{ group.title }}
          </h4>
          <p v-if="!group.rows.length" class="text-sm text-n-slate-10">
            {{ t('AI_SETTINGS.NO_DATA') }}
          </p>
          <div v-for="row in group.rows" :key="row.name" class="mb-3">
            <div class="flex justify-between gap-2 text-sm text-n-slate-12">
              <span class="truncate" :title="row.name">{{ row.name }}</span>
              <span class="text-n-slate-11 shrink-0 tabular-nums">
                {{ t('AI_SETTINGS.CALLS_COUNT', { count: num(row.calls) }) }}
                · {{ money(row.cost_usd) }}
              </span>
            </div>
            <div class="h-1.5 mt-1 rounded-full bg-n-alpha-black2">
              <div
                class="h-full rounded-full bg-n-blue-9"
                :style="{ width: `${row.pct}%` }"
              />
            </div>
          </div>
        </div>
      </div>
    </UsageSection>

    <UsageSection :title="t('AI_SETTINGS.RECENT')">
      <template #actions>
        <label class="flex items-center gap-2 text-xs text-n-slate-11">
          {{ t('AI_SETTINGS.RECENT_SHOW') }}
          <select
            v-model.number="recentLimit"
            class="!mb-0 !w-auto"
            @change="loadUsage"
          >
            <option v-for="n in RECENT_OPTIONS" :key="n" :value="n">
              {{ n }}
            </option>
          </select>
        </label>
      </template>
      <div class="p-4 overflow-x-auto rounded-xl border border-n-weak bg-n-solid-2">
        <p v-if="!usage?.recent?.length" class="text-sm text-n-slate-10">
          {{ t('AI_SETTINGS.NO_DATA') }}
        </p>
        <table v-else class="w-full text-sm">
          <thead>
            <tr class="text-left text-xs text-n-slate-11">
              <th class="py-2">{{ t('AI_SETTINGS.COL_WHEN') }}</th>
              <th class="py-2">{{ t('AI_SETTINGS.COL_FEATURE') }}</th>
              <th class="py-2">{{ t('AI_SETTINGS.COL_QUERY') }}</th>
              <th class="py-2 text-right">
                {{ t('AI_SETTINGS.COL_RESULTS') }}
              </th>
              <th class="py-2 text-right">{{ t('AI_SETTINGS.COL_TIME') }}</th>
              <th class="py-2 text-right">{{ t('AI_SETTINGS.COL_COST') }}</th>
              <th />
            </tr>
          </thead>
          <tbody>
            <template v-for="(row, i) in usage.recent" :key="i">
              <tr
                class="border-t border-n-weak"
                :class="{ 'text-n-ruby-11': row.status === 'error' }"
              >
                <td class="py-2 whitespace-nowrap">{{ time(row.at) }}</td>
                <td class="py-2">{{ featureLabel(row.feature) }}</td>
                <td class="max-w-xs py-2 truncate" :title="row.query">
                  {{ row.query }}
                </td>
                <td class="py-2 text-right tabular-nums">
                  {{ row.results ?? '—' }}
                </td>
                <td class="py-2 text-right tabular-nums">
                  {{ row.duration_ms ? `${num(row.duration_ms)} ms` : '—' }}
                </td>
                <td class="py-2 text-right tabular-nums">
                  {{ money(row.cost_usd) }}
                </td>
                <td class="py-2 text-right">
                  <Button
                    v-if="row.status === 'error'"
                    v-tooltip.top="t('AI_SETTINGS.ERROR_DETAILS')"
                    icon="i-lucide-info"
                    size="xs"
                    variant="ghost"
                    color="ruby"
                    @click="openErrors[i] = !openErrors[i]"
                  />
                </td>
              </tr>
              <tr v-if="openErrors[i]">
                <td
                  colspan="7"
                  class="p-2 text-xs whitespace-pre-wrap rounded bg-n-ruby-3 text-n-ruby-11"
                >
                  {{ row.error || t('AI_SETTINGS.ERROR_UNKNOWN') }}
                </td>
              </tr>
            </template>
          </tbody>
        </table>
      </div>
    </UsageSection>
  </div>
</template>
