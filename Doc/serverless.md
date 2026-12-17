## Fonction serverless (Azure Functions)

L'envoi des e-mails passe par un petit service serverless sur Azure, appelé `jdjp-mailer`. Une Function App ne tourne que quand on l'appelle. Elle ne coûte donc rien quand personne n'envoie de mail.

### Rôle

Le site prépare le contenu de l'e-mail, puis demande à la fonction de l'envoyer. La fonction est la seule à connaître les identifiants du serveur mail (Infomaniak). Le site principal ne les stocke plus.

Si l'envoi échoue, la réservation ou le don reste valable. L'erreur est seulement notée dans les journaux.

### Déclencheur

La fonction se déclenche quand le site lui envoie une requête HTTP de type `POST` sur l'adresse `/api/send-mail`. C'est le cas quand un utilisateur réserve ou donne un objet. La fonction peut aussi être appelée à la main pour un test.

```mermaid
sequenceDiagram
  autonumber
  participant app as Site (App Service)
  participant func as Fonction jdjp-mailer
  participant smtp as Serveur mail Infomaniak
  app->>func: Demande d'envoi avec la clé
  Note over func: Azure vérifie la clé avant l'exécution
  func->>smtp: Envoi de l'e-mail
  smtp-->>func: E-mail accepté
  func-->>app: Confirmation d'envoi
```

### Plan

La fonction utilise le plan **Consumption**, l'offre serverless d'Azure. Azure démarre la fonction à la demande et facture uniquement les exécutions et le temps utilisé. Elle tourne sous Linux, avec Node.js 22, dans la région de Suisse (`switzerlandnorth`).

### Sécurisation par clé

L'appel exige une clé de fonction. Azure la vérifie avant d'exécuter le code. Sans clé ou avec une mauvaise clé, la demande est refusée. La clé est stockée dans les secrets du projet GitHub et transmise au site au moment du déploiement. Elle n'est jamais écrite dans le code.

Les identifiants du serveur mail restent uniquement dans la configuration Azure de la fonction.

### Déploiement

Le déploiement est automatique avec GitHub Actions. Quand le dossier de la fonction change sur la branche `main`, GitHub publie la nouvelle version sur Azure et vérifie que la fonction répond.

Ce déploiement est séparé de celui du site. Un problème sur la fonction ne bloque donc pas la mise en ligne du site. La création des ressources Azure se fait en une seule fois avec le script fourni dans le dossier `mailer`.
