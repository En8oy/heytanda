import { createRouter, createWebHistory } from 'vue-router'
import Landing from '../pages/Landing.vue'
import { useSession } from '../stores/session'

declare module 'vue-router' {
  interface RouteMeta {
    title?: string
    private?: boolean
  }
}

const router = createRouter({
  history: createWebHistory(),
  routes: [
    { path: '/', name: 'landing', component: Landing },
    { path: '/entrar', name: 'sign-in', component: () => import('../pages/SignIn.vue'), meta: { title: 'Entrar' } },
    { path: '/i/:token', name: 'invite', component: () => import('../pages/Invite.vue'), props: true, meta: { title: 'Invitación' } },
    { path: '/reglas', name: 'rules', component: () => import('../pages/Rules.vue'), meta: { title: 'Reglas y privacidad' } },
    {
      path: '/app',
      component: () => import('../components/AppLayout.vue'),
      meta: { private: true },
      children: [
        { path: '', name: 'home', component: () => import('../pages/Home.vue'), meta: { title: 'Inicio' } },
        { path: 'cuenta', name: 'account', component: () => import('../pages/Account.vue'), meta: { title: 'Mi cuenta' } },
        { path: 'redes/:id', name: 'network', component: () => import('../pages/Network.vue'), props: true, meta: { title: 'Red' } },
        { path: 'redes/:id/nueva-tanda', name: 'new-tanda', component: () => import('../pages/NewTanda.vue'), props: true, meta: { title: 'Nueva tanda' } },
        { path: 'tandas/:id', name: 'tanda', component: () => import('../pages/Tanda.vue'), props: true, meta: { title: 'Tanda' } },
        { path: 'pagos/:id', name: 'pay', component: () => import('../pages/Pay.vue'), props: true, meta: { title: 'Pagar' } },
      ],
    },
    { path: '/:pathMatch(.*)*', name: 'not-found', component: () => import('../pages/NotFound.vue'), meta: { title: 'Página no encontrada' } },
  ],
  scrollBehavior: () => ({ top: 0 }),
})

router.beforeEach(async (to) => {
  if (!to.meta.private) return true
  const session = useSession()
  // Offline: let the page open and show its own error.
  await session.start().catch(() => {})
  if (!session.user) return { name: 'sign-in', query: { next: to.fullPath } }
  if (!session.profile && to.name !== 'account') return { name: 'account', query: { next: to.fullPath } }
  return true
})

router.afterEach((to) => {
  document.title = to.meta.title ? `${to.meta.title} · HeyTanda` : 'HeyTanda · Tandas con CoDi'
})

/** Only paths of this site: `next` comes from the URL and anyone can write it. */
export const safeNext = (next: unknown): string =>
  typeof next === 'string' && /^\/(?![/\\])/.test(next) ? next : '/app'

export default router
