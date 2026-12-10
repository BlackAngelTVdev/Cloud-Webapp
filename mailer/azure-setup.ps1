#!/usr/bin/env pwsh
<#
  Configure la Function App du mailer (Storage Account, Function App,
  App Settings SMTP, clé et secrets GitHub) en une seule commande.

  Les identifiants SMTP ne sont PAS écrits ici. Ils sont lus, dans cet ordre :
    1. paramètres -SmtpHost / -SmtpUsername / -SmtpPassword (utile en Azure
       Cloud Shell, où le dépôt et le .env ne sont pas présents) ;
    2. variables d'environnement SMTP_* ;
    3. `.env` du projet (fonctionne sur un poste où le dépôt est cloné).

  Usage sur un poste avec le dépôt :
    ./azure-setup.ps1
    ./azure-setup.ps1 -Reset              # efface TOUT (site, plans orphelins, stockage) puis recrée
    ./azure-setup.ps1 -Replace            # supprime la ressource homonyme puis recrée
    ./azure-setup.ps1 -Name jdjp-mailer-ch

  Usage dans Azure Cloud Shell (fichier téléversé avec le bouton Upload) :
    ./azure-setup.ps1 -Reset -SmtpHost mail.infomaniak.com `
      -SmtpUsername noreply@je-prete-je-donne.ch -SmtpPassword '***'
#>
[CmdletBinding()]
param(
  [string]$ResourceGroup = 'rg-rubroc',
  [string]$Name = 'jdjp-mailer',
  [string]$Storage = 'jdjpfunstorage',
  [string]$Location = 'switzerlandnorth',
  [string]$From = '',
  [string]$SmtpHost = '',
  [string]$SmtpPort = '',
  [string]$SmtpSecure = '',
  [string]$SmtpUsername = '',
  [string]$SmtpPassword = '',
  [string]$Repo = 'BlackAngelTVdev/Cloud-Webapp',
  [switch]$Replace,
  [switch]$Reset
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent

function Write-Step([string]$Text) {
  Write-Host ""
  Write-Host "== $Text" -ForegroundColor Cyan
}

function Invoke-Az {
  param([Parameter(ValueFromRemainingArguments = $true)][string[]]$AzArgs)
  & az @AzArgs
  if ($LASTEXITCODE -ne 0) {
    throw "Échec : az $($AzArgs -join ' ') (code $LASTEXITCODE)"
  }
}

function Read-DotEnv([string]$Path) {
  $cfg = @{}
  if (-not (Test-Path -LiteralPath $Path)) { return $cfg }
  foreach ($line in Get-Content -LiteralPath $Path -Encoding UTF8) {
    if ($line -match '^\s*#' -or $line -notmatch '=') { continue }
    if ($line -match '^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*?)\s*$') {
      $value = $matches[2]
      if ($value.Length -ge 2) {
        $first = $value.Substring(0, 1)
        $last = $value.Substring($value.Length - 1, 1)
        if (($first -eq '"' -and $last -eq '"') -or ($first -eq "'" -and $last -eq "'")) {
          $value = $value.Substring(1, $value.Length - 2)
        }
      }
      $cfg[$matches[1]] = $value
    }
  }
  return $cfg
}

# ---------------------------------------------------------------------------
# 0. Identifiants SMTP depuis .env
# ---------------------------------------------------------------------------
Write-Step "0/6 Identifiants SMTP"
$envFile = Join-Path $repoRoot '.env'
$cfg = Read-DotEnv $envFile

function Resolve-Setting([string]$Value, [string]$EnvName) {
  if ($Value) { return $Value }
  $fromEnv = [Environment]::GetEnvironmentVariable($EnvName)
  if ($fromEnv) { return $fromEnv }
  return $cfg[$EnvName]
}

$smtpHost = Resolve-Setting $SmtpHost 'SMTP_HOST'
$smtpPort = Resolve-Setting $SmtpPort 'SMTP_PORT'
$smtpSecure = Resolve-Setting $SmtpSecure 'SMTP_SECURE'
$smtpUser = Resolve-Setting $SmtpUsername 'SMTP_USERNAME'
$smtpPass = Resolve-Setting $SmtpPassword 'SMTP_PASSWORD'
if (-not $From) { $From = Resolve-Setting '' 'MAIL_FROM_ADDRESS' }
if (-not $From) { $From = 'Je donne ou je prête <noreply@je-prete-je-donne.ch>' }

$missing = @()
if (-not $smtpHost) { $missing += 'SMTP_HOST' }
if (-not $smtpUser) { $missing += 'SMTP_USERNAME' }
if (-not $smtpPass) { $missing += 'SMTP_PASSWORD' }
if ($missing.Count -gt 0) {
  $hint = if (Test-Path -LiteralPath $envFile) { "absents de $envFile et des paramètres" } else { "absents des paramètres (pas de .env ici : Azure Cloud Shell ?)" }
  throw @"
Identifiants SMTP manquants : $($missing -join ', ') — $hint.
Sur un poste avec le dépôt : renseigner le .env.
Dans Azure Cloud Shell : les passer en paramètres, par exemple
  ./azure-setup.ps1 -Reset -SmtpHost mail.infomaniak.com -SmtpUsername noreply@je-prete-je-donne.ch -SmtpPassword 'motdepasse'
"@
}
if (-not $smtpPort) { $smtpPort = '587' }
if (-not $smtpSecure) { $smtpSecure = 'false' }
Write-Host "  $smtpHost`:$smtpPort (utilisateur $smtpUser, secure=$smtpSecure, expéditeur $From)"

Write-Step "Vérification de la connexion Azure"
$account = & az account show --query "name" -o tsv 2>$null
if ($LASTEXITCODE -ne 0 -or -not $account) { throw "Non connecté : lancez 'az login'." }
Write-Host "  abonnement : $account"

# ---------------------------------------------------------------------------
# 1. Le nom est-il déjà pris ?
# ---------------------------------------------------------------------------
Write-Step "1/6 Nom '$Name' dans le groupe $ResourceGroup"
$existingId = & az resource list -g $ResourceGroup --query "[?name=='$Name'].id" -o tsv
$existingKind = & az resource list -g $ResourceGroup --query "[?name=='$Name'].kind" -o tsv
$existingLoc = & az resource list -g $ResourceGroup --query "[?name=='$Name'].location" -o tsv
$existingType = & az resource list -g $ResourceGroup --query "[?name=='$Name'].type" -o tsv

if ($Reset) {
  Write-Host "  -Reset : suppression de tout ce qui a été créé pour le mailer." -ForegroundColor Yellow

  foreach ($resId in @($existingId -split "\r?\n" | Where-Object { $_ })) {
    Write-Host "  suppression $resId"
    Invoke-Az resource delete --ids $resId
  }

  # Plans App Service sans application : restes d'une création interrompue.
  # Le plan de l'app 'jdjp' héberge un site, il n'est donc jamais touché.
  $plans = & az appservice plan list -g $ResourceGroup --query "[].{id:id,name:name}" -o json | ConvertFrom-Json
  foreach ($plan in @($plans)) {
    if (-not $plan) { continue }
    $siteCount = & az appservice plan show --ids $plan.id --query numberOfSites -o tsv 2>$null
    if ($siteCount -eq '0' -and $plan.name -notmatch 'jdjp') {
      Write-Host "  suppression du plan orphelin $($plan.name)" -ForegroundColor Yellow
      Invoke-Az resource delete --ids $plan.id
    }
  }

  $storageId = & az resource list -g $ResourceGroup --query "[?name=='$Storage' && type=='Microsoft.Storage/storageAccounts'].id" -o tsv
  if ($storageId) {
    Write-Host "  suppression du Storage Account $Storage" -ForegroundColor Yellow
    Invoke-Az resource delete --ids $storageId
  }

  for ($i = 0; $i -lt 60; $i++) {
    Start-Sleep -Seconds 5
    $still = & az resource list -g $ResourceGroup --query "[?name=='$Name'].id" -o tsv
    if (-not $still) { break }
  }
  if ($still) { throw "La ressource $Name existe toujours après suppression." }

  $existingId = ''
  $existingKind = ''
  $existingType = ''
  $existingLoc = ''
  Write-Host "  tout est supprimé, on repart de zéro." -ForegroundColor Green
}

$skipCreate = $false
if ($existingId) {
  Write-Host "  déjà présent : $existingType / kind=$existingKind dans $existingLoc" -ForegroundColor Yellow
  if ($existingKind -match 'functionapp') {
    Write-Host "  -> Function App existante réutilisée, pas de création." -ForegroundColor Green
    if ($existingLoc -ne $Location) {
      Write-Host "     (région $existingLoc au lieu de $Location : ~150 ms de latence en plus par appel, sans autre effet)" -ForegroundColor Yellow
    }
    $skipCreate = $true
  }
  elseif ($Replace) {
    Write-Host "  -> suppression (-Replace) ..." -ForegroundColor Yellow
    Invoke-Az resource delete --ids $existingId
    for ($i = 0; $i -lt 60; $i++) {
      Start-Sleep -Seconds 5
      $still = & az resource list -g $ResourceGroup --query "[?name=='$Name'].id" -o tsv
      if (-not $still) { break }
    }
    if ($still) { throw "La ressource $Name existe toujours après suppression." }
    Write-Host "  -> supprimée." -ForegroundColor Green
  }
  else {
    throw @"
Le nom '$Name' est déjà pris ($existingType dans $existingLoc).
Deux solutions :
  ./mailer/azure-setup.ps1 -Replace            # supprime cette ressource puis recrée
  ./mailer/azure-setup.ps1 -Name jdjp-mailer-ch # autre nom (penser à FUNCTION_APP_NAME dans le workflow)
"@
  }
}
else {
  Write-Host "  libre." -ForegroundColor Green
}

# ---------------------------------------------------------------------------
# 2. Storage Account (obligatoire pour une Function App)
# ---------------------------------------------------------------------------
Write-Step "2/6 Storage Account $Storage"
Invoke-Az storage account create -g $ResourceGroup -n $Storage -l $Location --sku Standard_LRS --only-show-errors
Write-Host "  ok." -ForegroundColor Green

# ---------------------------------------------------------------------------
# 3. Function App (Linux, Node 22, plan Consumption)
# ---------------------------------------------------------------------------
Write-Step "3/6 Function App $Name"
if ($skipCreate) {
  Write-Host "  déjà en place." -ForegroundColor Green
}
else {
  Invoke-Az functionapp create -g $ResourceGroup -n $Name -s $Storage `
    --consumption-plan-location $Location `
    --runtime node --runtime-version 22 --functions-version 4 --os-type Linux
  Write-Host "  créée." -ForegroundColor Green
}

# ---------------------------------------------------------------------------
# 4. App Settings SMTP (les secrets ne quittent plus Azure)
# ---------------------------------------------------------------------------
Write-Step "4/6 App Settings SMTP"
Invoke-Az functionapp config appsettings set -g $ResourceGroup -n $Name --only-show-errors --settings `
  "SMTP_HOST=$smtpHost" `
  "SMTP_PORT=$smtpPort" `
  "SMTP_SECURE=$smtpSecure" `
  "SMTP_USERNAME=$smtpUser" `
  "SMTP_PASSWORD=$smtpPass" `
  "MAIL_FROM=$From" | Out-Null
Write-Host "  appliqués." -ForegroundColor Green

# ---------------------------------------------------------------------------
# 5. Clé de fonction + profil de publication
# ---------------------------------------------------------------------------
Write-Step "5/6 Clé et profil de publication"
$key = $null
for ($i = 0; $i -lt 24 -and -not $key; $i++) {
  $key = & az functionapp keys list -g $ResourceGroup -n $Name --query "functionKeys.default" -o tsv 2>$null
  if (-not $key) { Start-Sleep -Seconds 5 }
}
if (-not $key) {
  & az functionapp keys set -g $ResourceGroup -n $Name --key-name default --key-type functionKeys | Out-Null
  $key = & az functionapp keys list -g $ResourceGroup -n $Name --query "functionKeys.default" -o tsv
}
if (-not $key) { throw "Impossible de lire la clé de fonction (la Function App est-elle prête ? réessayez dans une minute)." }

$publishFile = Join-Path $PSScriptRoot "$Name.PublishSettings"
& az functionapp deployment list-publishing-profiles -g $ResourceGroup -n $Name --xml > $publishFile
Write-Host "  clé : $($key.Substring(0,4))… (masquée)"
Write-Host "  profil : $publishFile"

$baseUrl = "https://$Name.azurewebsites.net"
$mailUrl = "$baseUrl/api/send-mail"

# ---------------------------------------------------------------------------
# 6. Secrets GitHub
# ---------------------------------------------------------------------------
Write-Step "6/6 Secrets GitHub"

$ghFile = Join-Path $PSScriptRoot 'secrets.local.ps1'
@"
# Généré par azure-setup.ps1 le $(Get-Date -Format 'yyyy-MM-dd HH:mm') — NE PAS COMMIT.
gh secret set AZURE_FUNCTIONAPP_PUBLISH_PROFILE --repo $Repo --body "`$(Get-Content -Raw '$publishFile')"
gh secret set MAIL_FUNCTION_URL --repo $Repo --body '$mailUrl'
gh secret set MAIL_FUNCTION_KEY --repo $Repo --body '$key'
"@ | Set-Content -LiteralPath $ghFile -Encoding UTF8
Write-Host "  commandes écrites dans $ghFile" -ForegroundColor Green

$gh = Get-Command gh -ErrorAction SilentlyContinue
if (-not $gh) {
  Write-Host "  gh n'est pas installé : copiez le contenu de $ghFile dans votre dépôt" -ForegroundColor Yellow
  Write-Host "  (Settings > Secrets and variables > Actions), ou installez gh puis relancez le fichier." -ForegroundColor Yellow
}
else {
  & gh auth status 2>&1 | Out-Null
  if ($LASTEXITCODE -ne 0) {
    Write-Host "  gh n'est pas authentifié : lancez 'gh auth login' puis :" -ForegroundColor Yellow
    Write-Host "    pwsh -File $ghFile" -ForegroundColor Yellow
  }
  else {
    & gh secret set AZURE_FUNCTIONAPP_PUBLISH_PROFILE --repo $Repo --body (Get-Content -Raw $publishFile)
    if ($LASTEXITCODE -ne 0) { throw "gh secret set (profil de publication) a échoué." }
    & gh secret set MAIL_FUNCTION_URL --repo $Repo --body $mailUrl
    if ($LASTEXITCODE -ne 0) { throw "gh secret set (MAIL_FUNCTION_URL) a échoué." }
    & gh secret set MAIL_FUNCTION_KEY --repo $Repo --body $key
    if ($LASTEXITCODE -ne 0) { throw "gh secret set (MAIL_FUNCTION_KEY) a échoué." }
    Write-Host "  trois secrets poussés." -ForegroundColor Green
  }
}

Write-Step "Terminé"
Write-Host "  URL de la fonction : $mailUrl"
Write-Host "  Variable à injecter  : MAIL_FUNCTION_URL=$mailUrl"
Write-Host "  Variable à injecter  : MAIL_FUNCTION_KEY=<clé 'default' de la Function App>"
Write-Host ""
Write-Host "  Ensuite : commit/push de mailer/ -> le workflow deploy-mailer-function.yml publie la fonction."
Write-Host "  Test manuel : la commande curl.exe du README (section 6)."
