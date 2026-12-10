import mail from '@adonisjs/mail/services/main'
import env from '#start/env'

/**
 * Envoi de mail via la Function App Azure (`mailer/`), qui détient les
 * identifiants SMTP. L'App Service ne fait qu'un POST HTTPS avec le HTML
 * déjà rendu par le webapp (le template Edge et son i18n restent ici).
 *
 * Repli local : si MAIL_FUNCTION_URL n'est pas défini (dev, tests), on envoie
 * directement en SMTP avec config/mail.ts, comme avant.
 */

export type MailPayload = {
  to: string
  subject: string
  html: string
  from?: string
}

const FUNCTION_TIMEOUT_MS = 10_000

let warnedDisabled = false
let disabledDueToAuth = false

function mailFunctionUrl() {
  return (env.get('MAIL_FUNCTION_URL') || '').trim()
}

function mailFunctionKey() {
  return (env.get('MAIL_FUNCTION_KEY') || '').trim()
}

function defaultFrom() {
  return (env.get('MAIL_FROM_ADDRESS') || env.get('SMTP_USERNAME') || '').trim()
}

function isLocalSmtpConfigured() {
  const host = (env.get('SMTP_HOST') || '').trim()
  const user = (env.get('SMTP_USERNAME') || '').trim()
  const pass = (env.get('SMTP_PASSWORD') || '').trim()
  return !!(host && user && pass)
}

function warnDisabledOnce(message: string) {
  if (warnedDisabled) return
  warnedDisabled = true
  console.warn(message)
}

/**
 * Appelle la Function App. N'échoue jamais l'appelant : une réservation ne
 * doit pas être annulée parce que le mail n'est pas parti.
 */
async function sendViaFunction(payload: MailPayload, url: string) {
  const controller = new AbortController()
  const timeout = setTimeout(() => controller.abort(), FUNCTION_TIMEOUT_MS)

  try {
    const response = await fetch(url, {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        ...(mailFunctionKey() ? { 'x-functions-key': mailFunctionKey() } : {}),
      },
      body: JSON.stringify({ ...payload, from: payload.from || defaultFrom() }),
      signal: controller.signal,
    })

    if (response.ok) return

    const body = await response.text().catch(() => '')

    if (response.status === 401 || response.status === 403) {
      disabledDueToAuth = true
      console.error(
        'Mailer: clé de fonction refusée (401/403). Vérifie MAIL_FUNCTION_KEY. Envoi de mail désactivé.'
      )
      return
    }

    console.error(`Mailer: échec HTTP ${response.status}`, body)
  } catch (error) {
    const err = error as any
    console.error(
      err?.name === 'AbortError'
        ? `Mailer: délai dépassé (${FUNCTION_TIMEOUT_MS} ms) sur ${url}`
        : 'Mailer: appel de la fonction impossible',
      error
    )
  } finally {
    clearTimeout(timeout)
  }
}

/**
 * Envoie un mail. Ne lève jamais : en cas d'échec, l'erreur est journalisée.
 */
export async function sendMail(payload: MailPayload): Promise<void> {
  if (disabledDueToAuth) return

  const url = mailFunctionUrl()

  if (url) {
    await sendViaFunction(payload, url)
    return
  }

  // --- Repli local (dev / tests) ---
  if (!isLocalSmtpConfigured()) {
    warnDisabledOnce(
      'Mailer non configuré (MAIL_FUNCTION_URL ou SMTP_HOST/SMTP_USERNAME/SMTP_PASSWORD). Envoi de mail désactivé.'
    )
    return
  }

  try {
    await mail.use('smtp').send((message) => {
      message
        .to(payload.to)
        .from(payload.from || defaultFrom())
        .subject(payload.subject)
        .html(payload.html)
    })
  } catch (error) {
    const anyError = error as any
    if (anyError?.code === 'EAUTH') {
      console.error(
        'Erreur SMTP: authentification échouée (EAUTH). Vérifie SMTP_HOST/SMTP_PORT/SMTP_USERNAME/SMTP_PASSWORD (et SMTP_SECURE si port 465).'
      )
      disabledDueToAuth = true
    }
    console.error('Erreur avec le mailer smtp', error)
  }
}
