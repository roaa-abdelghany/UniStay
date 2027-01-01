export interface PrivateObjectStorage {
  put(path: string, bytes: Buffer, contentType: string, metadata: Record<string, string>): Promise<void>;
  signGet(path: string, expiresInSeconds: number): Promise<string>;
  exists(path: string): Promise<boolean>;
  delete(path: string): Promise<void>;
}

export const OBJECT_STORAGE = Symbol('OBJECT_STORAGE');
