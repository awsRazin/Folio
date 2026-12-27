import { PDFDocument } from 'pdf-lib'
import fs from 'node:fs'
const pdf = await PDFDocument.create()
for (const dims of [
  [740, 425],
  [420, 620],
]) {
  const page = pdf.addPage(dims)
  page.drawText('Folio lecture ' + pdf.getPageCount(), { x: 24, y: 250, size: 28 })
}
fs.mkdirSync('test-results', { recursive: true })
fs.writeFileSync('test-results/Offline lecture.pdf', await pdf.save())
