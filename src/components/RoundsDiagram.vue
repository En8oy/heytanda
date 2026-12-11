<script setup lang="ts">
// The two-halves schedule: in round r collect positions k and k + half.
const props = withDefaults(defineProps<{ size?: number }>(), { size: 10 })
const half = props.size / 2
const rounds = Array.from({ length: props.size }, (_, i) => i + 1)
const collects = (person: number, round: number) => (person - 1) % half === (round - 1) % half
</script>

<template>
  <figure>
    <div role="img" :aria-label="`Calendario de una tanda de ${size} personas: cada una cobra en dos rondas, con ${half} rondas de diferencia.`"
      class="grid gap-1 sm:gap-1.5" :style="{ gridTemplateColumns: `repeat(${size}, minmax(0, 1fr))` }">
      <template v-for="person in size" :key="person">
        <span v-for="round in rounds" :key="round" class="aspect-square rounded-full"
          :class="collects(person, round) ? (round <= half ? 'bg-accent' : 'bg-primary-content') : 'bg-primary-content/12'" />
      </template>
    </div>
    <figcaption class="mt-4 flex flex-wrap gap-x-5 gap-y-1 text-sm">
      <span class="flex items-center gap-2"><i class="size-3 rounded-full bg-accent" />Primera mitad</span>
      <span class="flex items-center gap-2"><i class="size-3 rounded-full bg-primary-content" />Segunda mitad</span>
      <span class="opacity-75">Cada fila es una persona; cada columna, una ronda.</span>
    </figcaption>
  </figure>
</template>
