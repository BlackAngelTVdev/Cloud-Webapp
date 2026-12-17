## Prompt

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
