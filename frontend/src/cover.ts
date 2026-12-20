// Mirrors BookInput.coverUrl in api/openapi.yaml, including the data URL prefix.
export const maxCoverLength = 524_288
export const imageTypes = ['image/jpeg', 'image/png', 'image/webp']

export function isUploadedCover(value: string) {
  return value.length <= maxCoverLength && /^data:image\/jpeg;base64,[A-Za-z0-9+/]+={0,2}$/.test(value)
}

export function isCoverUrl(value: string) {
  return isUploadedCover(value) || (value.length <= maxCoverLength && /^https?:\/\//i.test(value) && URL.canParse(value))
}

export async function prepareCover(file: File): Promise<string> {
  if (!imageTypes.includes(file.type)) throw new Error('JPEG・PNG・WebP の画像を選択してください。')
  if (file.size > 10 * 1024 * 1024) throw new Error('10 MiB 以下の画像を選択してください。')

  const image = await createImageBitmap(file)
  try {
    // Keep the entire cover, including text near the edges, and never upscale.
    const scale = Math.min(1, 480 / image.width, 720 / image.height)
    const canvas = document.createElement('canvas')
    canvas.width = Math.max(1, Math.round(image.width * scale))
    canvas.height = Math.max(1, Math.round(image.height * scale))
    const ctx = canvas.getContext('2d')
    if (!ctx) throw new Error('このブラウザーでは画像を変換できません。')
    ctx.fillStyle = '#fff'
    ctx.fillRect(0, 0, canvas.width, canvas.height)
    ctx.drawImage(image, 0, 0, canvas.width, canvas.height)
    const url = canvas.toDataURL('image/jpeg', 0.85)
    if (!isUploadedCover(url)) throw new Error('画像を小さくしてから、もう一度選択してください。')
    return url
  } finally {
    image.close()
  }
}
