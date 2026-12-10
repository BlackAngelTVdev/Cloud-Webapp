# Mailer serverless (Azure Functions)

Relais SMTP du projet. Le webapp AdonisJS rend le HTML du mail (template Edge
+ i18n) et appelle `POST /api/send-mail`. Seule cette fonction connaît les
identifiants SMTP : l'App Service ne les stocke plus.

```
POST https://<fonction>.azurewebsites.net/api/send-mail
x-functions-key: <clé de fonction>

{ "to": "...", "subject": "...", "html": "...", "from": "..." }
```

Réponses : `202` envoyé, `400` charge utile invalide, `401` clé absente ou
erronée (géré par la plateforme), `500` aucun compte SMTP configuré,
`502` échec d'envoi (détails uniquement dans les logs).

---

---

## Marche à suivre (une seule commande)

`mailer/azure-setup.ps1` fait tout : Storage Account, Function App, App
Settings SMTP, clé de fonction, profil de publication et secrets GitHub.

Les identifiants SMTP ne sont **pas** écrits dans le script. Il les prend dans
cet ordre : paramètres `-SmtpHost/-SmtpUsername/-SmtpPassword`, puis variables
d'environnement `SMTP_*`, puis le `.env` du projet.

**Depuis un poste où le dépôt est cloné** (les identifiants viennent du `.env`) :

```powershell
./mailer/azure-setup.ps1
```

**Depuis Azure Cloud Shell** (`PS /home/<user>`) : le dépôt et donc le `.env`
ne sont **pas** présents. Téléverser `mailer/azure-setup.ps1` avec le bouton
*Upload* (ou `code azure-setup.ps1`), puis lui passer les identifiants. Pour
éviter le mot de passe dans l'historique, le mettre dans une variable
d'environnement, que le script lit aussi :

```powershell
$env:SMTP_PASSWORD = Read-Host -MaskInput 'Mot de passe SMTP'
./azure-setup.ps1 -Reset -SmtpHost mail.infomaniak.com -SmtpUsername noreply@je-prete-je-donne.ch
Remove-Item Env:SMTP_PASSWORD
```

Cloud Shell est déjà connecté à Azure (`az login` fait) ; le script affiche
l'abonnement utilisé au démarrage. En revanche `gh` n'y est pas installé par
défaut : le profil de publication est écrit dans `~/jdjp-mailer.PublishSettings`
(`cat` pour le copier dans GitHub → Settings → Secrets → Actions) et les
deux autres secrets se créent à la main dans la même page.

Cas particuliers :

```powershell
# on repart de zéro : supprime la Function App, ses plans orphelins et le
# Storage Account créés pour le mailer, puis recrée tout proprement
./mailer/azure-setup.ps1 -Reset

# le nom jdjp-mailer est déjà pris par une ressource vide -> la supprime puis recrée
./mailer/azure-setup.ps1 -Replace

# vous préférez un autre nom (penser à FUNCTION_APP_NAME dans le workflow)
./mailer/azure-setup.ps1 -Name jdjp-mailer-ch
```

`-Reset` ne touche ni l'App Service `jdjp`, ni son plan, ni la base SQLite :
seules les ressources dont le nom correspond au mailer sont supprimées, plus
les plans App Service du groupe qui n'hébergent **aucun** site (restes d'une
création interrompue).

Valeurs par défaut : groupe `rg-rubroc`, région `switzerlandnorth`, Storage
Account `jdjpfunstorage`, expéditeur `Je donne ou je prête
<noreply@je-prete-je-donne.ch>` (surchargeable avec `-From "..."`).

Le script se termine par un récapitulatif, écrit `mailer/secrets.local.ps1`
(commandes `gh secret set` avec les vraies valeurs, **gitignoré**) et pousse
les trois secrets automatiquement si `gh` est installé et authentifié. Sinon
il affiche les instructions pour les coller dans GitHub → Settings → Secrets
and variables → Actions :

| Secret | Valeur |
|---|---|
| `AZURE_FUNCTIONAPP_PUBLISH_PROFILE` | contenu de `mailer/jdjp-mailer.PublishSettings` |
| `MAIL_FUNCTION_URL` | `https://jdjp-mailer.azurewebsites.net/api/send-mail` |
| `MAIL_FUNCTION_KEY` | Function App → App keys → `default` |

Sans `MAIL_FUNCTION_URL`, l'application retombe sur un envoi SMTP direct
(`config/mail.ts`) : pratique en local, inutile en production. Les anciens
`SMTP_*` du secret `APP_ENV_FILE` peuvent alors être retirés.

---

## Ce que fait le script, étape par étape

### 0. Identifiants

Lit le `.env` du dépôt, vérifie `az login` et l'abonnement courant.

### 1. Collision de nom

Un nom d'app `*.azurewebsites.net` est unique **mondialement** : une ressource
`jdjp-mailer` existant dans une autre région (`westus3` par exemple) empêche
toute création ailleurs, avec `InvalidResourceLocation`. Cette erreur n'a rien
à voir avec la région demandée ni avec le runtime.

```powershell
az resource list -g rg-rubroc --query "[?name=='jdjp-mailer'].{nom:name,type:type,emplacement:location}" -o table
```

Le script réutilise la Function App si elle est déjà dans la bonne région,
sinon il s'arrête en proposant `-Replace` (suppression puis recréation) ou
`-Name`. Suppression manuelle, sans `--yes` — `az functionapp delete --yes`
n'existe pas dans toutes les versions du CLI :

```powershell
az resource delete --ids $(az resource list -g rg-rubroc --query "[?name=='jdjp-mailer'].id" -o tsv)
```

Nettoyage complet (ce que fait `-Reset`) :

```powershell
az resource delete --ids $(az resource list -g rg-rubroc --query "[?name=='jdjp-mailer'].id" -o tsv)
az resource delete --ids $(az resource list -g rg-rubroc --query "[?name=='jdjpfunstorage'].id" -o tsv)
```

### 2. Storage Account

```powershell
az storage account create -g rg-rubroc -n jdjpfunstorage -l switzerlandnorth --sku Standard_LRS
```

Idempotent : si le compte existe, il est simplement mis à jour. Le nom doit
être unique au monde ; en cas de conflit, en prendre un autre et le passer en
`-Storage`.

### 3. Function App

```powershell
az functionapp create -g rg-rubroc -n jdjp-mailer -s jdjpfunstorage --consumption-plan-location switzerlandnorth --runtime node --runtime-version 22 --functions-version 4 --os-type Linux
```

Deux avertissements bénins s'affichent : Node 22 est supporté jusqu'en avril
2027 (le code demande `node >=20`) et l'offre Consumption classique reste
supportée jusqu'en 2028. Pas besoin de Flex Consumption ni de Node 26 ici.

### 4. App Settings SMTP

Les identifiants actuels du `.env` sont `mail.infomaniak.com:587`, utilisateur
`noreply@je-prete-je-donne.ch` (mot de passe uniquement dans le `.env` et dans
Azure).

```powershell
az functionapp config appsettings set -g rg-rubroc -n jdjp-mailer --settings SMTP_HOST=mail.infomaniak.com SMTP_PORT=587 SMTP_SECURE=false SMTP_USERNAME=noreply@je-prete-je-donne.ch SMTP_PASSWORD=... MAIL_FROM="Je donne ou je prête <noreply@je-prete-je-donne.ch>"
```

Le port 25 sortant est bloqué par Azure : 587 (STARTTLS) ou 465 (SSL) requis.
Comptes supplémentaires possibles : `SMTP2_*` … `SMTP10_*` (mêmes clés),
utilisés en rotation aléatoire avec repli sur le suivant en cas d'échec.

### 5. Clé et profil de publication

```powershell
az functionapp keys list -g rg-rubroc -n jdjp-mailer --query functionKeys.default -o tsv
az functionapp deployment list-publishing-profiles -g rg-rubroc -n jdjp-mailer --xml > jdjp-mailer.PublishSettings
```

---

## Déploiement

`.github/workflows/deploy-mailer-function.yml` se déclenche à chaque
modification de `mailer/**` sur `main`. Il installe les dépendances, vérifie la
syntaxe, publie le dossier `mailer/` puis teste la route (smoke test non
bloquant).

Test manuel après déploiement :

```powershell
curl.exe -i -X POST "https://jdjp-mailer.azurewebsites.net/api/send-mail" -H "x-functions-key: $(az functionapp keys list -g rg-rubroc -n jdjp-mailer --query functionKeys.default -o tsv)" -H "Content-Type: application/json" -d "{\"to\":\"moi@exemple.ch\",\"subject\":\"Test\",\"html\":\"<p>Test</p>\"}"
```

Codes attendus : `202` (envoyé), `401` (clé fausse), `500` (aucun compte SMTP
configuré), `502` (échec SMTP, détails dans `Log stream`).

---

## Développement local

Nécessite [Azure Functions Core Tools](https://learn.microsoft.com/azure/azure-functions/functions-run-local).

```bash
cd mailer
npm install
cp local.settings.json.example local.settings.json   # renseigner SMTP_*
npm start
```

---

## Fichiers qui ne doivent jamais être commités

Déjà dans `.gitignore` : `mailer/local.settings.json`,
`mailer/secrets.local.ps1`, `mailer/*.PublishSettings`, `*.PublishSettings`.
