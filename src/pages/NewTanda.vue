<script setup lang="ts">
import { computed, ref } from 'vue'
import { useRouter } from 'vue-router'
import DatesTable from '../components/DatesTable.vue'
import Notice from '../components/Notice.vue'
import TermsCheck from '../components/TermsCheck.vue'
import { rpc } from '../lib/api'
import { FREQUENCY, days, pesos, today } from '../lib/format'
import { useAsync } from '../lib/useAsync'

const props = defineProps<{ id: string }>()
const router = useRouter()
const name = ref('')
const amount = ref<number | ''>(100)
const size = ref(6)
const frequency = ref('weekly')
const start = ref(today())
const grace = ref(3)
const accept = ref(false)

const cents = computed(() => Math.round(Number(amount.value || 0) * 100))
const half = computed(() => ((size.value - 2) / 2) * cents.value)
const { busy, error, run } = useAsync()
const submit = () => run(async () => {
  const id = await rpc('create_tanda', {
    p_network: props.id, p_name: name.value, p_contribution_cents: cents.value, p_size: size.value,
    p_frequency: frequency.value, p_start_date: start.value, p_accept_terms: accept.value, p_grace_days: grace.value,
  })
  await router.replace({ name: 'tanda', params: { id } })
})
</script>

<template>
  <h1 class="text-3xl font-extrabold">Organizar una tanda</h1>
  <form class="mt-6 grid items-start gap-6 md:grid-cols-[1.2fr_1fr]" @submit.prevent="submit">
    <div class="grid gap-4 sm:grid-cols-2">
      <label class="field sm:col-span-2"><span>Nombre</span>
        <input v-model="name" class="input" required minlength="2" maxlength="60" placeholder="Tanda de enero" />
      </label>
      <label class="field"><span>Cuota por ronda</span>
        <input v-model.number="amount" class="input" type="number" inputmode="decimal" min="0.01" max="2000" step="0.01" required />
        <small>En pesos. Nivel 1: hasta $200.</small>
      </label>
      <label class="field"><span>Personas</span>
        <select v-model.number="size" class="select"><option v-for="n in 9" :key="n" :value="n * 2 + 2">{{ n * 2 + 2 }}</option></select>
        <small>Siempre par: en cada ronda cobran dos.</small>
      </label>
      <label class="field"><span>Cada cuánto</span>
        <select v-model="frequency" class="select"><option v-for="(label, key) in FREQUENCY" :key="key" :value="key">{{ label }}</option></select>
        <small>Quincena: el 15 y el último día del mes.</small>
      </label>
      <label class="field"><span>Primera ronda</span>
        <input v-model="start" class="input" type="date" :min="today()" required />
      </label>
      <label class="field sm:col-span-2"><span>Días de gracia</span>
        <select v-model.number="grace" class="select"><option v-for="n in [1, 3, 5, 7]" :key="n" :value="n">{{ days(n) }}</option></select>
        <small>Quien se atrasa no cobra hasta pagar. Si pasan estos días, queda fuera de la tanda.</small>
      </label>
      <section class="sm:col-span-2">
        <h2 class="text-lg font-bold">Fechas</h2>
        <DatesTable :start="start" :frequency="frequency" :size="size" :grace="grace" class="mt-1" />
      </section>
      <TermsCheck v-model="accept" class="sm:col-span-2" />
      <Notice v-if="error" kind="error" class="sm:col-span-2">{{ error }}</Notice>
      <button class="btn btn-secondary sm:justify-self-start" :disabled="busy">Crear tanda</button>
    </div>
    <aside class="rounded-box bg-primary p-6 text-primary-content" aria-live="polite">
      <h2 class="text-lg font-bold">Cada persona</h2>
      <dl class="mt-4 grid gap-4">
        <div><dt class="text-sm">Paga {{ size - 2 }} veces</dt><dd class="money text-2xl font-bold">{{ pesos(cents) }}</dd></div>
        <div><dt class="text-sm">Recibe dos veces, con {{ size / 2 }} rondas de diferencia</dt><dd class="money text-2xl font-bold text-accent">{{ pesos(half) }}</dd></div>
        <div><dt class="text-sm">En total paga y recibe lo mismo</dt><dd class="money text-2xl font-bold">{{ pesos(half * 2) }}</dd></div>
      </dl>
    </aside>
  </form>
</template>
