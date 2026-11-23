<script setup>
import { computed } from 'vue';
import { useMapGetter } from 'dashboard/composables/store';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { useWindowSize } from '@vueuse/core';
import { vOnClickOutside } from '@vueuse/components';
import wootConstants from 'dashboard/constants/globals';
import Button from 'dashboard/components-next/button/Button.vue';
import AiAnalysisPanel from './AiAnalysisPanel.vue';

const { uiSettings, updateUISettings } = useUISettings();
const currentChat = useMapGetter('getSelectedChat');
const { width } = useWindowSize();

const isOpen = computed(
  () => !!uiSettings.value.is_ai_panel_open && !!currentChat.value?.id
);
const isSmallScreen = computed(
  () => width.value < wootConstants.SMALL_SCREEN_BREAKPOINT
);

const close = () => updateUISettings({ is_ai_panel_open: false });
const closeOnSmallScreen = () => {
  if (isSmallScreen.value && isOpen.value) close();
};
</script>

<template>
  <div
    v-if="isOpen"
    v-on-click-outside="closeOnSmallScreen"
    class="bg-n-surface-2 h-full overflow-hidden flex-col fixed top-0 end-0 z-40 w-full max-w-sm transition-transform duration-300 ease-in-out border-s border-n-weak shadow-lg md:shadow-none md:flex md:static md:w-80 md:min-w-80 2xl:w-[22.5rem] 2xl:min-w-[22.5rem]"
  >
    <div class="flex items-center justify-between px-4 py-3 shrink-0">
      <h3 class="text-heading-3 text-n-slate-12">
        {{ $t('CONVERSATION.AI_ANALYSIS.TITLE') }}
      </h3>
      <Button
        v-tooltip.bottom="$t('CONVERSATION.AI_ANALYSIS.CLOSE')"
        icon="i-lucide-x"
        ghost
        slate
        sm
        @click="close"
      />
    </div>
    <div class="flex-1 overflow-auto">
      <AiAnalysisPanel :conversation-id="currentChat.id" />
    </div>
  </div>
  <template v-else />
</template>
