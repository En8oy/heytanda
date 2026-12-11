<script setup lang="ts">
import BrandMark from '../components/BrandMark.vue'
</script>

<template>
  <main class="mx-auto flex min-h-dvh max-w-xl flex-col items-start justify-center gap-5 px-5">
    <BrandMark class="text-primary" />
    <h1 class="text-4xl font-extrabold">No encontramos esta página</h1>
    <p>Revisa que el link esté completo o vuelve al inicio.</p>
    <RouterLink to="/" class="btn btn-primary">Ir al inicio</RouterLink>
  </main>
</template>
