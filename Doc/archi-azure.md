## Architecture Azure

Ce schéma montre où sont rangées les briques de l'application sur Azure. Tout ce qui est dans le cadre Azure est hébergé chez Microsoft. Le reste se trouve à l'extérieur. Le parcours métier est dans le [schéma du README](../README.md#6-schéma-détaillé-de-lapp).

```mermaid
flowchart LR
user["Utilisateur"]
smtp["SMTP Infomaniak"]
github["GitHub Actions"]
subgraph azure["Azure"]
app["App Service"]
entra["Entra ID"]
storage["Stockage /home"]
func["Function App"]
end
user --> app
user --> entra
entra --> app
app --> storage
app --> func
func --> smtp
smtp --> user
github --> app
github --> func
```

### Comment ça marche

L'utilisateur ouvre le site dans son navigateur. Pour se connecter, il passe par Entra ID, l'annuaire des comptes de l'ETML. Le site vérifie ensuite son identité. La connexion est expliquée dans le [README](../README.md#3-connaissances-acquises).

Le site tourne sur l'App Service. Les données sont dans le dossier /home : la base SQLite avec les comptes et les objets, et les images. Ce dossier est gardé entre deux déploiements, sinon les données seraient perdues.

Quand un e-mail doit partir, le site appelle la Function App. C'est elle qui contacte le serveur SMTP Infomaniak. Elle est la seule à connaître le mot de passe du serveur mail.

GitHub Actions déploie tout automatiquement. Un push sur main met à jour le site. Le mailer est mis à jour seulement quand le dossier mailer change. Si le mailer échoue, le site est quand même déployé.
