<script setup lang="ts">
import BrandMark from '../components/BrandMark.vue'
import RoundsDiagram from '../components/RoundsDiagram.vue'

const rules = [
  { title: 'Entras por invitación', text: 'Solo con el link de alguien que te conoce. No hay tandas abiertas a desconocidos.' },
  { title: 'El dinero va directo', text: 'Cada pago viaja con CoDi de la cuenta de una persona a la de otra. HeyTanda nunca lo guarda.' },
  { title: 'Si te atrasas, no cobras', text: 'Tus cobros se detienen hasta que te pones al corriente.' },
  { title: 'Cumplir abre puertas', text: 'Quien paga a tiempo puede entrar a tandas más grandes y cobrar antes. Los nuevos empiezan con cuotas chicas.' },
]
</script>

<template>
  <div class="bg-primary text-primary-content">
    <header class="mx-auto flex max-w-6xl items-center justify-between gap-4 px-5 py-5">
      <BrandMark />
      <RouterLink to="/entrar" class="on-dark">Entrar</RouterLink>
    </header>
    <section class="mx-auto grid max-w-6xl items-center gap-12 px-5 pt-10 pb-16 lg:grid-cols-[1.1fr_1fr] lg:pt-16 lg:pb-24">
      <div>
        <h1 class="text-5xl leading-[0.98] font-extrabold sm:text-6xl lg:text-7xl">La tanda donde nadie se va con todo</h1>
        <p class="mt-6 max-w-[46ch] text-lg leading-relaxed opacity-90">
          Cada persona cobra en dos mitades: una antes y otra después. Así todos tienen una razón para seguir pagando hasta el final.
        </p>
        <RouterLink to="/entrar?nueva" class="btn btn-accent btn-lg mt-8">Crear mi cuenta</RouterLink>
      </div>
      <RoundsDiagram />
    </section>
  </div>

  <main class="mx-auto max-w-6xl px-5 py-16 lg:py-24">
    <h2 class="max-w-[18ch] text-3xl font-extrabold sm:text-4xl">Reglas claras desde el primer día</h2>
    <dl class="mt-10 grid gap-x-12 sm:grid-cols-2">
      <div v-for="rule in rules" :key="rule.title" class="border-t border-base-300 py-6">
        <dt class="font-display text-xl font-bold">{{ rule.title }}</dt>
        <dd class="mt-2 max-w-[52ch] leading-relaxed">{{ rule.text }}</dd>
      </div>
    </dl>
  </main>

  <footer class="border-t border-base-300">
    <p class="mx-auto max-w-6xl px-5 py-8 text-sm">HeyTanda usa CoDi a través del API de Pey. Sin intereses ni comisiones. <RouterLink to="/reglas" class="link">Reglas y privacidad</RouterLink></p>
  </footer>
</template>
