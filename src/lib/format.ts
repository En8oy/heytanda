export const pesos = (cents: number): string =>
  (cents / 100).toLocaleString('es-MX', { style: 'currency', currency: 'MXN', minimumFractionDigits: cents % 100 ? 2 : 0 })

/** '2026-12-18' -> 'vie 18 dic'. Noon avoids jumping a day with the time zone. */
export const shortDate = (iso: string): string =>
  new Date(`${iso.slice(0, 10)}T12:00:00`).toLocaleDateString('es-MX', { weekday: 'short', day: 'numeric', month: 'short' }).replace(/[.,]/g, '')

export const today = (): string => new Date().toLocaleDateString('en-CA', { timeZone: 'America/Mexico_City' })

export const FREQUENCY: Record<string, string> = { weekly: 'Cada semana', biweekly: 'Cada 14 días', monthly: 'Cada mes' }
export const firstName = (name: string): string => name.split(' ')[0]
