<script setup lang="ts">
import BrandMark from '../components/BrandMark.vue'
</script>

<template>
  <main class="mx-auto max-w-2xl px-5 py-8 leading-relaxed">
    <RouterLink to="/" class="text-primary"><BrandMark /></RouterLink>
    <h1 class="mt-8 text-4xl font-extrabold">Reglas de la tanda</h1>
    <div class="mt-6 grid gap-6 [&_h2]:text-xl [&_h2]:font-bold [&_p]:mt-1">
      <section><h2>Cobras en dos mitades</h2><p>En cada ronda cobran dos personas y las demás hacen un solo pago. Al final, cada quien recibió lo mismo que pagó. No hay intereses ni comisiones.</p></section>
      <section><h2>Los turnos dependen del historial</h2><p>Cobran antes quienes mejor han cumplido. Si hay empate, se sortea.</p></section>
      <section><h2>Te avisamos por WhatsApp</h2><p>Dos días antes de cada pago, el día que vence, cuando te atrasas y el último día de gracia. También cuando te toca cobrar y cada vez que te pagan. Estos avisos son parte de la tanda y no se apagan.</p></section>
      <section><h2>Si te atrasas, no cobras</h2><p>Un pago está atrasado desde el día después de su fecha. Mientras debas, los pagos a tu favor se detienen y se reanudan cuando te pones al corriente.</p></section>
      <section><h2>Si dejas de pagar</h2><p>Cada tanda fija sus días de gracia: 1, 3, 5 o 7. Si pasan y sigues sin pagar, quedas fuera y pierdes lo que te faltaba cobrar, salvo que hayas pagado más de lo que recibiste: en ese caso el grupo te devuelve la diferencia.</p><p>Lo que falte se reparte en partes iguales entre quienes siguen. Le debes su parte a cada persona, tu deuda se ve en tus redes y no puedes entrar a otra tanda hasta pagarla.</p></section>
      <section><h2>HeyTanda no guarda dinero</h2><p>Los pagos van por CoDi de tu cuenta a la de otra persona. HeyTanda no es un banco, no presta, no asegura los pagos ni responde por ellos. Pey solo transmite las solicitudes de cobro y no es parte de la tanda. Entra únicamente con personas que conoces.</p></section>
    </div>
    <h1 id="privacidad" class="mt-14 text-4xl font-extrabold">Privacidad</h1>
    <div class="mt-4 grid gap-3">
      <p>Guardamos tu correo, nombre, teléfono, tus pagos en tandas y los últimos 4 dígitos de tu cuenta. Los usamos para organizar tus tandas, cobrar y avisarte.</p>
      <p>Las personas de tus redes ven tu nombre, tu historial de cumplimiento y tus deudas de tandas. Nunca ven tu teléfono ni tu cuenta.</p>
      <p>Pey recibe tu CLABE y el nombre del titular para registrar tu cuenta, y tu teléfono cuando pides pagar desde el celular. Los servicios que mandan los mensajes reciben tu teléfono y el texto del aviso.</p>
      <p>Para corregir o borrar tus datos, escribe a quien opera HeyTanda desde <a class="link" href="https://github.com/En8oy/heytanda/issues" target="_blank" rel="noopener">el repositorio del proyecto</a>, sin incluir datos personales en el mensaje.</p>
    </div>
  </main>
</template>
