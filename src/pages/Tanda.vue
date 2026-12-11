<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import DatesTable from '../components/DatesTable.vue'
import Notice from '../components/Notice.vue'
import TermsCheck from '../components/TermsCheck.vue'
import { AppError, errorText, read, rpc } from '../lib/api'
import { FREQUENCY, addDays, days, firstName, pesos, shortDate } from '../lib/format'
import { supabase } from '../lib/supabase'
import { useAsync } from '../lib/useAsync'
import { useSession } from '../stores/session'

const props = defineProps<{ id: string }>()
const session = useSession()
const router = useRouter()
const me = session.user!.id

const loadTanda = () => read(supabase.from('tandas').select('*, networks(name)').eq('id', props.id).maybeSingle())
const loadMembers = () => read(supabase.from('tanda_members').select('profile_id, position, status, profiles(full_name)').eq('tanda_id', props.id).order('position'))
const loadPayments = () => read(supabase.from('payments').select('id, kind, round, payer_id, payee_id, amount_cents, due_date, status')
  .eq('tanda_id', props.id).neq('status', 'cancelled').order('due_date', { nullsFirst: false }))

const tanda = ref<Awaited<ReturnType<typeof loadTanda>> | null>(null)
const members = ref<Awaited<ReturnType<typeof loadMembers>>>([])
const payments = ref<Awaited<ReturnType<typeof loadPayments>>>([])
const loadError = ref('')
async function load() {
  try {
    const [t, m, p] = await Promise.all([loadTanda(), loadMembers(), loadPayments()])
    if (!t) throw new AppError('NOT_A_MEMBER')
    tanda.value = t
    members.value = m
    payments.value = p
    loadError.value = ''
  } catch (e) {
    loadError.value = errorText(e)
  }
}

// Live: anyone's payment shows up by itself. Starting a tanda sends many changes at once.
let timer: ReturnType<typeof setTimeout> | undefined
const reload = () => { clearTimeout(timer); timer = setTimeout(load, 300) }
const filter = `tanda_id=eq.${props.id}`
const channel = supabase.channel(`tanda:${props.id}`)
  .on('postgres_changes', { event: '*', schema: 'public', table: 'payments', filter }, reload)
  .on('postgres_changes', { event: '*', schema: 'public', table: 'tanda_members', filter }, reload)
  .on('postgres_changes', { event: 'UPDATE', schema: 'public', table: 'tandas', filter: `id=eq.${props.id}` }, reload)
onMounted(() => { load(); channel.subscribe() })
onUnmounted(() => { clearTimeout(timer); supabase.removeChannel(channel) })

const names = computed(() => Object.fromEntries(members.value.map((m) => [m.profile_id, m.profile_id === me ? 'Tú' : firstName(m.profiles.full_name)])))
const mine = computed(() => members.value.find((m) => m.profile_id === me))
const isOrganizer = computed(() => tanda.value?.organizer_id === me)
const missing = computed(() => (tanda.value?.size ?? 0) - members.value.length)
const isOpen = (p: { status: string }) => p.status === 'pending' || p.status === 'late'
const onHold = computed(() => new Set(payments.value.filter((p) => p.status === 'late').map((p) => p.payer_id)))

const rounds = computed(() => {
  const t = tanda.value
  if (!t || t.status === 'forming') return []
  const half = t.size / 2
  return Array.from({ length: t.size }, (_, i) => {
    const number = i + 1
    const list = payments.value.filter((p) => p.round === number)
    const k = (i % half) + 1
    return {
      number, list,
      // With a hold some dates move: show the latest one.
      date: list.map((p) => p.due_date!).sort().at(-1) ?? null,
      payees: members.value.filter((m) => m.position === k || m.position === k + half),
      paid: list.filter((p) => p.status === 'paid').length,
    }
  })
})
const current = computed(() => rounds.value.find((r) => r.list.some(isOpen))?.number)
const myNext = computed(() => payments.value.find((p) => p.payer_id === me && p.status === 'late')
  ?? payments.value.find((p) => p.payer_id === me && p.status === 'pending'))
const settlements = computed(() => payments.value.filter((p) => p.kind !== 'contribution' && isOpen(p)))
const totals = computed(() => {
  const sum = (key: 'payer_id' | 'payee_id') => payments.value.filter((p) => p[key] === me && p.status === 'paid').reduce((s, p) => s + p.amount_cents, 0)
  return { paid: sum('payer_id'), received: sum('payee_id') }
})

const accept = ref(false)
const confirmLeave = ref(false)
const action = useAsync()
const join = () => action.run(async () => { await rpc('join_tanda', { p_tanda: props.id, p_accept_terms: accept.value }); await load() })
const start = () => action.run(async () => { await rpc('start_tanda', { p_tanda: props.id }); await load() })
const leave = () => action.run(async () => { await rpc('leave_tanda', { p_tanda: props.id }); await router.push({ name: 'network', params: { id: tanda.value!.network_id } }) })
</script>

<template>
  <Notice v-if="loadError" kind="error" class="mb-4">{{ loadError }}</Notice>
  <p v-if="!tanda && !loadError">Cargando…</p>
  <template v-if="tanda">
    <RouterLink :to="{ name: 'network', params: { id: tanda.network_id } }" class="link text-sm">{{ tanda.networks.name }}</RouterLink>
    <h1 class="mt-1 text-3xl font-extrabold">{{ tanda.name }}</h1>
    <p class="mt-2">{{ pesos(tanda.contribution_cents) }} por ronda · {{ FREQUENCY[tanda.frequency] }} · {{ tanda.size }} personas · {{ days(tanda.grace_days) }} de gracia</p>

    <!-- Joining -->
    <template v-if="tanda.status === 'forming'">
      <section class="panel mt-6">
        <h2 class="text-xl font-bold">{{ missing ? `Faltan ${missing} ${missing === 1 ? 'persona' : 'personas'}` : 'Grupo completo' }}</h2>
        <progress class="progress progress-primary mt-3" :value="members.length" :max="tanda.size" aria-label="Personas en la tanda" />
        <p class="mt-3">{{ members.map((m) => names[m.profile_id]).join(', ') }}</p>
        <p class="mt-3 text-sm">Al empezar se asignan los turnos: cobra antes quien tiene mejor historial.</p>
        <h3 class="mt-5 font-bold">Fechas</h3>
        <DatesTable :start="tanda.start_date" :frequency="tanda.frequency" :size="tanda.size" :grace="tanda.grace_days" class="mt-1" />
        <p class="mt-2 text-sm">Si el grupo empieza después de la primera fecha, el calendario se recorre. Te avisamos por WhatsApp antes de cada pago.</p>
        <form v-if="!mine && missing" class="mt-5 grid gap-4" @submit.prevent="join">
          <TermsCheck v-model="accept" />
          <button class="btn btn-secondary justify-self-start" :disabled="action.busy.value">Entrar a la tanda</button>
        </form>
        <div v-else-if="mine" class="mt-5 flex flex-wrap gap-2">
          <button v-if="isOrganizer" class="btn btn-secondary" :disabled="!!missing || action.busy.value" @click="start">Empezar la tanda</button>
          <button v-if="!confirmLeave" class="btn btn-ghost" @click="confirmLeave = true">{{ isOrganizer ? 'Cancelar la tanda' : 'Salirme' }}</button>
          <button v-else class="btn btn-error" :disabled="action.busy.value" @click="leave">{{ isOrganizer ? 'Sí, cancelar para todos' : 'Sí, salirme' }}</button>
        </div>
        <Notice v-if="action.error.value" kind="error" class="mt-4">
          {{ action.error.value }} <RouterLink v-if="!mine && !session.ready" to="/app/cuenta" class="link">Ir a mi cuenta</RouterLink>
        </Notice>
      </section>
    </template>
    <Notice v-else-if="tanda.status === 'cancelled'" class="mt-6">Esta tanda se canceló antes de empezar.</Notice>

    <!-- Running -->
    <template v-else>
      <Notice v-if="!mine" class="mt-6">No participas en esta tanda. Solo sus integrantes ven los pagos.</Notice>
      <template v-else>
        <Notice v-if="tanda.status === 'completed'" kind="success" class="mt-6">La tanda terminó.</Notice>
        <Notice v-else-if="mine.status === 'defaulted'" kind="error" class="mt-6">Quedaste fuera por falta de pago. Liquida tu deuda para volver a entrar a una tanda.</Notice>
        <Notice v-else-if="onHold.has(me)" kind="error" class="mt-6">Vas atrasado. No recibirás pagos hasta que te pongas al corriente.</Notice>

        <section v-if="myNext" class="mt-6 flex flex-wrap items-center justify-between gap-4 rounded-box bg-primary p-6 text-primary-content">
          <div>
            <p class="text-sm">{{ myNext.status === 'late' ? 'Pago atrasado' : myNext.kind === 'recovery' ? 'Tu deuda' : 'Tu siguiente pago' }}</p>
            <p class="font-display text-3xl font-extrabold">{{ pesos(myNext.amount_cents) }} a {{ names[myNext.payee_id] }}</p>
            <p v-if="myNext.due_date">{{ myNext.status === 'late' ? 'Era para el' : 'Paga a más tardar el' }} {{ shortDate(myNext.due_date) }}</p>
            <p v-if="myNext.status === 'late' && myNext.due_date">Si no pagas antes de terminar el {{ shortDate(addDays(myNext.due_date, tanda.grace_days)) }}, quedas fuera.</p>
          </div>
          <RouterLink :to="{ name: 'pay', params: { id: myNext.id } }" class="btn btn-accent">Pagar con CoDi</RouterLink>
        </section>
        <p class="mt-4">Has pagado <strong class="money">{{ pesos(totals.paid) }}</strong> y recibido <strong class="money">{{ pesos(totals.received) }}</strong>.</p>

        <section v-if="settlements.length" class="mt-8">
          <h2 class="text-xl font-bold">Por la salida de alguien</h2>
          <ul class="mt-2 divide-y divide-base-300">
            <li v-for="p in settlements" :key="p.id" class="flex justify-between gap-3 py-2">
              <span>{{ names[p.payer_id] }} {{ p.payer_id === me ? 'pagas' : 'paga' }} a {{ names[p.payee_id] === 'Tú' ? 'ti' : names[p.payee_id] }}{{ p.kind === 'recovery' ? ' (deuda)' : '' }}</span>
              <span class="money font-semibold">{{ pesos(p.amount_cents) }}</span>
            </li>
          </ul>
        </section>

        <section class="mt-8">
          <h2 class="text-xl font-bold">Calendario</h2>
          <ol class="mt-3 grid gap-2">
            <li v-for="r in rounds" :key="r.number">
              <details class="panel !p-0" :open="r.number === current">
                <summary class="flex cursor-pointer items-center justify-between gap-3 p-4">
                  <span>
                    <strong>Ronda {{ r.number }}</strong><template v-if="r.date"> · {{ shortDate(r.date) }}</template>
                    <span class="block text-sm">
                      Cobran {{ r.payees.map((m) => names[m.profile_id] + (m.status === 'defaulted' ? ' (fuera)' : onHold.has(m.profile_id) ? ' (en pausa)' : '')).join(' y ').replace(/Tú/g, 'tú') }}
                    </span>
                  </span>
                  <span class="shrink-0 text-sm" :class="{ 'font-semibold text-success': r.list.length && r.paid === r.list.length }">{{ r.paid }} de {{ r.list.length }} pagos</span>
                </summary>
                <ul class="divide-y divide-base-300 border-t border-base-300 px-4">
                  <li v-for="p in r.list" :key="p.id" class="flex justify-between gap-3 py-2 text-[0.9375rem]">
                    <span>{{ names[p.payer_id] }} a {{ names[p.payee_id] === 'Tú' ? 'ti' : names[p.payee_id] }}</span>
                    <span :class="{ 'text-success': p.status === 'paid', 'font-semibold text-error': p.status === 'late' }">{{ p.status === 'paid' ? 'Pagado' : p.status === 'late' ? 'Atrasado' : 'Pendiente' }}</span>
                  </li>
                </ul>
              </details>
            </li>
          </ol>
        </section>
      </template>
    </template>
  </template>
</template>
