<script setup>
import { computed, onMounted, reactive, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import AiSettingsAPI from 'dashboard/api/aiSettings';
import BarChart from 'shared/components/charts/BarChart.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsLayout from '../SettingsLayout.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import McpTab from './McpTab.vue';

const { t } = useI18n();

const tab = ref('usage');
const isLoading = ref(true);
const isSaving = ref(false);
const isTesting = ref(false);
const saved = ref({});
const defaults = ref({});
const form = reactive({
  api_key: '',
  base_url: '',
  audio_model: '',
  vision_model: '',
  analysis_model: '',
  forum_enabled: true,
  audio_model_auto: false,
  vision_model_auto: false,
  analysis_model_auto: false,
});

const iso = d => d.toISOString().slice(0, 10);
const period = reactive({
  since: iso(new Date(Date.now() - 29 * 24 * 3600 * 1000)),
  until: iso(new Date()),
});
const usage = ref(null);
const modelFields = computed(() => [
  { key: 'audio', label: t('AI_SETTINGS.AUDIO_MODEL') },
  { key: 'vision', label: t('AI_SETTINGS.VISION_MODEL') },
  { key: 'analysis', label: t('AI_SETTINGS.ANALYSIS_MODEL') },
]);
const RECENT_OPTIONS = [20, 50, 100, 200];
const recentLimit = ref(20);
const openErrors = ref({});

const loadConfig = async () => {
  isLoading.value = true;
  try {
    const { data } = await AiSettingsAPI.get();
    saved.value = data;
    defaults.value = data.defaults || {};
    Object.assign(form, {
      base_url: data.base_url || '',
      audio_model: data.audio_model || '',
      vision_model: data.vision_model || '',
      analysis_model: data.analysis_model || '',
      forum_enabled: data.forum_enabled !== false,
      audio_model_auto: !!data.audio_model_auto,
      vision_model_auto: !!data.vision_model_auto,
      analysis_model_auto: !!data.analysis_model_auto,
    });
  } catch (error) {
    useAlert(error?.response?.data?.error || t('AI_SETTINGS.LOAD_ERROR'));
  } finally {
    isLoading.value = false;
  }
};

const save = async () => {
  isSaving.value = true;
  try {
    const { data } = await AiSettingsAPI.save({ ...form });
    saved.value = data;
    form.api_key = '';
    useAlert(t('AI_SETTINGS.SAVED'));
  } catch (error) {
    useAlert(error?.response?.data?.error || t('AI_SETTINGS.SAVE_ERROR'));
  } finally {
    isSaving.value = false;
  }
};

const testConnection = async () => {
  isTesting.value = true;
  try {
    await AiSettingsAPI.test();
    useAlert(t('AI_SETTINGS.TEST_OK'));
  } catch (error) {
    useAlert(error?.response?.data?.error || t('AI_SETTINGS.TEST_FAIL'));
  } finally {
    isTesting.value = false;
  }
};

const loadUsage = async () => {
  try {
    const { data } = await AiSettingsAPI.usage({
      ...period,
      recent_limit: recentLimit.value,
    });
    usage.value = data;
    openErrors.value = {};
  } catch (error) {
    useAlert(t('AI_SETTINGS.LOAD_ERROR'));
  }
};

const money = value => `US$ ${Number(value || 0).toFixed(4)}`;
const axisMoney = value => `$${Number(value || 0).toFixed(3)}`;
const featureLabel = key => t(`AI_SETTINGS.FEATURES.${key}`, key);

const cards = computed(() => {
  const totals = usage.value?.totals || {};
  return [
    { label: t('AI_SETTINGS.TOTAL_COST'), value: money(totals.cost_usd) },
    { label: t('AI_SETTINGS.TOTAL_CALLS'), value: totals.calls ?? 0 },
    {
      label: t('AI_SETTINGS.TOTAL_TOKENS'),
      value: Number(totals.tokens ?? 0).toLocaleString(),
    },
    { label: t('AI_SETTINGS.CACHE_RATE'), value: `${totals.cache_rate ?? 0}%` },
    { label: t('AI_SETTINGS.ERRORS'), value: totals.errors ?? 0 },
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
        timestamp: Math.floor(new Date(`${day}T12:00:00`).getTime() / 1000),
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

const time = iso8601 => new Date(iso8601).toLocaleString();

onMounted(() => {
  loadUsage();
  loadConfig();
});
</script>

<template>
  <SettingsLayout :is-loading="isLoading" :no-records-found="false">
    <template #header>
      <BaseSettingsHeader
        :title="t('AI_SETTINGS.HEADER')"
        :description="t('AI_SETTINGS.DESCRIPTION')"
      />
    </template>
    <template #body>
      <div class="flex gap-2 mb-4">
        <Button
          :label="t('AI_SETTINGS.TAB_USAGE')"
          size="sm"
          :variant="tab === 'usage' ? 'solid' : 'faded'"
          @click="tab = 'usage'"
        />
        <Button
          :label="t('AI_SETTINGS.TAB_MCP')"
          size="sm"
          :variant="tab === 'mcp' ? 'solid' : 'faded'"
          @click="tab = 'mcp'"
        />
        <Button
          :label="t('AI_SETTINGS.TAB_CONFIG')"
          size="sm"
          :variant="tab === 'config' ? 'solid' : 'faded'"
          @click="tab = 'config'"
        />
      </div>

      <div v-if="tab === 'usage'" class="flex flex-col gap-6">
        <div class="flex items-end gap-3">
          <label class="flex flex-col gap-1">
            <span class="text-xs">{{ t('AI_SETTINGS.USAGE_SINCE') }}</span>
            <input
              v-model="period.since"
              type="date"
              class="!mb-0"
              @change="loadUsage"
            />
          </label>
          <label class="flex flex-col gap-1">
            <span class="text-xs">{{ t('AI_SETTINGS.USAGE_UNTIL') }}</span>
            <input
              v-model="period.until"
              type="date"
              class="!mb-0"
              @change="loadUsage"
            />
          </label>
        </div>

        <div class="grid grid-cols-2 gap-3 md:grid-cols-5">
          <div
            v-for="card in cards"
            :key="card.label"
            class="p-4 rounded-xl border border-n-weak bg-n-solid-2"
          >
            <div class="text-xs text-n-slate-11">{{ card.label }}</div>
            <div class="mt-1 text-xl font-medium text-n-slate-12">
              {{ card.value }}
            </div>
          </div>
        </div>

        <div class="p-4 rounded-xl border border-n-weak bg-n-solid-2">
          <h4 class="mb-2 text-heading-3 text-n-slate-12">
            {{ t('AI_SETTINGS.COST_PER_DAY') }}
          </h4>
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

        <div class="grid gap-4 md:grid-cols-3">
          <div
            v-for="group in rankings"
            :key="group.title"
            class="p-4 rounded-xl border border-n-weak bg-n-solid-2"
          >
            <h4 class="mb-3 text-heading-3 text-n-slate-12">
              {{ group.title }}
            </h4>
            <p v-if="!group.rows.length" class="text-sm text-n-slate-10">
              {{ t('AI_SETTINGS.NO_DATA') }}
            </p>
            <div v-for="row in group.rows" :key="row.name" class="mb-3">
              <div class="flex justify-between text-sm text-n-slate-12">
                <span class="truncate">{{ row.name }}</span>
                <span class="text-n-slate-11 shrink-0 ltr:ml-2 rtl:mr-2">
                  {{ row.calls }} · {{ money(row.cost_usd) }}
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

        <div class="p-4 rounded-xl border border-n-weak bg-n-solid-2">
          <div class="flex items-center justify-between mb-3">
            <h4 class="text-heading-3 text-n-slate-12">
              {{ t('AI_SETTINGS.RECENT') }}
            </h4>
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
          </div>
          <p v-if="!usage?.recent?.length" class="text-sm text-n-slate-10">
            {{ t('AI_SETTINGS.NO_DATA') }}
          </p>
          <table v-else class="w-full text-sm">
            <thead>
              <tr class="text-left text-n-slate-11">
                <th>{{ t('AI_SETTINGS.COL_WHEN') }}</th>
                <th>{{ t('AI_SETTINGS.COL_FEATURE') }}</th>
                <th>{{ t('AI_SETTINGS.COL_QUERY') }}</th>
                <th>{{ t('AI_SETTINGS.COL_RESULTS') }}</th>
                <th>{{ t('AI_SETTINGS.COL_TIME') }}</th>
                <th>{{ t('AI_SETTINGS.COL_COST') }}</th>
                <th />
              </tr>
            </thead>
            <tbody>
              <template v-for="(row, i) in usage.recent" :key="i">
                <tr :class="{ 'text-n-ruby-11': row.status === 'error' }">
                  <td class="whitespace-nowrap">{{ time(row.at) }}</td>
                  <td>{{ featureLabel(row.feature) }}</td>
                  <td class="max-w-xs truncate" :title="row.query">
                    {{ row.query }}
                  </td>
                  <td>{{ row.results ?? '—' }}</td>
                  <td>{{ row.duration_ms ? `${row.duration_ms} ms` : '—' }}</td>
                  <td>{{ money(row.cost_usd) }}</td>
                  <td>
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
      </div>

      <McpTab v-else-if="tab === 'mcp'" />

      <form v-else class="flex flex-col gap-4 max-w-xl" @submit.prevent="save">
        <label class="flex flex-col gap-1">
          <span>{{ t('AI_SETTINGS.API_KEY') }}</span>
          <input
            v-model="form.api_key"
            type="password"
            autocomplete="off"
            class="!mb-0"
            :placeholder="t('AI_SETTINGS.API_KEY_PLACEHOLDER')"
          />
          <span v-if="saved.api_key_masked" class="text-xs text-n-slate-11">
            {{
              t('AI_SETTINGS.API_KEY_HINT', { masked: saved.api_key_masked })
            }}
          </span>
        </label>
        <label class="flex flex-col gap-1">
          <span>{{ t('AI_SETTINGS.BASE_URL') }}</span>
          <input
            v-model="form.base_url"
            type="text"
            class="!mb-0"
            :placeholder="defaults.base_url"
          />
          <span class="text-xs text-n-slate-11">
            {{ t('AI_SETTINGS.DEFAULT_HINT', { value: defaults.base_url }) }}
          </span>
        </label>
        <div
          v-for="field in modelFields"
          :key="field.key"
          class="flex flex-col gap-1"
        >
          <span>{{ field.label }}</span>
          <input
            v-model="form[`${field.key}_model`]"
            type="text"
            class="!mb-0"
            :disabled="form[`${field.key}_model_auto`]"
            :placeholder="defaults[`${field.key}_model`]"
          />
          <label class="flex items-center gap-2 text-xs text-n-slate-11">
            <input
              v-model="form[`${field.key}_model_auto`]"
              type="checkbox"
              class="!mb-0 size-3.5"
            />
            {{ t('AI_SETTINGS.MODEL_AUTO') }}
          </label>
          <span class="text-xs text-n-slate-11">
            {{
              form[`${field.key}_model_auto`]
                ? t('AI_SETTINGS.MODEL_AUTO_ON', { value: saved.auto_model })
                : t('AI_SETTINGS.DEFAULT_HINT', {
                    value: defaults[`${field.key}_model`],
                  })
            }}
          </span>
        </div>
        <label class="flex items-start gap-2">
          <input
            v-model="form.forum_enabled"
            type="checkbox"
            class="mt-1 !mb-0 size-4"
          />
          <span class="flex flex-col">
            <span>{{ t('AI_SETTINGS.FORUM_ENABLED') }}</span>
            <span class="text-xs text-n-slate-11">
              {{ t('AI_SETTINGS.FORUM_HINT') }}
            </span>
          </span>
        </label>
        <div class="flex gap-2">
          <Button
            type="submit"
            :label="t('AI_SETTINGS.SAVE')"
            :is-loading="isSaving"
          />
          <Button
            type="button"
            variant="faded"
            :label="t('AI_SETTINGS.TEST')"
            :is-loading="isTesting"
            @click="testConnection"
          />
        </div>
      </form>
    </template>
  </SettingsLayout>
</template>
