#requires -version 7.0
<#
.SYNOPSIS
  Teste directement la Function App du mailer (POST /api/send-mail).

.DESCRIPTION
  Équivalent PowerShell du curl de diagnostic : envoie un mail de test et
  affiche le code HTTP + la réponse JSON.
  La clé est lue depuis mailer/secrets.local.ps1 si -Key n'est pas fourni,
  sinon elle est demandée (saisie masquée).

  Codes retournés par la fonction :
    202  mail accepté par le SMTP
    400  payload invalide (to / subject / html)
    401  clé de fonction absente ou fausse
    500  aucun compte SMTP configuré côté Function App
    502  le SMTP a refusé l'envoi (identifiants, quota, IP bloquée)

.EXAMPLE
  ./test-mail.ps1 -To moi@exemple.ch

.EXAMPLE
  ./test-mail.ps1 -To moi@exemple.ch -Subject 'Test' -Html '<p>Salut</p>'
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string] $To,

    [string] $Subject = 'Test mailer JDJP',

    [string] $Html = '<p>Test envoye depuis PowerShell.</p>',

    [string] $Url = 'https://jdjp-mailer.azurewebsites.net/api/send-mail',

    [string] $SecretsFile = (Join-Path $PSScriptRoot 'secrets.local.ps1'),

    [string] $Key
)

$ErrorActionPreference = 'Stop'

# --- Clé de fonction -------------------------------------------------------
if (-not $Key -and (Test-Path -LiteralPath $SecretsFile)) {
    $raw = Get-Content -Raw -LiteralPath $SecretsFile
    $match = [regex]::Match($raw, "MAIL_FUNCTION_KEY\s+--body\s+'([^']+)'")
    if ($match.Success) { $Key = $match.Groups[1].Value }
}

if (-not $Key) {
    $secure = Read-Host -MaskInput 'Cle de fonction MAIL_FUNCTION_KEY'
    $Key = $secure
}

if (-not $Key) {
    throw "Cle de fonction introuvable. Passe -Key ou renseigne $SecretsFile."
}

# --- Appel ----------------------------------------------------------------
$payload = @{ to = $To; subject = $Subject; html = $Html } | ConvertTo-Json -Compress
$bytes = [System.Text.Encoding]::UTF8.GetBytes($payload)

Write-Host "POST $Url" -ForegroundColor Cyan
Write-Host "  to      : $To"
Write-Host "  subject : $Subject"

try {
    $response = Invoke-RestMethod -Method Post -Uri $Url `
        -Headers @{ 'x-functions-key' = $Key } `
        -ContentType 'application/json; charset=utf-8' `
        -Body $bytes `
        -TimeoutSec 45

    Write-Host 'OK - mail accepte par le SMTP (HTTP 202)' -ForegroundColor Green
    $response | ConvertTo-Json -Depth 5
}
catch {
    $status = $null
    if ($_.Exception.Response) {
        $status = [int] $_.Exception.Response.StatusCode
    }

    # PS 7 : le corps de la réponse est dans ErrorDetails.
    $detail = $_.ErrorDetails.Message
    if (-not $detail -and $_.Exception.Response) {
        $stream = $_.Exception.Response.GetResponseStream()
        if ($stream) {
            $detail = (New-Object System.IO.StreamReader($stream)).ReadToEnd()
        }
    }

    Write-Host ("ECHEC - HTTP {0}" -f ($(if ($null -ne $status) { $status } else { '?' }))) -ForegroundColor Red
    if ($detail) { Write-Host $detail }
    Write-Host $_.Exception.Message -ForegroundColor DarkGray

    switch ($status) {
        400 { Write-Host 'Verifie que -To est une adresse valide et -Html non vide.' }
        401 { Write-Host 'Cle refusee : regenere-la (azure-setup.ps1) ou verifie MAIL_FUNCTION_KEY.' }
        500 { Write-Host 'Aucun compte SMTP dans les app settings de jdjp-mailer.' }
        502 { Write-Host 'SMTP en echec : voir les logs de la Function App (az webapp log tail -n jdjp-mailer).' }
    }

    exit 1
}
