<script setup>
defineProps({
  label: { type: String, required: true },
  value: { type: [String, Number], required: true },
  hint: { type: String, default: '' },
  tone: { type: String, default: 'default' },
});
</script>

<template>
  <div class="p-4 rounded-xl border border-n-weak bg-n-solid-2">
    <div class="text-xs text-n-slate-11">{{ label }}</div>
    <div
      class="mt-1 text-xl font-medium tabular-nums"
      :class="{
        'text-n-slate-12': tone === 'default',
        'text-n-ruby-11': tone === 'danger',
        'text-n-teal-11': tone === 'success',
      }"
    >
      {{ value }}
    </div>
    <div v-if="hint" class="mt-1 text-xs text-n-slate-11">{{ hint }}</div>
  </div>
</template>
