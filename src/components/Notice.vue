<script setup lang="ts">
withDefaults(defineProps<{ kind?: 'error' | 'info' | 'success' }>(), { kind: 'info' })
</script>

<template>
  <p class="rounded-field border px-4 py-3 text-[0.9375rem]" :role="kind === 'error' ? 'alert' : 'status'"
    :class="{ error: 'border-error/40 bg-error/8', info: 'border-base-300 bg-base-200', success: 'border-success/40 bg-success/10' }[kind]">
    <slot />
  </p>
</template>
