import { readdir, readFile } from 'node:fs/promises'
import { join } from 'node:path'
import { gzipSync } from 'node:zlib'

async function compressedSize(directory) {
  let bytes = 0
  for (const entry of await readdir(directory, { withFileTypes: true })) {
    if (entry.isDirectory() && entry.name === 'licenses') continue
    const path = join(directory, entry.name)
    bytes += entry.isDirectory()
      ? await compressedSize(path)
      : gzipSync(await readFile(path)).length
  }
  return bytes
}

const bytes = await compressedSize('dist')
console.log(
  `Static assets including the font and worker: ${bytes} bytes gzipped`
)
if (bytes > 150000)
  throw new Error('The first-load budget is 150,000 bytes gzipped.')
