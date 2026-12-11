<script setup lang="ts">
// The calendar of a tanda, shown before anyone accepts. The dates come from the
// same database function that creates the payments.
import { ref, watch } from 'vue'
import Notice from './Notice.vue'
import { errorText, rpc } from '../lib/api'
import { addDays, shortDate } from '../lib/format'

const props = defineProps<{ start: string; frequency: string; size: number; grace: number }>()
const dates = ref<{ round: number; due_date: string }[]>([])
const error = ref('')
let last = 0
watch(() => [props.start, props.frequency, props.size], async () => {
  if (!props.start) return
  const call = ++last
  try {
    const result = await rpc('tanda_dates', { p_start: props.start, p_frequency: props.frequency, p_size: props.size })
    if (call !== last) return
    dates.value = result
    error.value = ''
  } catch (e) {
    if (call === last) error.value = errorText(e)
  }
}, { immediate: true })
</script>

<template>
  <Notice v-if="error" kind="error">{{ error }}</Notice>
  <table v-else class="w-full text-left text-[0.9375rem]">
    <thead><tr class="border-b border-base-300 text-sm"><th class="py-2 pr-2">Ronda</th><th class="py-2 pr-2">Pagar a tiempo</th><th class="py-2">Último día</th></tr></thead>
    <tbody>
      <tr v-for="d in dates" :key="d.round" class="border-b border-base-300 last:border-0">
        <td class="py-1.5 pr-2">{{ d.round }}</td>
        <td class="py-1.5 pr-2 font-semibold">{{ shortDate(d.due_date) }}</td>
        <td class="py-1.5">{{ shortDate(addDays(d.due_date, grace)) }}</td>
      </tr>
    </tbody>
  </table>
</template>
