<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import Notice from '../components/Notice.vue'
import { read, rpc } from '../lib/api'
import { firstName, pesos, shortDate } from '../lib/format'
import { supabase } from '../lib/supabase'
import { useAsync } from '../lib/useAsync'
import { useSession } from '../stores/session'

const session = useSession()
const router = useRouter()
const me = session.user!.id

const loadDue = () => read(supabase.from('payments')
  .select('id, kind, amount_cents, due_date, status, payee:profiles!payments_payee_id_fkey(full_name), tandas(name)')
  .eq('payer_id', me).in('status', ['pending', 'late']).order('due_date', { nullsFirst: true }).limit(5))
const loadTandas = () => read(supabase.from('tanda_members')
  .select('tandas!inner(id, name, status, contribution_cents, size, networks(name))')
  .eq('profile_id', me).neq('tandas.status', 'cancelled'))
const loadNetworks = () => read(supabase.from('networks').select('id, name, network_members(count)').order('created_at'))

const due = ref<Awaited<ReturnType<typeof loadDue>>>([])
const tandas = ref<Awaited<ReturnType<typeof loadTandas>>>([])
const networks = ref<Awaited<ReturnType<typeof loadNetworks>>>([])
const loaded = ref(false)
const page = useAsync()
onMounted(() => page.run(async () => {
  [due.value, tandas.value, networks.value] = await Promise.all([loadDue(), loadTandas(), loadNetworks()])
  loaded.value = true
}))

const STATUS: Record<string, string> = { active: 'En curso', forming: 'Juntando personas', completed: 'Terminada' }
const order = Object.keys(STATUS)
const sorted = computed(() => [...tandas.value].sort((a, b) => order.indexOf(a.tandas.status) - order.indexOf(b.tandas.status)))

const networkName = ref('')
const creating = ref(false)
const create = useAsync()
const createNetwork = () => create.run(async () => {
  const id = await rpc('create_network', { p_name: networkName.value })
  await router.push({ name: 'network', params: { id } })
})
</script>

<template>
  <h1 class="text-3xl font-extrabold">Hola, {{ firstName(session.profile?.full_name ?? '') }}</h1>
  <Notice v-if="page.error.value" kind="error" class="mt-4">{{ page.error.value }}</Notice>
  <Notice v-if="session.profile && !session.ready" class="mt-4">
    Te falta {{ session.profile.phone_verified ? 'una cuenta activa' : 'verificar tu teléfono' }} para entrar a una tanda.
    <RouterLink to="/app/cuenta" class="link font-semibold">Completar mi cuenta</RouterLink>
  </Notice>
  <p v-if="!loaded && page.busy.value" class="mt-6">Cargando…</p>

  <template v-if="loaded">
    <section v-if="due.length" class="mt-8">
      <h2 class="text-xl font-bold">Lo que te toca pagar</h2>
      <ul class="mt-3 grid gap-2">
        <li v-for="p in due" :key="p.id">
          <RouterLink :to="{ name: 'pay', params: { id: p.id } }" class="panel flex items-center justify-between gap-4 hover:border-primary">
            <span>
              <strong class="block">{{ pesos(p.amount_cents) }} a {{ firstName(p.payee.full_name) }}</strong>
              <span class="text-sm" :class="{ 'font-semibold text-error': p.status === 'late' || p.kind === 'recovery' }">
                {{ p.kind === 'recovery' ? 'Deuda' : p.status === 'late' ? `Atrasado desde ${shortDate(p.due_date!)}` : `Antes de terminar el ${shortDate(p.due_date!)}` }} · {{ p.tandas.name }}
              </span>
            </span>
            <span class="btn btn-secondary btn-sm pointer-events-none">Pagar</span>
          </RouterLink>
        </li>
      </ul>
    </section>

    <section v-if="tandas.length" class="mt-10">
      <h2 class="text-xl font-bold">Tus tandas</h2>
      <ul class="mt-3 grid gap-2 sm:grid-cols-2">
        <li v-for="{ tandas: t } in sorted" :key="t.id">
          <RouterLink :to="{ name: 'tanda', params: { id: t.id } }" class="panel block h-full hover:border-primary">
            <strong class="block text-lg">{{ t.name }}</strong>
            <span>{{ STATUS[t.status] }} · {{ pesos(t.contribution_cents) }} · {{ t.size }} personas</span>
            <span class="mt-1 block text-sm opacity-80">{{ t.networks.name }}</span>
          </RouterLink>
        </li>
      </ul>
    </section>

    <section class="mt-10">
      <h2 class="text-xl font-bold">Tus redes</h2>
      <p v-if="!networks.length" class="mt-2 max-w-[56ch]">Una red junta a personas que se conocen, como tu familia o tu trabajo. Crea una e invita con un link, o pide que te inviten.</p>
      <ul v-else class="mt-3 grid gap-2 sm:grid-cols-2">
        <li v-for="n in networks" :key="n.id">
          <RouterLink :to="{ name: 'network', params: { id: n.id } }" class="panel flex items-center justify-between gap-3 hover:border-primary">
            <strong>{{ n.name }}</strong>
            <span class="text-sm">{{ n.network_members[0].count }} {{ n.network_members[0].count === 1 ? 'persona' : 'personas' }}</span>
          </RouterLink>
        </li>
      </ul>
      <form v-if="creating" class="mt-4 flex flex-wrap items-end gap-3" @submit.prevent="createNetwork">
        <label class="field"><span>Nombre de la red</span>
          <input v-model="networkName" class="input" required minlength="2" maxlength="60" placeholder="Familia Pérez" />
        </label>
        <button class="btn btn-primary" :disabled="create.busy.value">Crear red</button>
      </form>
      <button v-else class="btn mt-4" :class="networks.length ? '' : 'btn-secondary'" @click="creating = true">Crear una red</button>
      <Notice v-if="create.error.value" kind="error" class="mt-3">{{ create.error.value }}</Notice>
    </section>
  </template>
</template>
