# Cloud-Webapp

## Table des matières
1. [Introduction](#1-introduction)
2. [Problème](#2-problème)
3. [Connaissances acquises](#3-connaissances-acquises)
4. [Répartition des tâches](#4-répartition-des-tâches)
5. [Explication du fichier .env](#5-explication-du-fichier-env)
6. [Schéma détaillé de l'app](#6-schéma-détaillé-de-lapp)
7. [Base de données](#7-base-de-donnée)
8. [Architecture Azure](#8-architecture-azure)
9. [Fonction serverless](#9-fonction-serverless)
10. [IA](#10-ia)
11. [Conclusion](#11-conclusion)
    - 11.1 [Conclusion du projet](#111-conclusion-du-projet)
    - 11.2 [Conclusion personnel](#112-conclusion-personnel)
12. [Preuves de fonctionnement](#12-preuves-de-fonctionnement)
    - 12.1 [Connexion](#121-connexion)
    - 12.2 [Utilisation de l'application](#122-utilisation-de-lapplication)

## 1. Introduction
Je donne, je prête est une application web qui permet aux professeur de l'ETML de donner ou de prêter des objets : publier un objet, le rechercher, le réserver, et recevoir un e-mail rédigé depuis notre site de la pars de la personne intérésé par l'objet comme explique le schéma [suivant](#6-schéma-détaillé-de-lapp). Le cahier des charges demandait de migrer cette application, jusqu'ici hébergée sur les serveurs de M. Schaffter, Vers une offre PaaS d'Azure. L'objectif était donc double : rendre l'application accessible sur Azure App Service avec un déploiement automatisé par GitHub Actions, et apprendre de manière pratique à utiliser la plateforme.La migration est aujourd'hui terminée : l'application est en ligne à l'adresse [suivante](https://jdjp-dtbmafa8exava5aj.switzerlandnorth-01.azurewebsites.net/choix-login) et chaque push sur  main  déclenche un nouveau déploiement. Ce rapport présente les problèmes rencontrés et leurs solutions, les connaissances acquises, la répartition du travail, la configuration de l'application et son fonctionnement


## 2. Problème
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
## 3. Connaissances acquises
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

## 4. Répartition des tâches
déploiement : Mr. Rochat  
MSAL : Mr. Rochat / Mr. Ruberti  
Rapport : Mr. Ruberti

## 5. Explication du fichier .env
### 5.1 Application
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
## 6. Schéma détaillé de l'app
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

## 7. Base de donnée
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

## 8. Architecture Azure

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

## 9. Fonction serverless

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

## 10. IA
L'ia a été utilise pour le débug et la compreentihon des workflow complexe de azure. un modél est passer pour corriger les faute d'ortographe (partie de Damien Rochat) dans le rapport.


Prompt utiliser pour corriger le mailer

```
Context :
Projet AdonisJS Je donne ou je prête. Le module @adonisjs/mail est
utilisé dans config/mail.ts, app/services/mail_pool.ts et plusieurs
controllers. Depuis la commande node ace migration:run, l'application plante
avec cette erreur :
RuntimeException: Cannot resolve binding mail.manager from the container.
Le provider @adonisjs/mail/mail_provider n'est chargé que pour les
environnements web et test, pas pour console. De plus, config/mail.ts utilise
env.get sans typage strict et start/env.ts ne déclare pas les variables SMTP_*.

Rôle :
Ingénieur senior AdonisJS / Azure.

Action :
Assistant. Corrige le bug et explique la cause.
Charger le provider mail aussi en environnement console dans adonisrc.ts (environnements web, console et test).
Typer strictement config/mail.ts : host, user et pass en string, port en number.
Déclarer les variables SMTP_* dans start/env.ts.

Format :
Rapport structuré :
Causes identifiées (liste numérotée)
Modifications apportées (fichier, avant/après, impact)
Commandes de vérification (node ace migration:run, node ace db:seed)

Ton :
Technique, clair et concis.

Sécu :
Ne modifie que adonisrc.ts, config/mail.ts et start/env.ts.
Ne supprime aucune fonctionnalité mail existante.
N'écris aucun mot de passe ni secret dans le code ou la réponse.
Donne le diff complet avant toute modification.
```


## 11. Conclusion
### 11.1 Conclusion du projet
le prjet étais intérésant cepandant, AZURE c'est long mais au moins sa fonctionne quand on ne se trompe pas de système car au début on a fait une VM a la place du PaaS. De plus, le fait de faire le projet à 2 nous a beaucoup plus pour s'habituer au stage que l'on vas avoir
### 11.2 Conclusion personnel
**Gianmarco Ruberti** :  
Le projet m'a beaucoup plu même si le début avec le schéma MSAL m'avait un peu frustré et que j'ai eu des problèmes assez spéciaux. J'ai apprécié découvrir le fonctionnement de MSAL que j'utilisais indirectement avec le jdjp qui est en ligne actuellement. De plus, le fait de faire le projet à 2 permet d'aller plus loin dans le projet et en même temps de s'habituer à travailler en équipe. Pour finir, je dirais que j'ai été content de travailler sur ce projet même si des points du CdC concernant le rapport n'étaient pas clairs.

**Damien Rochat** :  
Ce projet m'a beaucoup plu. Il m'a permis d'apprendre énormément sur les GitHub Actions et le déploiement. La partie Azure m'était déjà en partie connue grâce au module suivi au trimestre précédent. J'ai toutefois approfondi le déploiement automatisé et la gestion des secrets. J'ai également découvert l'outil de terminal PowerShell intégré à Azure. Cette fonctionnalité est vraiment pratique et plus simple à utiliser que certaines interfaces.

## 12. Preuves de fonctionnement

Ces captures sont prises sur l'application lancée en sur azure avec les données de test. Elles montrent les écrans principaux. 

### 12.1 Connexion

**Choix de la connexion** : compte Eduvaud (Microsoft) ou compte externe.

![Choix de la connexion](Doc/preuves/01-choix-login.png)

**Formulaire de connexion externe** :

![Formulaire de connexion](Doc/preuves/02-login.png)

**Redirection vers Microsoft Entra ID (MSAL)** :

![Connexion Microsoft Entra ID](Doc/preuves/09-msal.png)

### 12.2 Utilisation de l'application

**Accueil avec les objets à donner ou prêter** :

![Accueil](Doc/preuves/03-home.png)

**Fiche d'un objet avec son image** :

![Fiche de l'objet](Doc/preuves/04-detail.png)

**Formulaire d'ajout d'un objet** :

![Ajout d'un objet](Doc/preuves/05-nouvel-objet.png)

**Page de recherche** :

![Recherche](Doc/preuves/06-recherche.png)

**Page du compte** :

![Compte](Doc/preuves/07-compte.png)

**Tableau de bord d'administration** :

![Administration](Doc/preuves/08-admin.png)
