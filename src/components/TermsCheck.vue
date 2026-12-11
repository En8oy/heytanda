<script setup lang="ts">
const accepted = defineModel<boolean>({ required: true })
</script>

<template>
  <label class="flex items-start gap-3">
    <input v-model="accepted" type="checkbox" class="checkbox mt-0.5" required />
    <span>Acepto las <RouterLink to="/reglas" target="_blank" class="link">reglas de la tanda</RouterLink>: si alguien deja de pagar, el faltante se reparte entre el grupo y puede tocarme una parte.</span>
  </label>
</template>
