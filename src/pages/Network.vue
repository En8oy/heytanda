<script setup lang="ts">
import { onMounted, ref } from 'vue'
import Notice from '../components/Notice.vue'
import { AppError, read, rpc } from '../lib/api'
import { FREQUENCY, pesos } from '../lib/format'
import { supabase } from '../lib/supabase'
import { useAsync } from '../lib/useAsync'
import { useSession } from '../stores/session'
import type { Database } from '../types/database'

const props = defineProps<{ id: string }>()
const session = useSession()
const loadTandas = () => read(supabase.from('tandas')
  .select('id, name, status, contribution_cents, size, frequency, tanda_members(count)')
  .eq('network_id', props.id).in('status', ['forming', 'active']).order('created_at', { ascending: false }))

const name = ref('')
const people = ref<Database['public']['Functions']['network_ratings']['Returns']>([])
const tandas = ref<Awaited<ReturnType<typeof loadTandas>>>([])
const page = useAsync()
onMounted(() => page.run(async () => {
  const [network, ratings, list] = await Promise.all([
    read(supabase.from('networks').select('name').eq('id', props.id).maybeSingle()),
    rpc('network_ratings', { p_network: props.id }),
    loadTandas(),
  ])
  if (!network) throw new AppError('NOT_A_MEMBER')
  name.value = network.name
  people.value = ratings
  tandas.value = list
}))

const link = ref('')
const copied = ref(false)
const invite = useAsync()
const createInvite = () => invite.run(async () => {
  link.value = `${location.origin}/i/${await rpc('create_invite', { p_network: props.id })}`
})
async function share() {
  const text = `Te invito a nuestra red "${name.value}" en HeyTanda: ${link.value}`
  // Closing the share sheet rejects: nothing to do.
  if (navigator.share) return navigator.share({ text }).catch(() => {})
  await navigator.clipboard.writeText(link.value)
  copied.value = true
}

type Person = (typeof people.value)[number]
function record(p: Person): string {
  const paid = p.paid_on_time + p.paid_late
  if (!paid) return 'Todavía sin historial'
  const done = p.completed === 1 ? '1 tanda terminada' : `${p.completed} tandas terminadas`
  return `${Math.round((p.paid_on_time / paid) * 100)} % de pagos a tiempo · ${done}`
}
</script>

<template>
  <Notice v-if="page.error.value" kind="error">{{ page.error.value }}</Notice>
  <p v-else-if="!name">Cargando…</p>
  <template v-else>
    <div class="flex flex-wrap items-center justify-between gap-3">
      <h1 class="text-3xl font-extrabold">{{ name }}</h1>
      <RouterLink :to="{ name: 'new-tanda', params: { id } }" class="btn btn-secondary">Organizar una tanda</RouterLink>
    </div>

    <section class="mt-8">
      <h2 class="text-xl font-bold">Tandas</h2>
      <p v-if="!tandas.length" class="mt-2">No hay tandas abiertas ni en curso.</p>
      <ul v-else class="mt-3 grid gap-2 sm:grid-cols-2">
        <li v-for="t in tandas" :key="t.id">
          <RouterLink :to="{ name: 'tanda', params: { id: t.id } }" class="panel block hover:border-primary">
            <strong class="block text-lg">{{ t.name }}</strong>
            <span>{{ pesos(t.contribution_cents) }} · {{ FREQUENCY[t.frequency] }}</span>
            <span class="mt-1 block text-sm" :class="{ 'font-semibold': t.status === 'forming' }">
              {{ t.status === 'active' ? 'En curso' : `Van ${t.tanda_members[0].count} de ${t.size} personas` }}
            </span>
          </RouterLink>
        </li>
      </ul>
    </section>

    <section class="mt-10">
      <div class="flex flex-wrap items-center justify-between gap-3">
        <h2 class="text-xl font-bold">Personas</h2>
        <button v-if="!link" class="btn btn-sm" :disabled="invite.busy.value" @click="createInvite">Invitar</button>
      </div>
      <div v-if="link" class="panel mt-3">
        <p>Compártelo solo con personas que conoces. Dura 7 días y sirve para 20 personas.</p>
        <div class="mt-3 flex flex-wrap gap-2">
          <input :value="link" class="input min-w-0 flex-1 text-base" readonly aria-label="Link de invitación" @focus="($event.target as HTMLInputElement).select()" />
          <button class="btn btn-primary" @click="share">{{ copied ? 'Copiado' : 'Compartir' }}</button>
        </div>
      </div>
      <Notice v-if="invite.error.value" kind="error" class="mt-3">{{ invite.error.value }}</Notice>
      <ul class="mt-3 divide-y divide-base-300">
        <li v-for="p in people" :key="p.profile_id" class="flex items-start justify-between gap-4 py-3">
          <div>
            <strong>{{ p.full_name }}{{ p.profile_id === session.user?.id ? ' (tú)' : '' }}</strong>
            <p class="text-sm">{{ record(p) }}</p>
            <p v-if="p.open_debt_cents" class="text-sm font-semibold text-error">Debe {{ pesos(p.open_debt_cents) }} de una tanda anterior</p>
            <p v-else-if="p.defaults" class="text-sm">Dejó {{ p.defaults === 1 ? 'una tanda' : `${p.defaults} tandas` }}, sin deuda pendiente</p>
          </div>
          <span class="shrink-0 rounded-full bg-base-200 px-3 py-1 text-sm font-semibold">Nivel {{ p.level }}</span>
        </li>
      </ul>
      <p class="mt-3 text-sm">Cuota máxima por nivel: 1, $200 · 2, $500 · 3, $2,000. Se sube terminando tandas.</p>
    </section>
  </template>
</template>
