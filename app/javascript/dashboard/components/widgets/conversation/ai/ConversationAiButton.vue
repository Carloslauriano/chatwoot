<script setup>
import { useI18n } from 'vue-i18n';
import { useUISettings } from 'dashboard/composables/useUISettings';
import NextButton from 'dashboard/components-next/button/Button.vue';

const { t } = useI18n();
const { updateUISettings } = useUISettings();

// Abre o painel próprio de IA (mesmo mecanismo do Copilot).
const openPanel = () => {
  updateUISettings({
    is_contact_sidebar_open: false,
    is_copilot_panel_open: false,
    is_ai_panel_open: true,
  });
};
</script>

<template>
  <NextButton
    v-tooltip.bottom="t('CONVERSATION.AI_ANALYSIS.BUTTON_TOOLTIP')"
    icon="i-lucide-sparkles"
    :label="t('CONVERSATION.AI_ANALYSIS.BUTTON')"
    size="sm"
    variant="faded"
    color="slate"
    @click="openPanel"
  />
</template>
