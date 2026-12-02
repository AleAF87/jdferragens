export const cloudinaryConfig = {
  cloudName: import.meta.env.VITE_CLOUDINARY_CLOUD_NAME || '',
  uploadPreset: import.meta.env.VITE_CLOUDINARY_UPLOAD_PRESET || '',
}

export async function uploadDocument(file) {
  if (!cloudinaryConfig.cloudName || !cloudinaryConfig.uploadPreset) {
    throw new Error('Configure o Cloudinary no arquivo .env antes de enviar documentos.')
  }
  const body = new FormData()
  body.append('file', file)
  body.append('upload_preset', cloudinaryConfig.uploadPreset)
  const response = await fetch(`https://api.cloudinary.com/v1_1/${cloudinaryConfig.cloudName}/auto/upload`, { method: 'POST', body })
  if (!response.ok) throw new Error('Não foi possível enviar o documento.')
  return response.json()
}
