import { ref } from 'vue'
import { errorText } from './api'

/** One action at a time, with its busy flag and its error ready for the screen. */
export function useAsync() {
  const busy = ref(false)
  const error = ref('')
  async function run(fn: () => Promise<unknown>): Promise<boolean> {
    if (busy.value) return false
    busy.value = true
    error.value = ''
    try {
      await fn()
      return true
    } catch (e) {
      error.value = errorText(e)
      return false
    } finally {
      busy.value = false
    }
  }
  return { busy, error, run }
}
