# Cloud-Webapp
## Introduction

## Table des matière
1. [Problème](#problème)
2. [Connaissances acquises](#connaissances-acquises)
3. [Répartition des tâches](#répartition-des-tâches)
4. [Explication du fichier .env](#explication-du-fichier-env)
5. [Schéma détaillé de l'app](#schéma-détaillé-de-lapp)
6. [Conclusion](#conclusion)
    - 6.1 [Conclusion du projet](#conclusion-du-projet)
    - 6.2 [Conclusion personnel](#conclusion-personnel)
## 1. Problème
**Automatisation du start** : le champ de notification est noté comme non obligatoire, mais bloque la création sans nous en notifier.  
solution : j'ai mis la notif.

**Automatisation du stop** : le champ de l'heure de start est pas valide mais valide.  
solution : changer la TimeZone de UTC vers W. Europe Standard Time (solution trouvé par le professeurs).

**npm i** : la vm ne voulais pas.  
solution : j'ai pas installer comme ca mais avec npm ci --omit=dev.

**Azure** : on n'as mal lue je cdc donc on a commancer le projet avec une vm qui ne nous permais pas de finir le projet  
solution : on recommence avec un Paas comme demande dans le CDC.

**Infra** : le téléphone de Mr.Ruberti c'est cassé donc le 26.11.2026 il n'a pas pue se connécté a azure.  
solution : pour fare la Paas Mr.Rochat a fork le projet pour link Github et Azure.

**Déployement du PaaS** : quand on allais sur le site jdjp-dtbmafa8exava5aj.switzerlandnorth-01.azurewebsites.net il mettais une erreur 503(Service Unavailable), 504(Gateway Timeout) car le workflow de github ne pouvais pas déployer sur azure le programme.  
solution : on avais oublier les variable d'environement

**nom de domain** : Mr.Rochat a éssaiyer de changer le nom de l'URL en fesant une reirection en passent par ses serveur mais sa il resevais une erreur 404.
solution : redirection abandonné
## 2. Connaissances acquises
**MSAL** :  
On a découvert le fonctionnement de la connection avec ENTRA ID
![alt text](<schéma MSAL.png>)
**AI** :   
le professeur nous a appris a faire de meilleur promps avec le système CRAFT, avec un carft général, un craft par projet et un craft par prompt pour blinder.

**CRAFT**  
Context: -projet,vous  
Rôle: Ingenieur MS -> Azure  
Action: Assistant  
Format: output  
Ton: familier ou techinique ?  
Sécu: permet de blinder les projet  
 
**déploiement azure** :  
on a appris a déployer notre app sur un Paas d'azure avec les github actions
## 3. Répartition des tâches
déployement : Mr.Rochat  
MSAL : Mr.Ruberti / Mr.Rochat  
Rapport : Mr.Ruberti
## 4. Explication du fichier .env
### Application
```sh
TZ=Europe/Zurich
PORT=3333 # Port local de l'application
HOST=localhost # IP du serveur de l'application
LOG_LEVEL= info # Type de log
APP_KEY= # Générer avec : node ace generate:key
NODE_ENV= # mode d'execution du programme
SESSION_DRIVER=cookie # Gestion des sessions des utilisateurs
# Base de données
DB_TYPE=mysql
DB_HOST=localhost
DB_PORT=3306
DB_USER=root
DB_PASSWORD=
DB_DATABASE=je_donne_je_prete
 
# Reset selector
OBJECTS_HARD_DELETE_AFTER_DAYS= # nombre de jour qu'un objet reste dans la base de données après que l'utilisateur le supprime (-1 pour ne j'amais le suprimer)
 
# EMAIL secret
SMTP_HOST= # URL du serveur SMTP
SMTP_PORT= # Port d'écoute du serveur SMTP
SMTP_USERNAME= # Nom de l'utilisateur dans le serveur SMTP
SMTP_PASSWORD= # Mot de passe de l'utilisateur dans le serveur SMTP 
SMTP_SECURE= # false = envoie le message en brut / true = envoie le message chiffré
 
# Azure secret
AZURE_CLIENT_ID= # ID de l'application enregistré dans Entra ID
AZURE_CLIENT_SECRET= # secret qui pourve au serveur Entra ID que la requête vient de notre backend
AZURE_TENANT_ID= # ID de l'annuaire ETML pour construire "https://login.microsoftonline.com/<AZURE_TENANT_ID>" pour rester dans l'organisation ETML
AZURE_REDIRECT_URI= # URL de retour après le login
AZURE_POST_LOGOUT_REDIRECT_URI= # Où Microsoft renvoie après la déconnexion
```
## 5. Schéma détaillé de l'app
```mermaid
sequenceDiagram
    autonumber
    actor user1 as User1
    actor user2 as User2
    participant shop as App
    participant email as SMTP

    user1->>shop: mise en ligne d'un objet
    activate shop
    user2->>shop: réserve l'objet mit par User1
    shop->>email: envoi la structure de l'email
    activate email
    email->>user1: envoi l'Email
        deactivate email
    Alt objet donner
    user1->>shop: supprime l'objet
    else objet non donner
    user1->>shop: republie l'objet
    end
    deactivate shop

```
## 6. Conclusion
### 6.1 Conclusion du projet
### 6.2 Conclusion personnel
**Gianmarco Ruberti** :
**Damien Rochat** :