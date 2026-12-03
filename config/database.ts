import { mkdirSync } from 'node:fs'
import { dirname } from 'node:path'
import app from '@adonisjs/core/services/app'
import env from '#start/env'
import { defineConfig } from '@adonisjs/lucid'

mkdirSync(app.tmpPath(), { recursive: true })

const dbType = env.get('DB_TYPE')

/**
|--------------------------------------------------------------------------
| Emplacement du fichier SQLite
|--------------------------------------------------------------------------
|
| En local, la base vit dans tmp/ et peut être supprimée sans conséquence.
|
| Sur App Service, le contenu déployé (wwwroot, donc tmp/) est remplacé à
| chaque déploiement : une base SQLite y serait perdue à chaque mise en
| production. /home est le seul volume persistant du conteneur, on y range
| donc le fichier par défaut.
|
| DB_SQLITE_PATH permet de forcer un autre chemin (ex: /home/data/jdjp.sqlite3).
|
*/
function resolveSqlitePath() {
  const configured = env.get('DB_SQLITE_PATH')
  if (configured) {
    return configured
  }

  // App Service Linux expose WEBSITE_SITE_NAME dans le conteneur.
  if (process.env.WEBSITE_SITE_NAME) {
    return '/home/data/jdjp.sqlite3'
  }

  return app.tmpPath('db.sqlite3')
}

const sqlitePath = resolveSqlitePath()
mkdirSync(dirname(sqlitePath), { recursive: true })

const dbConfig = defineConfig({
  connection: dbType,
  connections: {
    mysql: {
      client: 'mysql2',
      connection: {
        host: env.get('DB_HOST'),
        port: env.get('DB_PORT'),
        user: env.get('DB_USER'),
        password: env.get('DB_PASSWORD'),
        database: env.get('DB_DATABASE'),
      },
      migrations: {
        naturalSort: true,
        paths: ['database/migrations'],
      },
    },
    sqlite: {
      client: 'better-sqlite3',
      connection: {
        filename: sqlitePath,
      },
      useNullAsDefault: true,
      migrations: {
        naturalSort: true,
        paths: ['database/migrations'],
      },
    },
  },
})

export default dbConfig
