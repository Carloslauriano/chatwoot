<script setup>
import { onMounted, reactive, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import AiMcpServersAPI from 'dashboard/api/aiMcpServers';
import Button from 'dashboard/components-next/button/Button.vue';

const { t } = useI18n();

const servers = ref([]);
const editingId = ref(null);
const testingId = ref(null);
const isSaving = ref(false);
const form = reactive({ name: '', url: '', auth_token: '' });

const load = async () => {
  try {
    const { data } = await AiMcpServersAPI.get();
    servers.value = data;
  } catch (error) {
    useAlert(t('AI_SETTINGS.LOAD_ERROR'));
  }
};

const reset = () => {
  editingId.value = null;
  Object.assign(form, { name: '', url: '', auth_token: '' });
};

const edit = server => {
  editingId.value = server.id;
  Object.assign(form, { name: server.name, url: server.url, auth_token: '' });
};

const save = async () => {
  isSaving.value = true;
  try {
    if (editingId.value) {
      await AiMcpServersAPI.update(editingId.value, { ...form });
    } else {
      await AiMcpServersAPI.create({ ...form });
    }
    reset();
    await load();
  } catch (error) {
    useAlert(
      error?.response?.data?.message ||
        error?.response?.data?.error ||
        t('AI_SETTINGS.SAVE_ERROR')
    );
  } finally {
    isSaving.value = false;
  }
};

const toggle = async server => {
  await AiMcpServersAPI.update(server.id, { enabled: !server.enabled });
  await load();
};

const remove = async server => {
  await AiMcpServersAPI.delete(server.id);
  if (editingId.value === server.id) reset();
  await load();
};

const test = async server => {
  testingId.value = server.id;
  try {
    await AiMcpServersAPI.test(server.id);
    useAlert(t('AI_SETTINGS.MCP_TEST_OK'));
  } catch (error) {
    useAlert(error?.response?.data?.error || t('AI_SETTINGS.TEST_FAIL'));
  } finally {
    testingId.value = null;
    await load();
  }
};

const statusClass = server => {
  if (server.last_status === 'ok') return 'bg-n-teal-9';
  if (server.last_status === 'error') return 'bg-n-ruby-9';
  return 'bg-n-slate-8';
};

onMounted(load);
</script>

<template>
  <div class="flex flex-col gap-4 max-w-3xl">
    <p class="text-sm text-n-slate-11">{{ t('AI_SETTINGS.MCP_HINT') }}</p>

    <p v-if="!servers.length" class="text-sm text-n-slate-10">
      {{ t('AI_SETTINGS.MCP_EMPTY') }}
    </p>
    <div
      v-for="server in servers"
      :key="server.id"
      class="flex items-center justify-between gap-3 p-3 rounded-xl border border-n-weak bg-n-solid-2"
      :class="{ 'opacity-60': !server.enabled }"
    >
      <div class="flex items-center min-w-0 gap-3">
        <span
          class="size-2.5 rounded-full shrink-0"
          :class="statusClass(server)"
          :title="server.last_error || server.last_status || ''"
        />
        <div class="min-w-0">
          <div class="text-sm font-medium truncate text-n-slate-12">
            {{ server.name }}
          </div>
          <div class="text-xs truncate text-n-slate-11">{{ server.url }}</div>
          <div v-if="server.last_error" class="text-xs text-n-ruby-11">
            {{ server.last_error }}
          </div>
          <div v-else-if="server.tools_count != null" class="text-xs">
            {{ t('AI_SETTINGS.MCP_TOOLS', { count: server.tools_count }) }}
          </div>
        </div>
      </div>
      <div class="flex gap-1 shrink-0">
        <Button
          :label="t('AI_SETTINGS.TEST')"
          size="xs"
          variant="faded"
          color="slate"
          :is-loading="testingId === server.id"
          @click="test(server)"
        />
        <Button
          :label="
            server.enabled
              ? t('AI_SETTINGS.MCP_DISABLE')
              : t('AI_SETTINGS.MCP_ENABLE')
          "
          size="xs"
          variant="faded"
          color="slate"
          @click="toggle(server)"
        />
        <Button
          icon="i-lucide-pencil"
          size="xs"
          variant="faded"
          color="slate"
          @click="edit(server)"
        />
        <Button
          icon="i-lucide-trash-2"
          size="xs"
          variant="faded"
          color="ruby"
          @click="remove(server)"
        />
      </div>
    </div>

    <form
      class="flex flex-col gap-3 p-4 rounded-xl border border-n-weak bg-n-solid-2"
      @submit.prevent="save"
    >
      <h4 class="text-heading-3 text-n-slate-12">
        {{ editingId ? t('AI_SETTINGS.MCP_EDIT') : t('AI_SETTINGS.MCP_ADD') }}
      </h4>
      <input
        v-model="form.name"
        type="text"
        class="!mb-0"
        :placeholder="t('AI_SETTINGS.MCP_NAME')"
      />
      <input
        v-model="form.url"
        type="url"
        class="!mb-0"
        :placeholder="t('AI_SETTINGS.MCP_URL')"
      />
      <input
        v-model="form.auth_token"
        type="password"
        autocomplete="off"
        class="!mb-0"
        :placeholder="
          editingId
            ? t('AI_SETTINGS.MCP_TOKEN_KEEP')
            : t('AI_SETTINGS.MCP_TOKEN')
        "
      />
      <div class="flex gap-2">
        <Button
          type="submit"
          :label="t('AI_SETTINGS.SAVE')"
          :is-loading="isSaving"
        />
        <Button
          v-if="editingId"
          type="button"
          variant="faded"
          color="slate"
          :label="t('AI_SETTINGS.CANCEL')"
          @click="reset"
        />
      </div>
    </form>
  </div>
</template>
