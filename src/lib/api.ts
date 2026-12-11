// Every call returns data or throws an AppError whose message is ready for the screen.
import { supabase } from './supabase'
import type { Database } from '../types/database'

const MESSAGES: Record<string, string> = {
  // session
  NOT_SIGNED_IN: 'Tu sesión terminó. Vuelve a entrar.',
  invalid_credentials: 'El correo o la contraseña no coinciden.',
  user_already_exists: 'Ya hay una cuenta con ese correo. Inicia sesión.',
  email_exists: 'Ya hay una cuenta con ese correo. Inicia sesión.',
  weak_password: 'Usa una contraseña de al menos 6 caracteres.',
  email_address_invalid: 'Ese correo no es válido.',
  email_not_confirmed: 'Falta confirmar tu correo. Abre el mensaje que te mandamos.',
  over_request_rate_limit: 'Hiciste muchos intentos. Espera un momento.',
  over_email_send_rate_limit: 'Se mandaron muchos correos. Intenta más tarde.',
  // profile, phone and account
  NO_PROFILE: 'Primero completa tus datos en Mi cuenta.',
  PHONE_NOT_VERIFIED: 'Falta verificar el teléfono.',
  ALREADY_VERIFIED: 'Tu teléfono ya está verificado.',
  PHONE_TAKEN: 'Ese teléfono ya está verificado en otra cuenta.',
  WAIT_A_MINUTE: 'Espera un minuto antes de pedir otro código.',
  TOO_MANY_CODES: 'Pediste varios códigos. Intenta en una hora.',
  WRONG_CODE: 'Ese código no es correcto.',
  CODE_EXPIRED: 'El código venció. Pide uno nuevo.',
  MESSAGE_NOT_SENT: 'No se pudo mandar el código. Revisa el número e intenta de nuevo.',
  INVALID_CLABE: 'La CLABE no es correcta. Revisa los 18 dígitos.',
  INVALID_HOLDER: 'Escribe el nombre del titular como aparece en el banco.',
  ACCOUNT_IN_PROGRESS: 'Ya tienes una cuenta en revisión.',
  TOO_MANY_ACCOUNTS: 'Registraste varias cuentas hoy. Intenta mañana.',
  ACCOUNTS_CLOSED: 'El registro de cuentas todavía está limitado a invitados de la prueba.',
  NO_ACTIVE_ACCOUNT: 'Falta una cuenta activa para recibir el dinero.',
  // networks and tandas
  INVITE_NOT_VALID: 'Esta invitación ya no sirve. Pide un link nuevo.',
  NOT_A_MEMBER: 'No eres parte de esta red.',
  TERMS_REQUIRED: 'Acepta las reglas para continuar.',
  HAS_DEBT: 'Hay una deuda pendiente de otra tanda.',
  ABOVE_LEVEL_LIMIT: 'La cuota es más alta de lo que permite el nivel.',
  TOO_MANY_TANDAS: 'Ya estás en el máximo de tandas que permite tu nivel.',
  TANDA_CLOSED: 'Esta tanda ya no acepta cambios.',
  TANDA_FULL: 'La tanda ya está completa.',
  TANDA_NOT_FULL: 'Todavía faltan personas.',
  START_DATE_IN_PAST: 'Elige una fecha de hoy en adelante.',
  NOT_ORGANIZER: 'Solo quien organiza la tanda puede hacer esto.',
  // payments
  PAYMENT_NOT_FOUND: 'No encontramos este pago.',
  PAYMENT_CLOSED: 'Este pago ya no está pendiente.',
  PAYEE_ON_HOLD: 'Quien recibe este pago va atrasado. Espera: tu pago no cuenta como tarde.',
  PAYEE_WITHOUT_ACCOUNT: 'Quien recibe no tiene una cuenta activa. Avísale.',
  PEY_NOT_CONFIGURED: 'Los pagos con CoDi todavía no están activos.',
  PEY_BUSY: 'Hay muchas solicitudes. Intenta en un momento.',
  PEY_UNAVAILABLE: 'No se pudo conectar con CoDi. Intenta de nuevo.',
  // generic
  '23514': 'Hay un dato que no es válido. Revísalo.',
  '42501': 'No tienes permiso para ver esto.',
  OFFLINE: 'No hay conexión. Revisa tu internet e intenta de nuevo.',
}
const FALLBACK = 'Algo salió mal. Intenta de nuevo.'

export class AppError extends Error {
  constructor(public code: string) {
    super(MESSAGES[code] ?? FALLBACK)
  }
}

export function toAppError(e: unknown): AppError {
  if (e instanceof AppError) return e
  const { code, message, name } = (e ?? {}) as { code?: string; message?: string; name?: string }
  // Our SQL functions raise the code as the message.
  if (code === 'P0001' && message) return new AppError(message)
  if (/fetch|network/i.test(`${name} ${message}`) && !code) return new AppError('OFFLINE')
  return new AppError(code ?? 'UNKNOWN')
}
export const errorText = (e: unknown): string => toAppError(e).message

type Fns = Database['public']['Functions']

export async function rpc<N extends keyof Fns & string>(name: N, args: Fns[N]['Args']): Promise<Fns[N]['Returns']> {
  const { data, error } = await supabase.rpc(name, args as never)
  if (error) throw toAppError(error)
  return data as Fns[N]['Returns']
}

/** Awaits a query and throws its error. */
export async function read<T>(query: PromiseLike<{ data: T; error: unknown }>): Promise<NonNullable<T>> {
  const { data, error } = await query
  if (error) throw toAppError(error)
  return data as NonNullable<T>
}

async function invoke<T>(name: string, body: Record<string, unknown>): Promise<T> {
  const { data, error } = await supabase.functions.invoke(name, { body })
  if (!error) return data as T
  const res = (error as { context?: unknown }).context
  if (res instanceof Response) throw new AppError((await res.json().catch(() => null))?.code ?? 'UNKNOWN')
  throw new AppError('OFFLINE')
}

export interface PayoutAccount { holder_name: string; bank: string | null; last4: string; status: string }
export interface Accounts { active: PayoutAccount | null; in_progress: PayoutAccount | null; failed: PayoutAccount | null }
export interface Charge { id: string; channel: 'qr' | 'push'; qr_content: string | null; expires_at: string }

export const api = {
  sendCode: () => invoke<{ sent: true }>('verify-phone', { action: 'send' }),
  confirmCode: (code: string) => invoke<{ verified: true }>('verify-phone', { action: 'confirm', code }),
  viewAccounts: () => invoke<Accounts>('payout-account', { action: 'view' }),
  registerAccount: (a: { clabe: string; holder_name: string; accept_terms: boolean }) =>
    invoke<Accounts>('payout-account', { action: 'register', ...a }),
  createCharge: (payment_id: string, channel: 'qr' | 'push') => invoke<Charge>('create-charge', { payment_id, channel }),
  checkCharge: (charge_id: string) => invoke<{ paid: boolean }>('check-charge', { charge_id }),
  simulatePayment: (charge_id: string) => invoke('simulate-payment', { charge_id }),
}
