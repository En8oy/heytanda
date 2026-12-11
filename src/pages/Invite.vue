<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import BrandMark from '../components/BrandMark.vue'
import Notice from '../components/Notice.vue'
import { rpc } from '../lib/api'
import { useAsync } from '../lib/useAsync'
import { useSession } from '../stores/session'

const props = defineProps<{ token: string }>()
const router = useRouter()
const session = useSession()
const info = ref<{ network_name: string; invited_by: string; members: number; is_valid: boolean } | null>(null)
const loaded = ref(false)
const { busy, error, run } = useAsync()

onMounted(() => run(async () => {
  info.value = (await rpc('invite_info', { p_token: props.token }))[0] ?? null
  loaded.value = true
  await session.start()
}))

const accept = () => run(async () => {
  const next = `/i/${props.token}`
  if (!session.user) return router.push({ name: 'sign-in', query: { next, nueva: '' } })
  if (!session.profile) return router.push({ name: 'account', query: { next } })
  const id = await rpc('accept_invite', { p_token: props.token })
  await router.replace({ name: 'network', params: { id } })
})
</script>

<template>
  <main class="mx-auto flex min-h-dvh max-w-md flex-col justify-center gap-5 px-5 py-10">
    <BrandMark class="text-primary" />
    <template v-if="info?.is_valid">
      <h1 class="text-4xl font-extrabold">{{ info.invited_by }} te invita a la red {{ info.network_name }}</h1>
      <p class="leading-relaxed">
        Ya {{ info.members === 1 ? 'hay 1 persona' : `son ${info.members} personas` }}. En la red verán tu nombre y cómo has cumplido en tus tandas; nunca tu teléfono ni tu cuenta.
      </p>
      <button class="btn btn-secondary" :disabled="busy" @click="accept">Entrar a la red</button>
      <p class="text-sm">Entra solo si conoces a quien te invita. <RouterLink to="/reglas" class="link">Cómo funciona una tanda</RouterLink></p>
    </template>
    <template v-else-if="loaded">
      <h1 class="text-3xl font-extrabold">Esta invitación ya no sirve</h1>
      <p>Pide un link nuevo a quien te invitó. Duran 7 días.</p>
    </template>
    <p v-else-if="busy">Abriendo la invitación…</p>
    <Notice v-if="error" kind="error">{{ error }}</Notice>
  </main>
</template>
