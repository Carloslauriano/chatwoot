<script setup>
import { computed, onMounted, reactive, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import AiSettingsAPI from 'dashboard/api/aiSettings';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsLayout from '../SettingsLayout.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import TabBar from 'dashboard/components-next/tabbar/TabBar.vue';
import McpTab from './McpTab.vue';
import UsageTab from './UsageTab.vue';
import ReportTab from './ReportTab.vue';

const { t } = useI18n();

const TAB_KEYS = ['usage', 'report', 'mcp', 'config'];
const tab = ref('usage');
const tabs = computed(() => [
  { key: 'usage', label: t('AI_SETTINGS.TAB_USAGE') },
  { key: 'report', label: t('AI_SETTINGS.TAB_REPORT') },
  { key: 'mcp', label: t('AI_SETTINGS.TAB_MCP') },
  { key: 'config', label: t('AI_SETTINGS.TAB_CONFIG') },
]);
const activeTabIndex = computed(() => TAB_KEYS.indexOf(tab.value));
const onTabChanged = selected => {
  tab.value = selected.key;
};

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
  auto_analysis: true,
  audio_model_auto: false,
  vision_model_auto: false,
  analysis_model_auto: false,
});

const modelFields = computed(() => [
  { key: 'audio', label: t('AI_SETTINGS.AUDIO_MODEL') },
  { key: 'vision', label: t('AI_SETTINGS.VISION_MODEL') },
  { key: 'analysis', label: t('AI_SETTINGS.ANALYSIS_MODEL') },
]);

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
      auto_analysis: data.auto_analysis !== false,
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

onMounted(loadConfig);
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
      <TabBar
        class="mb-6"
        :tabs="tabs"
        :initial-active-tab="activeTabIndex"
        @tab-changed="onTabChanged"
      />

      <UsageTab v-if="tab === 'usage'" />

      <ReportTab v-else-if="tab === 'report'" />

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
        <label class="flex items-start gap-2">
          <input
            v-model="form.auto_analysis"
            type="checkbox"
            class="mt-1 !mb-0 size-4"
          />
          <span class="flex flex-col">
            <span>{{ t('AI_SETTINGS.AUTO_ANALYSIS') }}</span>
            <span class="text-xs text-n-slate-11">
              {{ t('AI_SETTINGS.AUTO_ANALYSIS_HINT') }}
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
