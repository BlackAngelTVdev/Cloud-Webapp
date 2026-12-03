import { mkdirSync } from 'node:fs'
import { join } from 'node:path'
import app from '@adonisjs/core/services/app'
import env from '#start/env'

/**
|--------------------------------------------------------------------------
| Dossier des images téléversées
|--------------------------------------------------------------------------
|
| Sur App Service, le contenu de wwwroot est remplacé à chaque déploiement :
| les images écrites dans public/uploads seraient perdues. On les range donc
| dans /home/data (volume persistant), et ServeResourcesMiddleware les sert
| sur la même URL /uploads/items/<fichier> qu'avant.
|
| UPLOADS_PATH permet de forcer un autre dossier. En local, on garde
| public/uploads pour que les images restent visibles par le serveur static.
|
*/
export function uploadsDir() {
  const configured = env.get('UPLOADS_PATH')
  if (configured) {
    return configured
  }

  // App Service Linux expose WEBSITE_SITE_NAME dans le conteneur.
  if (process.env.WEBSITE_SITE_NAME) {
    return '/home/data/uploads'
  }

  return app.makePath('public/uploads')
}

export function itemsDir() {
  return join(uploadsDir(), 'items')
}

export function itemPath(fileName: string) {
  return join(itemsDir(), fileName)
}

// Sharp échoue (ENOENT) si le dossier n'existe pas : il n'est pas versionné
// (.gitignore) et n'est donc pas présent dans l'artefact déployé.
mkdirSync(itemsDir(), { recursive: true })
