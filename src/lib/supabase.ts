import { createClient } from '@supabase/supabase-js'
import type { Database } from '../types/database'

// Placeholders let the public pages load even if the variables are missing.
export const supabase = createClient<Database>(
  import.meta.env.VITE_SUPABASE_URL || 'http://localhost:55321',
  import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY || 'missing-key',
)
