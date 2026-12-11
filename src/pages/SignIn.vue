<script setup lang="ts">
import { ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import BrandMark from '../components/BrandMark.vue'
import Notice from '../components/Notice.vue'
import { useAsync } from '../lib/useAsync'
import { useSession } from '../stores/session'
import { safeNext } from '../router'

const route = useRoute()
const router = useRouter()
const session = useSession()
const isNew = ref(route.query.nueva !== undefined)
const email = ref('')
const password = ref('')
const confirmEmail = ref(false)
const { busy, error, run } = useAsync()

const submit = () => run(async () => {
  const next = safeNext(route.query.next)
  if (isNew.value) {
    if (!(await session.signUp(email.value.trim(), password.value, next))) {
      confirmEmail.value = true
      return
    }
  } else {
    await session.signIn(email.value.trim(), password.value)
  }
  await router.replace(next)
})
</script>

<template>
  <main class="mx-auto flex min-h-dvh max-w-md flex-col justify-center gap-6 px-5 py-10">
    <RouterLink to="/" class="self-start text-primary"><BrandMark /></RouterLink>
    <template v-if="confirmEmail">
      <h1 class="text-3xl font-extrabold">Revisa tu correo</h1>
      <p>Mandamos un link a <strong>{{ email }}</strong>. Ábrelo para activar tu cuenta.</p>
    </template>
    <template v-else>
      <h1 class="text-3xl font-extrabold">{{ isNew ? 'Crea tu cuenta' : 'Entra a tu cuenta' }}</h1>
      <form class="flex flex-col gap-4" @submit.prevent="submit">
        <label class="field"><span>Correo</span>
          <input v-model="email" class="input" type="email" autocomplete="email" required />
        </label>
        <label class="field"><span>Contraseña</span>
          <input v-model="password" class="input" type="password" minlength="6" required :autocomplete="isNew ? 'new-password' : 'current-password'" />
          <small v-if="isNew">Al menos 6 caracteres.</small>
        </label>
        <Notice v-if="error" kind="error">{{ error }}</Notice>
        <button class="btn btn-secondary" :disabled="busy">{{ isNew ? 'Crear cuenta' : 'Entrar' }}</button>
      </form>
      <p>
        {{ isNew ? '¿Ya tienes cuenta?' : '¿Es tu primera vez?' }}
        <button class="link font-semibold" @click="isNew = !isNew; error = ''">{{ isNew ? 'Entra aquí' : 'Crea tu cuenta' }}</button>
      </p>
    </template>
  </main>
</template>
