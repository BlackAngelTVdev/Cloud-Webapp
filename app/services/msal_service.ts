import { createHash, randomBytes, timingSafeEqual } from 'node:crypto'
import { ConfidentialClientApplication, LogLevel, PublicClientApplication } from '@azure/msal-node'
import env from '#start/env'

/**
 * Client MSAL (Microsoft Entra ID) partagé.
 *
 * Les clés sont lues dans les variables d'environnement :
 * AZURE_CLIENT_ID, AZURE_CLIENT_SECRET, AZURE_TENANT_ID.
 * AZURE_REDIRECT_URI / AZURE_POST_LOGOUT_REDIRECT_URI sont optionnelles :
 * si elles sont absentes, les URLs sont reconstruites depuis la requête.
 */
export const MICROSOFT_SCOPES = ['openid', 'profile', 'email']
export const MICROSOFT_CALLBACK_PATH = '/auth/microsoft/callback'
export const MICROSOFT_STATE_SESSION_KEY = 'microsoft_auth_state'
export const MICROSOFT_PKCE_SESSION_KEY = 'microsoft_auth_pkce'

let msalClient: ConfidentialClientApplication | null = null
let msalPublicClient: PublicClientApplication | null = null

/**
 * Indique si les trois variables indispensables à MSAL sont présentes.
 * Permet aux routes de répondre proprement au lieu de planter avant configuration.
 */
export function isMicrosoftAuthConfigured(): boolean {
  return Boolean(
    env.get('AZURE_CLIENT_ID') && env.get('AZURE_CLIENT_SECRET') && env.get('AZURE_TENANT_ID')
  )
}

export function getMsalClient(): ConfidentialClientApplication {
  const clientId = env.get('AZURE_CLIENT_ID')
  const clientSecret = env.get('AZURE_CLIENT_SECRET')
  const tenantId = env.get('AZURE_TENANT_ID')

  if (!clientId || !clientSecret || !tenantId) {
    throw new Error(
      'MSAL incomplet : AZURE_CLIENT_ID, AZURE_CLIENT_SECRET et AZURE_TENANT_ID sont requis dans le .env'
    )
  }

  if (!msalClient) {
    msalClient = new ConfidentialClientApplication({
      auth: {
        clientId,
        clientSecret,
        authority: `https://login.microsoftonline.com/${tenantId}`,
      },
      system: {
        loggerOptions: {
          // On reste silencieux : jamais de token ni de données personnelles dans les logs.
          loggerCallback: () => {},
          piiLoggingEnabled: false,
          logLevel: LogLevel.Error,
        },
      },
    })
  }

  return msalClient
}

/**
 * Variante "client public" (sans secret), utilisée en repli quand Entra ID
 * considère l'URL de retour comme celle d'une application monopage et refuse
 * l'échange côté serveur avec secret (AADSTS9002325 / AADSTS700025).
 */
function getPublicClient(): PublicClientApplication {
  const clientId = env.get('AZURE_CLIENT_ID')
  const tenantId = env.get('AZURE_TENANT_ID')

  if (!clientId || !tenantId) {
    throw new Error('MSAL incomplet : AZURE_CLIENT_ID et AZURE_TENANT_ID sont requis dans le .env')
  }

  if (!msalPublicClient) {
    msalPublicClient = new PublicClientApplication({
      auth: {
        clientId,
        authority: `https://login.microsoftonline.com/${tenantId}`,
      },
      system: {
        loggerOptions: {
          loggerCallback: () => {},
          piiLoggingEnabled: false,
          logLevel: LogLevel.Error,
        },
      },
    })
  }

  return msalPublicClient
}

/**
 * `state` anti-CSRF, stocké en session puis revérifié au retour de Microsoft.
 */
export function createState(): string {
  return randomBytes(32).toString('base64url')
}

export function isValidState(expected: unknown, received: unknown): boolean {
  if (typeof expected !== 'string' || typeof received !== 'string') return false

  const expectedBuffer = Buffer.from(expected)
  const receivedBuffer = Buffer.from(received)
  if (expectedBuffer.length !== receivedBuffer.length) return false

  return timingSafeEqual(expectedBuffer, receivedBuffer)
}

/**
 * Paire PKCE (RFC 7636) : `verifier` reste en session, `challenge` part dans
 * l'URL d'autorisation. Indispensable dès que l'URL de retour est déclarée
 * en "Single-page application" dans Entra ID, sinon Microsoft refuse
 * l'échange du code côté serveur (AADSTS9002325).
 */
export function createPkceCodes() {
  const verifier = randomBytes(32).toString('base64url')
  const challenge = createHash('sha256').update(verifier).digest('base64url')
  return { verifier, challenge }
}

/**
 * PHASE 1 : URL de redirection vers la page de connexion Microsoft.
 */
export async function buildAuthorizationUrl(
  redirectUri: string,
  state: string,
  codeChallenge: string
): Promise<string> {
  return getMsalClient().getAuthCodeUrl({
    scopes: MICROSOFT_SCOPES,
    redirectUri,
    state,
    codeChallenge,
    codeChallengeMethod: 'S256',
    prompt: 'select_account',
  })
}

/**
 * PHASE 2 : échange du code d'autorisation contre des tokens (id_token + access_token).
 */
export async function acquireTokenByCode(redirectUri: string, code: string, codeVerifier?: string) {
  const request = {
    scopes: MICROSOFT_SCOPES,
    redirectUri,
    code,
    codeVerifier,
  }

  try {
    return await getMsalClient().acquireTokenByCode(request)
  } catch (error) {
    if (!codeVerifier || !isPublicClientRejection(error)) {
      throw error
    }

    // L'URL de retour est de type "application monopage" : Entra ID attend un
    // client public avec PKCE, sans secret. On rejoue l'échange ainsi.
    return getPublicClient().acquireTokenByCode(request)
  }
}

function isPublicClientRejection(error: unknown) {
  const details = error as { errorCode?: unknown; subError?: unknown; errorMessage?: unknown }
  const haystack = [details?.errorCode, details?.subError, details?.errorMessage]
    .filter((value): value is string => typeof value === 'string')
    .join(' ')

  // Un secret invalide ou expiré n'est pas un problème de type de client :
  // inutile de rejouer sans secret, le message d'origine est plus utile.
  if (haystack.includes('7000215') || haystack.includes('7000222')) {
    return false
  }

  return ['9002325', '700025', '7000218', 'invalid_client'].some((code) => haystack.includes(code))
}

/**
 * Déconnexion côté Microsoft (déconnecte aussi la session Entra ID du navigateur).
 */
export function buildLogoutUrl(postLogoutRedirectUri: string): string {
  const tenantId = env.get('AZURE_TENANT_ID') ?? 'common'
  const baseUrl = `https://login.microsoftonline.com/${tenantId}/oauth2/v2.0/logout`
  return `${baseUrl}?post_logout_redirect_uri=${encodeURIComponent(postLogoutRedirectUri)}`
}
