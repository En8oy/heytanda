<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref } from 'vue'
import QrcodeVue from 'qrcode.vue'
import Notice from '../components/Notice.vue'
import { api, AppError, read, type Charge } from '../lib/api'
import { addDays, pesos, shortDate } from '../lib/format'
import { supabase } from '../lib/supabase'
import { useAsync } from '../lib/useAsync'

const props = defineProps<{ id: string }>()
const loadPayment = () => read(supabase.from('payments')
  .select('folio, amount_cents, due_date, status, kind, tanda_id, payee:profiles!payments_payee_id_fkey(full_name), tandas(name, grace_days)')
  .eq('id', props.id).maybeSingle())
const payment = ref<Awaited<ReturnType<typeof loadPayment>> | null>(null)
const charge = ref<Charge | null>(null)
const now = ref(Date.now())
const { busy, error, run } = useAsync()
const isPaid = computed(() => payment.value?.status === 'paid')
const isOpen = computed(() => payment.value?.status === 'pending' || payment.value?.status === 'late')
const secondsLeft = computed(() => (charge.value ? Math.max(0, Math.floor((Date.parse(charge.value.expires_at) - now.value) / 1000)) : 0))
const clock = computed(() => `${Math.floor(secondsLeft.value / 60)}:${String(secondsLeft.value % 60).padStart(2, '0')}`)

async function load() {
  const p = await loadPayment()
  if (!p) throw new AppError('PAYMENT_NOT_FOUND')
  payment.value = p
}
const ask = (channel: 'qr' | 'push') => run(async () => { charge.value = await api.createCharge(props.id, channel) })
const simulate = () => run(async () => { await api.simulatePayment(charge.value!.id); await load() })

// Asks the server every 5 s while a charge is alive, in case Pey's notice gets lost.
let checking = false
let ticks = 0
async function tick() {
  now.value = Date.now()
  if (!charge.value || isPaid.value || checking || ++ticks % 5) return
  // Two more minutes after it expires: the bank may confirm at the last second.
  if (Date.parse(charge.value.expires_at) + 120_000 < now.value) return
  checking = true
  try {
    if ((await api.checkCharge(charge.value.id)).paid) await load()
  } catch { /* try again in 5 s */ } finally {
    checking = false
  }
}
let timer: ReturnType<typeof setInterval>
onMounted(() => { run(load); timer = setInterval(tick, 1000) })
onUnmounted(() => clearInterval(timer))
const isDev = import.meta.env.DEV
</script>

<template>
  <div class="mx-auto max-w-md">
    <p v-if="!payment && busy">Cargando…</p>
    <template v-if="payment">
      <RouterLink :to="{ name: 'tanda', params: { id: payment.tanda_id } }" class="link text-sm">{{ payment.tandas.name }}</RouterLink>

      <section v-if="isPaid" class="mt-6 rounded-box bg-primary p-8 text-center text-primary-content" role="status">
        <h1 class="text-4xl font-extrabold">Pago recibido</h1>
        <p class="mt-3">{{ pesos(payment.amount_cents) }} llegaron a la cuenta de {{ payment.payee.full_name }}.</p>
        <p class="mt-1 text-sm">Folio {{ payment.folio }}</p>
        <RouterLink :to="{ name: 'tanda', params: { id: payment.tanda_id } }" class="btn btn-accent mt-6">Volver a la tanda</RouterLink>
      </section>

      <template v-else>
        <h1 class="mt-1 text-4xl font-extrabold">{{ pesos(payment.amount_cents) }}</h1>
        <p class="mt-2">Para {{ payment.payee.full_name }}, directo a su cuenta. Folio {{ payment.folio }}.</p>
        <p v-if="payment.due_date && isOpen" :class="{ 'font-semibold text-error': payment.status === 'late' }">
          {{ payment.status === 'late' ? 'Era para el' : 'A más tardar el' }} {{ shortDate(payment.due_date) }}<template v-if="payment.status === 'late'">. Último día: {{ shortDate(addDays(payment.due_date, payment.tandas.grace_days)) }}</template>
        </p>
        <Notice v-if="!isOpen" class="mt-4">Este pago se canceló. No tienes que pagarlo.</Notice>

        <template v-else-if="charge && secondsLeft">
          <div class="panel mt-6 text-center">
            <template v-if="charge.channel === 'qr'">
              <QrcodeVue :value="charge.qr_content ?? ''" :size="280" level="M" render-as="svg" class="mx-auto h-auto w-full max-w-72" />
              <p class="mt-4">Escanéalo desde la app de tu banco, en la sección CoDi.</p>
            </template>
            <template v-else>
              <h2 class="text-2xl font-bold">Revisa tu banco</h2>
              <p class="mt-2">Mandamos la solicitud a tu celular. Abre la notificación y autoriza el pago.</p>
            </template>
            <p class="mt-3 text-sm">Vence en <span class="money font-semibold">{{ clock }}</span>. Esta pantalla cambia sola al recibir el pago.</p>
          </div>
          <button v-if="charge.channel === 'push'" class="btn btn-ghost mt-3" :disabled="busy" @click="ask('qr')">No me llegó: usar un QR</button>
          <p v-if="charge.channel === 'push'" class="text-sm">Autoriza solo uno de los dos.</p>
          <button v-if="isDev" class="btn mt-3" :disabled="busy" @click="simulate">Simular pago (solo en desarrollo)</button>
        </template>

        <div v-else class="mt-6 grid gap-3">
          <Notice v-if="charge">El cobro venció. Pide otro para pagar.</Notice>
          <button class="btn btn-secondary btn-lg" :disabled="busy" @click="ask('push')">Pagar desde mi celular</button>
          <button class="btn btn-lg" :disabled="busy" @click="ask('qr')">Mostrar código QR</button>
          <p class="text-sm">Necesitas tener CoDi activo en la app de tu banco. No tiene comisión.</p>
        </div>
      </template>
    </template>
    <Notice v-if="error" kind="error" class="mt-4">{{ error }}</Notice>
  </div>
</template>
