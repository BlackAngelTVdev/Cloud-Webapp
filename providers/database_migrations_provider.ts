import type { ApplicationService } from '@adonisjs/core/types'
import type { Database } from '@adonisjs/lucid/database'
import { MigrationRunner } from '@adonisjs/lucid/migration'

/**
 * Applique les migrations en attente au démarrage de l'application.
 *
 * Un conteneur neuf (App Service) démarrait avec une base vide, d'où
 * « no such table: users » à la première connexion. Le runner est celui de
 * `node ace migration:run --force` : il ne rejoue jamais une migration déjà
 * appliquée (suivi dans la table adonis_schema), donc le coût au boot est
 * nul dès la deuxième exécution.
 */
export default class DatabaseMigrationsProvider {
  constructor(protected app: ApplicationService) {}

  async boot() {
    // Les tests gèrent leur propre schéma.
    if (this.app.getEnvironment() === 'test') {
      return
    }

    // Le service `lucid.db` n'est disponible qu'une fois le provider de la
    // base enregistré : on le résout ici plutôt qu'à l'import du fichier.
    const db = (await this.app.container.make('lucid.db' as any)) as Database
    const logger = await this.app.container.make('logger')

    const migrator = new MigrationRunner(db, this.app, {
      direction: 'up',
      connectionName: db.primaryConnectionName,
    })

    migrator.on('migration:start', (file) => {
      logger.info({ migration: file.file.name }, 'migration: application en cours')
    })
    migrator.on('migration:completed', (file) => {
      logger.info({ migration: file.file.name }, 'migration: appliquée')
    })

    await migrator.run()

    // Le runner stocke l'erreur au lieu de la lever : sans ce test, un échec
    // passerait inaperçu et l'application servirait des erreurs 500.
    if (migrator.error) {
      logger.error({ err: migrator.error }, 'migration: échec au démarrage')
      throw migrator.error
    }

    const applied = Object.keys(migrator.migratedFiles).length
    if (applied > 0) {
      logger.info({ applied }, 'migration: base de données à jour')
    }
  }
}
