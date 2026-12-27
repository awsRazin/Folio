import { createServer } from 'node:http'
import { readFile } from 'node:fs/promises'
import { resolve, extname } from 'node:path'
const dir = resolve('dist'),
  port = Number(process.env.PORT || 4173)
createServer(async (req, res) => {
  let name = new URL(req.url, 'http://localhost').pathname
  if (name === '/Folio' || name === '/') {
    res.writeHead(302, { Location: '/Folio/' })
    return res.end()
  }
  const path = resolve(dir, name.slice(7) || 'index.html')
  if (!name.startsWith('/Folio/') || !path.startsWith(dir + '/')) {
    res.writeHead(404)
    return res.end()
  }
  try {
    const data = await readFile(path)
    res.writeHead(200, {
      'Content-Type':
        {
          '.html': 'text/html; charset=utf-8',
          '.css': 'text/css',
          '.js': 'text/javascript',
          '.png': 'image/png',
          '.wasm': 'application/wasm',
          '.webmanifest': 'application/manifest+json',
        }[extname(path)] || 'application/octet-stream',
      'Cache-Control': 'no-cache',
    })
    res.end(data)
  } catch {
    res.writeHead(404)
    res.end()
  }
}).listen(port, '127.0.0.1', () => console.log('http://127.0.0.1:' + port + '/Folio/'))
