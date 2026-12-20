export type BookInput = { title: string; coverUrl?: string }
export type Book = BookInput & { id: number }

const path = '/api/books'

async function request(url: string, method: string, body?: BookInput) {
  const response = await fetch(url, {
    method,
    headers: body && { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  })
  if (!response.ok) {
    if (response.status === 400 || response.status === 413) {
      throw new Error('本のデータを保存できません。タイトルと表紙のサイズを確認してください。')
    }
    throw new Error(response.status === 404
      ? 'この本は見つかりません。ページを再読み込みしてください。'
      : '本棚に接続できませんでした。時間をおいて再度お試しください。')
  }
  return response
}

export async function listBooks(): Promise<Book[]> {
  const response = await request(path, 'GET')
  return response.json()
}

export async function saveBook(input: BookInput, id?: number): Promise<Book> {
  const response = id === undefined
    ? await request(path, 'POST', input)
    : await request(`${path}/${id}`, 'PUT', input)
  return response.json()
}

export async function deleteBook(id: number) {
  await request(`${path}/${id}`, 'DELETE')
}
