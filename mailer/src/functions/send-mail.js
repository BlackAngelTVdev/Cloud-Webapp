import { app } from '@azure/functions'
import nodemailer from 'nodemailer'

/**
 * Route HTTP POST /api/send-mail
 *
 * Relais SMTP minimal : le webapp AdonisJS rend le HTML du mail et envoie
 * { to, subject, html, from? }. Seule cette fonction connaît les identifiants
 * SMTP (app settings de la Function App), l'App Service n'en a plus besoin.
 *
 * Authentification : authLevel 'function' -> la plateforme exige la clé
 * (header x-functions-key ou ?code=...). Un appel sans clé est rejeté en 401
 * avant même d'entrer dans le handler.
 */

const MAX_HTML_BYTES = 200 * 1024
const MAX_SUBJECT_LENGTH = 200
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/
const ACCOUNT_SUFFIXES = ['', '2', '3', '4', '5', '6', '7', '8', '9', '10']

function readString(value) {
  return typeof value === 'string' ? value.trim() : ''
}

/**
 * Comptes SMTP configurés, dans l'ordre : SMTP_*, SMTP2_*, ... SMTP10_*.
 * Plusieurs comptes permettent de contourner le quota d'un fournisseur ;
 * l'ordre est mélangé à chaque appel, comme le faisait le pool côté AdonisJS.
 */
function readSmtpAccounts() {
  const accounts = []

  for (const suffix of ACCOUNT_SUFFIXES) {
    const host = readString(process.env[`SMTP${suffix}_HOST`])
    const user = readString(process.env[`SMTP${suffix}_USERNAME`])
    const pass = process.env[`SMTP${suffix}_PASSWORD`] ?? ''

    if (!host || !user || !pass) continue

    const port = Number(process.env[`SMTP${suffix}_PORT`] || 587)
    const secure = /^(1|true|yes|on)$/i.test(readString(process.env[`SMTP${suffix}_SECURE`] || ''))

    accounts.push({
      host,
      port: Number.isFinite(port) ? port : 587,
      secure,
      auth: { user, pass },
    })
  }

  // Mélange de Fisher-Yates : répartit la charge entre les comptes.
  for (let i = accounts.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1))
    ;[accounts[i], accounts[j]] = [accounts[j], accounts[i]]
  }

  return accounts
}

function validatePayload(payload) {
  const to = readString(payload?.to)
  const subject = readString(payload?.subject)
  const html = typeof payload?.html === 'string' ? payload.html : ''
  const from = readString(payload?.from)

  if (!EMAIL_RE.test(to)) return { error: 'Champ "to" invalide (adresse email attendue).' }
  if (!subject) return { error: 'Champ "subject" manquant.' }
  if (subject.length > MAX_SUBJECT_LENGTH) {
    return { error: `Champ "subject" trop long (max ${MAX_SUBJECT_LENGTH} caractères).` }
  }
  if (!html.trim()) return { error: 'Champ "html" manquant.' }
  if (Buffer.byteLength(html, 'utf8') > MAX_HTML_BYTES) {
    return { error: `Champ "html" trop volumineux (max ${MAX_HTML_BYTES / 1024} Ko).` }
  }
  if (from && !EMAIL_RE.test(from)) return { error: 'Champ "from" invalide.' }

  return { value: { to, subject, html, from } }
}

async function sendMail({ to, subject, html, from }, accounts) {
  const errors = []

  for (const account of accounts) {
    const transporter = nodemailer.createTransport({
      ...account,
      // Un seul envoi par invocation : la connexion n'est pas réutilisée.
      pool: false,
      connectionTimeout: 10_000,
      greetingTimeout: 10_000,
      socketTimeout: 20_000,
    })

    try {
      await transporter.sendMail({
        from: from || readString(process.env.MAIL_FROM) || account.auth.user,
        to,
        subject,
        html,
      })
      return
    } catch (error) {
      errors.push({ host: account.host, code: error?.code, message: error?.message })
    } finally {
      transporter.close()
    }
  }

  const error = new Error('Aucun compte SMTP n’a pu envoyer le mail.')
  error.details = errors
  throw error
}

app.http('send-mail', {
  methods: ['POST'],
  authLevel: 'function',
  route: 'send-mail',
  handler: async (request, context) => {
    let payload
    try {
      payload = await request.json()
    } catch {
      return { status: 400, jsonBody: { error: 'Corps JSON invalide.' } }
    }

    const { error: validationError, value } = validatePayload(payload)
    if (validationError) {
      return { status: 400, jsonBody: { error: validationError } }
    }

    const accounts = readSmtpAccounts()
    if (accounts.length === 0) {
      context.error('Aucun compte SMTP configuré (SMTP_HOST/SMTP_USERNAME/SMTP_PASSWORD).')
      return { status: 500, jsonBody: { error: 'Service mail non configuré.' } }
    }

    try {
      await sendMail(value, accounts)
      context.log(`Mail envoyé à ${value.to} (${value.subject}).`)
      return { status: 202, jsonBody: { status: 'sent' } }
    } catch (error) {
      // Les détails SMTP restent dans les logs, jamais dans la réponse HTTP.
      context.error('Échec de l’envoi du mail', error?.details ?? error)
      return { status: 502, jsonBody: { error: 'Envoi du mail impossible.' } }
    }
  },
})
