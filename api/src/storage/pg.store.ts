import { Pool } from 'pg';
import { PrivateFile, PrivateFileStore } from './store';

const fileOf = (row: any): PrivateFile => ({
  path: row.path,
  ownerId: row.owner_id,
  purpose: row.purpose,
  contentType: row.content_type,
  sizeBytes: Number(row.size_bytes),
  sha256: row.sha256,
  uploadedAt: Number(row.uploaded_at),
  submitted: row.submitted,
});

export class PgPrivateFileStore implements PrivateFileStore {
  constructor(private readonly pool: Pool) {}

  async save(file: PrivateFile) {
    await this.pool.query(
      `insert into private_files (path, owner_id, purpose, content_type, size_bytes, sha256, uploaded_at, submitted)
       values ($1,$2,$3,$4,$5,$6,$7,$8)`,
      [file.path, file.ownerId, file.purpose, file.contentType, file.sizeBytes, file.sha256, file.uploadedAt, file.submitted],
    );
  }

  async get(path: string) {
    const row = (await this.pool.query('select * from private_files where path = $1', [path])).rows[0];
    return row ? fileOf(row) : null;
  }

  async filesOf(ownerId: string) {
    return (await this.pool.query('select * from private_files where owner_id = $1 order by uploaded_at', [ownerId]))
      .rows.map(fileOf);
  }

  async markSubmitted(ownerId: string, paths: string[]) {
    if (!paths.length) return;
    await this.pool.query(
      `update private_files set submitted = true
       where owner_id = $1 and purpose = 'verification' and path = any($2::text[])`,
      [ownerId, paths],
    );
  }

  async unsubmittedBefore(before: number, limit: number) {
    return (await this.pool.query(
      `select * from private_files where purpose = 'verification' and submitted = false and uploaded_at <= $1
       order by uploaded_at limit $2`,
      [before, limit],
    )).rows.map(fileOf);
  }

  async submittedBefore(ownerId: string, before: number) {
    return (await this.pool.query(
      `select * from private_files where owner_id = $1 and purpose = 'verification' and submitted = true and uploaded_at <= $2`,
      [ownerId, before],
    )).rows.map(fileOf);
  }

  async otherOwnersWithHashes(hashes: string[], ownerId: string, limit: number) {
    if (!hashes.length) return [];
    const rows = await this.pool.query(
      `select distinct owner_id from private_files
       where submitted = true and owner_id <> $1 and sha256 = any($2::text[])
       order by owner_id limit $3`,
      [ownerId, hashes, limit],
    );
    return rows.rows.map((row) => row.owner_id as string);
  }

  async remove(path: string) {
    await this.pool.query('delete from private_files where path = $1', [path]);
  }

  async removeOwner(ownerId: string) {
    const files = await this.filesOf(ownerId);
    await this.pool.query('delete from private_files where owner_id = $1', [ownerId]);
    return files;
  }
}
