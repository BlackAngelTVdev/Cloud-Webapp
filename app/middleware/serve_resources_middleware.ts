import type { HttpContext } from '@adonisjs/core/http'
import path from 'path'
import { createReadStream } from 'node:fs'
import { fileURLToPath } from 'url'
import fs from 'fs/promises'
import { uploadsDir } from '#services/uploads'

const __filename = fileURLToPath(import.meta.url)
const __dirname = path.dirname(__filename)

export default class ServeResourcesMiddleware {
  async handle(ctx: HttpContext, next: () => Promise<void>) {
    const { request, response } = ctx

    // Images téléversées : elles vivent hors de public/ (volume persistant sur
    // App Service), on les sert donc nous-mêmes sur /uploads/...
    if (request.url().startsWith('/uploads/')) {
      const uploadsRoot = path.resolve(uploadsDir())
      const relativePath = decodeURIComponent(request.url().slice('/uploads/'.length))
      const fullPath = path.resolve(uploadsRoot, relativePath)

      if (fullPath !== uploadsRoot && !fullPath.startsWith(uploadsRoot + path.sep)) {
        return response.status(403).send('Forbidden')
      }

      try {
        await fs.access(fullPath)
      } catch {
        return response.status(404).send('Not Found')
      }

      response.type(path.extname(fullPath))
      response.header('Cache-Control', 'public, max-age=7200')
      return response.stream(createReadStream(fullPath))
    }

    // Check if request is for /resources/*
    if (request.url().startsWith('/resources/')) {
      const resourcePath = request.url().slice(11) // Remove '/resources/' prefix
      const fullPath = path.resolve(path.join(__dirname, '../../resources', resourcePath))
      const resourcesDir = path.resolve(path.join(__dirname, '../../resources'))

      // Security check - ensure path is within resources directory
      if (!fullPath.startsWith(resourcesDir)) {
        return response.status(403).send('Forbidden')
      }

      try {
        // Check if file exists
        await fs.access(fullPath)
        return response.download(fullPath)
      } catch {
        return response.status(404).send('Not Found')
      }
    }

    await next()
  }
}
