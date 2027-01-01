export interface PrivateFile {
  path: string;
  ownerId: string;
  purpose: 'verification' | 'receipt';
  contentType: string;
  sizeBytes: number;
  sha256: string;
  uploadedAt: number;
  submitted: boolean;
}

export interface PrivateFileStore {
  save(file: PrivateFile): Promise<void>;
  get(path: string): Promise<PrivateFile | null>;
  filesOf(ownerId: string): Promise<PrivateFile[]>;
  markSubmitted(ownerId: string, paths: string[]): Promise<void>;
  unsubmittedBefore(before: number, limit: number): Promise<PrivateFile[]>;
  submittedBefore(ownerId: string, before: number): Promise<PrivateFile[]>;
  otherOwnersWithHashes(hashes: string[], ownerId: string, limit: number): Promise<string[]>;
  remove(path: string): Promise<void>;
  removeOwner(ownerId: string): Promise<PrivateFile[]>;
}

export const PRIVATE_FILE_STORE = Symbol('PRIVATE_FILE_STORE');
