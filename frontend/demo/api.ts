import type { Plugin } from 'vite'
import type { Book, BookInput } from '../src/books'
import { maxCoverLength } from '../src/cover.ts'

const titles = [
  '海辺の街', '猫と珈琲', '星を渡る', '花の便り', '森の奥へ', '朝の食卓',
  '冬の記憶', '東京夜曲', '青い鳥', '砂の旅', '雨の日', '月と兎',
]

// Only registered by "vite --mode demo". Restarting Vite resets the library.
export function demoApi(): Plugin {
  return {
    name: 'bookshelf-demo',
    configureServer(server) {
      let books: Book[] | undefined
      let nextId = titles.length + 1
      server.middlewares.use('/api', async (req, res) => {
        function send(status: number, data?: Book | Book[]) {
          res.writeHead(status, data ? { 'Content-Type': 'application/json' } : {})
          res.end(JSON.stringify(data))
        }

        const { url, method } = req
        if (url === '/health' && method === 'GET') return send(204)
        const match = url?.match(/^\/books(?:\/([1-9]\d*))?$/)
        if (!match) return send(404)

        books ??= titles.map((title, i) => ({
          id: titles.length - i, title,
          coverUrl: `http://${req.headers.host}/covers/${i + 1}.webp`,
        })).reverse()

        const id = Number(match[1])
        const book = books.find(b => b.id === id)
        if (match[1] && !book) return send(404)
        if (method === 'GET') return send(200, book ?? books)
        if (method === 'DELETE' && book) {
          books = books.filter(b => b !== book)
          return send(204)
        }
        if (method !== (book ? 'PUT' : 'POST')) return send(405)

        try {
          let body = ''
          for await (const chunk of req.setEncoding('utf8')) body += chunk
          const { title, coverUrl }: BookInput = JSON.parse(body)
          if (typeof title !== 'string' || (coverUrl !== undefined &&
              (typeof coverUrl !== 'string' || coverUrl.length > maxCoverLength))) {
            return send(400)
          }
          if (book) {
            Object.assign(book, { title, coverUrl })
            return send(200, book)
          }
          const created = { id: nextId++, title, coverUrl }
          books.push(created)
          send(201, created)
        } catch {
          send(400)
        }
      })
    },
  }
}
