export type VerificationRecord = Record<string, any> & { userId: string };

export interface VerificationStore {
  record(userId: string): Promise<VerificationRecord | null>;
  list(status: string | null, limit: number): Promise<VerificationRecord[]>;
  counts(): Promise<Record<string, number>>;
  enforced(): Promise<boolean>;
  saveSubmission(record: VerificationRecord, paths: string[], expectedStatus: string): Promise<boolean>;
  decide(record: VerificationRecord, expectedStatus: string, action: string, adminId: string, at: number): Promise<boolean>;
  setEnforced(enforced: boolean, adminId: string, at: number): Promise<void>;
  expireDue(now: number, limit: number): Promise<number>;
  retentionCandidates(before: number, limit: number): Promise<VerificationRecord[]>;
  removeDocuments(userId: string, paths: string[]): Promise<void>;
}

export const VERIFICATION_STORE = Symbol('VERIFICATION_STORE');
