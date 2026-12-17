# Cloud-Webapp

## Table des matière
1. [Introduction](#1-introduction)
2. [Base de donnée](#2-base-de-donnée)
3. [Problème](#3-problème)
4. [Connaissances acquises](#4-connaissances-acquises)
5. [Répartition des tâches](#5-répartition-des-tâches)
6. [Explication du fichier .env](#6-explication-du-fichier-env)
7. [Schéma détaillé de l'app](#7-schéma-détaillé-de-lapp)
8. [Conclusion](#8-conclusion)
    - 8.1 [Conclusion du projet](#81-conclusion-du-projet)
    - 8.2 [Conclusion personnel](#82-conclusion-personnel)

## 1. Introduction
Je donne, je prête est une application web qui permet aux professeur de l'ETML de donner ou de prêter des objets : publier un objet, le rechercher, le réserver, et recevoir un e-mail rédigé depuis notre site de la pars de la personne intérésé par l'objet comme explique le schéma [suivant](#6-schéma-détaillé-de-lapp). Le cahier des charges demandait de migrer cette application, jusqu'ici hébergée sur les serveurs de M. Schaffter, Vers une offre PaaS d'Azure. L'objectif était donc double : rendre l'application accessible sur Azure App Service avec un déploiement automatisé par GitHub Actions, et apprendre de manière pratique à utiliser la plateforme.La migration est aujourd'hui terminée : l'application est en ligne à l'adresse [suivante](https://jdjp-dtbmafa8exava5aj.switzerlandnorth-01.azurewebsites.net/choix-login) et chaque push sur  main  déclenche un nouveau déploiement. Ce rapport présente les problèmes rencontrés et leurs solutions, les connaissances acquises, la répartition du travail, la configuration de l'application et son fonctionnement
## 2. Base de donnée
Pour se projet nous utilisons SQLite pour enregistré les utilisateurs et les objets publier. La DB est stocké dans un seul fichier SQLite (`tmp/` en local, `home/data/` sur Azure). Voici le MCD des tables pour les fonctions principal :

```mermaid
erDiagram
    USERS ||--o{ DONATION_OBJECTS : "met en ligne"
    USERS |o--o{ DONATION_OBJECTS : "reserve"
    USERS ||--o{ CHERCHE_OBJECTS : "recherche"
    USERS |o--o{ CHERCHE_OBJECTS : "propose"

    USERS {
        int id PK
        string username UK "unique"
        string email UK "nullable"
        string password
        boolean extainre
        boolean isadmin
        timestamp created_at
        timestamp updated_at
    }

    DONATION_OBJECTS {
        int id PK
        int user_id FK "createur, ON DELETE CASCADE"
        int reserved_by FK "reserveur, nullable"
        string name "nullable"
        string description "nullable"
        boolean type "true = pret, false = don"
        boolean as_referent
        timestamp available_from "nullable"
        timestamp available_until "nullable"
        int status "defaut 1"
        string categorie "defaut aucune"
        string image_path "nullable"
        boolean urgent
        boolean is_deleted "defaut false"
        timestamp deleted_at "nullable"
        timestamp created_at
        timestamp updated_at
    }

    CHERCHE_OBJECTS {
        int id PK
        int user_id FK "demandeur, ON DELETE CASCADE"
        int gifted_by FK "donateur proposant, SET NULL, nullable"
        string name "nullable"
        string description "nullable"
        int status "defaut 1"
        string categorie "defaut aucune"
        string image_path "nullable"
        boolean urgent
        boolean as_referent
        boolean is_deleted "defaut false"
        timestamp deleted_at "nullable"
        timestamp needed_from "nullable"
        timestamp needed_until "nullable"
        timestamp created_at
        timestamp updated_at
    }

```

Relations :
- Un utilisateur peut publier plusieurs objets à donner/prêter (`donation_objects.user_id`) et en réserver plusieurs (`donation_objects.reserved_by`).
- Un utilisateur peut chercher plusieurs objets (`cherche_objects.user_id`) et proposer un don pour plusieurs recherches (`cherche_objects.gifted_by`).

## 3. Problème
**Automatisation du start** : le champ de notification est noté comme non obligatoire, mais bloque la création sans nous en notifier.  
Solution : j'ai mis le motif.

**Automatisation du stop** : le champ de l'heure de start n'est pas valide mais valide.  
Solution : changer la TimeZone d'UTC vers W. Europe Standard Time (solution trouvée par les professeurs).

**npm i** : la VM ne voulait pas.  
Solution : je n'ai pas installé comme ça mais avec npm ci --omit=dev.

**Azure** : on a mal lu le cdc donc on a commencé le projet avec une VM qui ne nous permettait pas de finir le projet  
Solution : on recommence avec un PAAS comme demandé dans le CDC.

**Infra** : le téléphone de Mr.Ruberti c'est cassé donc le 26.11.2026, il n'a pas pu se connecter à Azure.  
Solution : pour faire la PAAS, Mr. Rochat a forké le projet pour link GitHub et Azure.

**Déploiement du PaaS** : quand on allait sur le site jdjp-dtbmafa8exava5aj.switzerlandnorth-01.azurewebsites.net, il mettait une erreur 503(Service Unavailable), 504(Gateway Timeout) car le workflow de GitHub ne pouvait pas déployer sur Azure le programme.  
solution : on avait oublié les variables d'environnement

**Nom de domaine** : Mr. Rochat a essayé de changer le nom de l'URL en faisant une réfection en passant par ses serveurs, mais ça ressemblait à une erreur 404.  
solution : redirection abandonnée

**connection Azure** : le 10.12.2026 Azure prend son temps, on a essayé de faire tourner le conteneur principal avec le serveurless pendant plus d'une heure sans succès  
solution : attendre car on ne peut rien faire, le problème vient de Azure et les logs ne fonctionnent pas
## 4. Connaissances acquises
**MSAL** :  
On a découvert le fonctionnement de la connexion avec ENTRA ID

![alt text](<schéma MSAL.png>)

**AI** :   
Le professeur nous a appris à faire de meilleurs promis avec le système CRAFT, avec un draft général, un craft par projet et un craft par prompt pour blinder.

**CRAFT** :  
Context: - projet, vous  
Rôle : Ingénieur MS -> Azure  
Action: Assistant  
Format: output  
Ton : familier ou technique ?  
Sécu : permet de blinder les projets
 
**déploiement Azure** :  
on a appris à déployer notre app sur un Paas d'Azure avec les GitHub Actions

## 5. Répartition des tâches
déploiement : Mr. Rochat  
MSAL : Mr. Rochat / Mr. Ruberti  
Rapport : Mr. Ruberti

## 6. Explication du fichier .env
### Application
```sh
# ------------------------------------------------------------------
# Application
# ------------------------------------------------------------------
PORT=3333 # Port local de l'application
HOST=localhost # IP du serveur de l'application
LOG_LEVEL=info # Type de log
APP_KEY= # Générer avec : node ace generate:key
NODE_ENV= # mode d'exécution du programme
SESSION_DRIVER=cookie # Gestion des sessions des utilisateurs

# ------------------------------------------------------------------
# Base de données
# ------------------------------------------------------------------
DB_TYPE=sqlite # le type de base de données qui est utilisé

# ------------------------------------------------------------------
# Microsoft Entra ID (MSAL)
# ------------------------------------------------------------------
AZURE_CLIENT_ID= # ID de l'application enregistré dans Entra ID
AZURE_CLIENT_SECRET= # secret qui permet au serveur Entra ID que la requête vient de notre backend
AZURE_TENANT_ID= # ID de l'annuaire ETML pour construire "https://login.microsoftonline.com/<AZURE_TENANT_ID>" pour rester dans l'organisation ETML

# Optionnel. Si vide, l'URL est reconstruite depuis la requête :
#   <protocole>://<hôte>/auth/microsoft/callback
# Attention : l'URL de redirection doit être déclarée dans l'app registration.
AZURE_REDIRECT_URI= # URL de retour après le login
AZURE_POST_LOGOUT_REDIRECT_URI= # Où Microsoft renvoie après la déconnexion

# ------------------------------------------------------------------
# Emails
# ------------------------------------------------------------------
MAIL_FROM_ADDRESS= # Adresse d'expédition des mails (réservations, dons).

MAIL_FUNCTION_URL= # l'URL d'azure pour l'api
MAIL_FUNCTION_KEY= # clé qui vérifi qui envoi la requete

# Repli local uniquement (utilisé si MAIL_FUNCTION_URL est vide).
SMTP_HOST= # URL du serveur SMTP
SMTP_PORT= # Port d'écoute du serveur SMTP
SMTP_USERNAME= # Nom de l'utilisateur dans le serveur SMTP
SMTP_PASSWORD= # Mot de passe de l'utilisateur dans le serveur SMTP 
SMTP_SECURE= # false = envoie le message en brut / true = envoie le message chiffré
```
## 7. Schéma détaillé de l'app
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
    alt objet donner
    user1->>shop: supprime l'objet
    else objet non donner
    user1->>shop: republie l'objet
    end
    deactivate shop

```
## 8. Conclusion
### 8.1 Conclusion du projet
le prjet étais intérésant cepandant, AZURE c'est long mais au moins sa fonctionne quand on ne se trompe pas de système car au début on a fait une VM a la place du PaaS. De plus, le fait de faire le projet à 2 nous a beaucoup plus pour s'habituer au stage que l'on vas avoir
### 8.2 Conclusion personnel
**Gianmarco Ruberti** :  
Le projet m'a beaucoup plu même si le début avec le schéma MSAL m'avait un peu frustré et que j'ai eu des problèmes assez spéciaux. J'ai apprécié découvrir le fonctionnement de MSAL que j'utilisais indirectement avec le jdjp qui est en ligne actuellement. De plus, le fait de faire le projet à 2 permet d'aller plus loin dans le projet et en même temps de s'habituer à travailler en équipe. Pour finir, je dirais que j'ai été content de travailler sur ce projet même si des points du CdC concernant le rapport n'étaient pas clairs.

**Damien Rochat** :