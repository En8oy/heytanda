import { defineStore } from 'pinia'
import { computed, ref } from 'vue'
import type { User } from '@supabase/supabase-js'
import { supabase } from '../lib/supabase'
import { rpc, toAppError } from '../lib/api'
import type { Database } from '../types/database'

type Profile = Database['public']['Functions']['my_profile']['Returns'][number]

export const useSession = defineStore('session', () => {
  const user = ref<User | null>(null)
  const profile = ref<Profile | null>(null)
  const ready = computed(() => !!profile.value?.phone_verified && !!profile.value.can_receive)
  let starting: Promise<void> | null = null

  async function loadProfile(): Promise<void> {
    profile.value = user.value ? ((await rpc('my_profile', {}))[0] ?? null) : null
  }

  function start(): Promise<void> {
    starting ??= (async () => {
      user.value = (await supabase.auth.getSession()).data.session?.user ?? null
      supabase.auth.onAuthStateChange((_event, session) => {
        user.value = session?.user ?? null
        if (!session) profile.value = null
      })
      await loadProfile()
    })().catch((e) => {
      starting = null // try again on the next navigation
      throw e
    })
    return starting
  }

  async function signIn(email: string, password: string): Promise<void> {
    const { data, error } = await supabase.auth.signInWithPassword({ email, password })
    if (error) throw toAppError(error)
    user.value = data.user
    await loadProfile()
  }

  /** false: the account exists but the email has to be confirmed first. */
  async function signUp(email: string, password: string, next: string): Promise<boolean> {
    const { data, error } = await supabase.auth.signUp({ email, password, options: { emailRedirectTo: location.origin + next } })
    if (error) throw toAppError(error)
    if (!data.session) return false
    user.value = data.user
    await loadProfile()
    return true
  }

  async function signOut(): Promise<void> {
    await supabase.auth.signOut({ scope: 'local' })
    user.value = null
    profile.value = null
  }

  return { user, profile, ready, start, loadProfile, signIn, signUp, signOut }
})
