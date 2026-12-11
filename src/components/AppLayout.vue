<script setup lang="ts">
import { useRouter } from 'vue-router'
import BrandMark from './BrandMark.vue'
import { useSession } from '../stores/session'

const session = useSession()
const router = useRouter()
async function leave() {
  await session.signOut()
  router.push('/')
}
</script>

<template>
  <div class="min-h-dvh">
    <header class="bg-primary text-primary-content">
      <div class="mx-auto flex max-w-4xl items-center justify-between gap-3 px-5 py-3">
        <RouterLink to="/app" aria-label="Inicio"><BrandMark /></RouterLink>
        <nav class="flex items-center gap-1">
          <RouterLink to="/app/cuenta" class="on-dark">Mi cuenta</RouterLink>
          <button class="on-dark" @click="leave">Salir</button>
        </nav>
      </div>
    </header>
    <main class="mx-auto max-w-4xl px-5 py-8">
      <RouterView :key="$route.path" />
    </main>
  </div>
</template>
