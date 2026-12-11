<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import Notice from '../components/Notice.vue'
import { api, rpc, type Accounts } from '../lib/api'
import { useAsync } from '../lib/useAsync'
import { useSession } from '../stores/session'
import { safeNext } from '../router'

const route = useRoute()
const router = useRouter()
const session = useSession()
const verified = computed(() => !!session.profile?.phone_verified)
const next = computed(() => (route.query.next ? safeNext(route.query.next) : null))

// 1. Details
const name = ref(session.profile?.full_name ?? '')
const phone = ref(session.profile?.phone.slice(3) ?? '')
const editing = ref(!session.profile)
const details = useAsync()
const saveDetails = () => details.run(async () => {
  await rpc('save_profile', { p_full_name: name.value.trim(), p_phone: '+52' + phone.value.replace(/\D/g, '').slice(-10) })
  await session.loadProfile()
  editing.value = false
  codeSent.value = false
  if (!accounts.value) void refresh() // first time: shows the account form
})

// 2. Phone
const code = ref('')
const codeSent = ref(false)
const phoneStep = useAsync()
const sendCode = () => phoneStep.run(async () => {
  await api.sendCode()
  codeSent.value = true
})
const confirmCode = () => phoneStep.run(async () => {
  await api.confirmCode(code.value)
  await session.loadProfile()
})

// 3. Bank account
const accounts = ref<Accounts | null>(null)
const changing = ref(false)
const clabe = ref('')
const holder = ref('')
const accept = ref(false)
const bank = useAsync()
const refresh = () => bank.run(async () => {
  accounts.value = await api.viewAccounts()
  await session.loadProfile()
})
const register = () => bank.run(async () => {
  accounts.value = await api.registerAccount({ clabe: clabe.value.replace(/\D/g, ''), holder_name: holder.value, accept_terms: accept.value })
  clabe.value = ''
  changing.value = false
})
onMounted(() => { if (session.profile) refresh() })
</script>

<template>
  <h1 class="text-3xl font-extrabold">Mi cuenta</h1>
  <p class="mt-2 max-w-[60ch]">Para entrar a una tanda necesitas verificar tu teléfono y tener una cuenta donde recibir el dinero.</p>

  <div class="mt-6 grid gap-4">
    <section class="panel">
      <div class="flex items-start justify-between gap-3">
        <h2 class="text-xl font-bold">1. Tus datos</h2>
        <button v-if="!editing" class="btn btn-ghost btn-sm" @click="editing = true">Cambiar</button>
      </div>
      <p v-if="!editing && session.profile" class="mt-2">{{ session.profile.full_name }} · {{ session.profile.phone.slice(3) }}</p>
      <form v-else class="mt-4 grid gap-4 sm:grid-cols-2" @submit.prevent="saveDetails">
        <label class="field"><span>Nombre y apellido</span>
          <input v-model="name" class="input" autocomplete="name" required minlength="2" maxlength="80" />
          <small>Lo verán las personas de tus redes.</small>
        </label>
        <label class="field"><span>Celular</span>
          <input v-model="phone" class="input" type="tel" inputmode="numeric" autocomplete="tel-national" required pattern="(\D*\d){10}\D*" title="10 dígitos" />
          <small>10 dígitos, el mismo que usas con CoDi en tu banco.</small>
        </label>
        <p class="text-sm sm:col-span-2">Al guardar aceptas recibir avisos de tus tandas por WhatsApp o SMS y el <RouterLink to="/reglas#privacidad" class="link">aviso de privacidad</RouterLink>.</p>
        <Notice v-if="details.error.value" kind="error" class="sm:col-span-2">{{ details.error.value }}</Notice>
        <button class="btn btn-primary sm:justify-self-start" :disabled="details.busy.value">Guardar</button>
      </form>
    </section>

    <section class="panel" :class="{ 'opacity-60': !session.profile }">
      <h2 class="text-xl font-bold">2. Verifica tu teléfono</h2>
      <p v-if="verified" class="mt-2 font-semibold text-success">Teléfono verificado</p>
      <template v-else-if="session.profile">
        <p class="mt-2">Te mandamos un código de 6 dígitos por WhatsApp o SMS.</p>
        <form v-if="codeSent" class="mt-4 flex flex-wrap items-end gap-3" @submit.prevent="confirmCode">
          <label class="field"><span>Código</span>
            <input v-model="code" class="input w-40 text-center tracking-[0.3em]" inputmode="numeric" autocomplete="one-time-code" maxlength="6" pattern="\d{6}" required />
          </label>
          <button class="btn btn-primary" :disabled="phoneStep.busy.value">Verificar</button>
          <button type="button" class="btn btn-ghost" :disabled="phoneStep.busy.value" @click="sendCode">Mandar otro</button>
        </form>
        <button v-else class="btn btn-primary mt-4" :disabled="phoneStep.busy.value" @click="sendCode">Mandar código</button>
        <Notice v-if="phoneStep.error.value" kind="error" class="mt-3">{{ phoneStep.error.value }}</Notice>
      </template>
    </section>

    <section class="panel" :class="{ 'opacity-60': !session.profile }">
      <h2 class="text-xl font-bold">3. Dónde recibes el dinero</h2>
      <template v-if="session.profile">
        <p v-if="accounts?.active" class="mt-2">
          <span class="font-semibold text-success">Cuenta activa</span> · {{ accounts.active.bank ?? 'Banco' }} terminada en {{ accounts.active.last4 }}
        </p>
        <div v-if="accounts?.in_progress" class="mt-3 flex flex-wrap items-center gap-3">
          <p>{{ accounts.in_progress.bank ?? 'Cuenta' }} terminada en {{ accounts.in_progress.last4 }} en revisión. Puede tardar hasta 5 días hábiles.</p>
          <button class="btn btn-sm" :disabled="bank.busy.value" @click="refresh">Revisar ahora</button>
        </div>
        <Notice v-if="accounts?.failed" kind="error" class="mt-3">El banco no aceptó la cuenta terminada en {{ accounts.failed.last4 }}. Revisa los datos o usa otra.</Notice>
        <button v-if="accounts?.active && !accounts.in_progress && !changing" class="btn btn-ghost btn-sm mt-3" @click="changing = true">Usar otra cuenta</button>
        <form v-if="accounts && !accounts.in_progress && (!accounts.active || changing)" class="mt-4 grid gap-4 sm:grid-cols-2" @submit.prevent="register">
          <label class="field"><span>CLABE</span>
            <input v-model="clabe" class="input" inputmode="numeric" autocomplete="off" required pattern="(\D*\d){18}\D*" title="18 dígitos" />
            <small>18 dígitos. No la guardamos completa.</small>
          </label>
          <label class="field"><span>Titular</span>
            <input v-model="holder" class="input" autocomplete="name" required minlength="3" />
            <small>Tu nombre como aparece en el banco.</small>
          </label>
          <label class="flex items-start gap-3 sm:col-span-2">
            <input v-model="accept" type="checkbox" class="checkbox mt-0.5" required />
            <span>La cuenta es mía. Autorizo a HeyTanda a registrarla en Pey para recibir pagos CoDi y acepto los <a href="https://pey.mx/legal/terminos-api" target="_blank" rel="noopener" class="link">términos de Pey</a>.</span>
          </label>
          <button class="btn btn-primary sm:justify-self-start" :disabled="bank.busy.value">Registrar cuenta</button>
        </form>
        <p v-if="!accounts && bank.busy.value" class="mt-2">Revisando…</p>
        <Notice v-if="bank.error.value" kind="error" class="mt-3">{{ bank.error.value }}</Notice>
      </template>
    </section>
  </div>

  <button v-if="next && session.profile" class="btn btn-secondary mt-6" @click="router.push(next)">Continuar</button>
</template>
