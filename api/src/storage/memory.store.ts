import { MemoryDb, clone } from '../common/memory.db';
import { PrivateFile, PrivateFileStore } from './store';

export class MemoryPrivateFileStore implements PrivateFileStore {
  constructor(private readonly db: MemoryDb = new MemoryDb()) {}

  async save(file: PrivateFile) {
    this.db.privateFiles.set(file.path, clone(file));
  }

  async get(path: string) {
    return clone(this.db.privateFiles.get(path) ?? null);
  }

  async filesOf(ownerId: string) {
    return [...this.db.privateFiles.values()]
      .filter((file) => file.ownerId === ownerId)
      .map((file) => clone(file));
  }

  async markSubmitted(ownerId: string, paths: string[]) {
    for (const path of paths) {
      const file = this.db.privateFiles.get(path);
      if (file?.ownerId === ownerId && file.purpose === 'verification') {
        file.submitted = true;
      }
    }
  }

  async unsubmittedBefore(before: number, limit: number) {
    return [...this.db.privateFiles.values()]
      .filter((file) => file.purpose === 'verification' && !file.submitted && file.uploadedAt <= before)
      .slice(0, limit)
      .map((file) => clone(file));
  }

  async submittedBefore(ownerId: string, before: number) {
    return [...this.db.privateFiles.values()]
      .filter((file) => file.ownerId === ownerId && file.submitted && file.uploadedAt <= before)
      .map((file) => clone(file));
  }

  async otherOwnersWithHashes(hashes: string[], ownerId: string, limit: number) {
    const wanted = new Set(hashes);
    return [...new Set([...this.db.privateFiles.values()]
      .filter((file) => file.submitted && file.ownerId !== ownerId && wanted.has(file.sha256))
      .map((file) => file.ownerId))]
      .sort()
      .slice(0, limit);
  }

  async remove(path: string) {
    this.db.privateFiles.delete(path);
  }

  async removeOwner(ownerId: string) {
    const files = await this.filesOf(ownerId);
    for (const file of files) this.db.privateFiles.delete(file.path);
    return files;
  }
}
