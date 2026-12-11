import { createRouter, createWebHistory } from 'vue-router'
import Landing from '../pages/Landing.vue'

const router = createRouter({
  history: createWebHistory(),
  routes: [
    { path: '/', name: 'landing', component: Landing },
    { path: '/:pathMatch(.*)*', name: 'not-found', component: () => import('../pages/NotFound.vue') },
  ],
  scrollBehavior: () => ({ top: 0 }),
})

router.afterEach((to) => {
  document.title = to.name === 'not-found' ? 'Página no encontrada · HeyTanda' : 'HeyTanda · Tandas con CoDi'
})

export default router
