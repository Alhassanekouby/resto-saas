import { FieldValue, Transaction, WriteBatch } from 'firebase-admin/firestore';
import { db } from './firebase';
import { UserClaims } from '../domain/roles';

export interface AuditEntry {
  companyId: string;
  action: string;
  /** claims absents = action du système (ex. notification du prestataire). */
  actor: { uid: string; claims?: UserClaims };
  targetType: string;
  targetId: string;
  details?: Record<string, unknown>;
}

/** Ajoute une ligne au journal d'audit dans la même écriture atomique. */
export function writeAudit(writer: WriteBatch | Transaction, entry: AuditEntry): void {
  const ref = db.collection('companies').doc(entry.companyId).collection('audit_logs').doc();
  const data = {
    id: ref.id,
    companyId: entry.companyId,
    action: entry.action,
    actorUid: entry.actor.uid,
    actorRole: entry.actor.claims?.role ?? 'system',
    targetType: entry.targetType,
    targetId: entry.targetId,
    details: entry.details ?? {},
    createdAt: FieldValue.serverTimestamp(),
  };
  // WriteBatch et Transaction exposent la même méthode set().
  (writer as WriteBatch).set(ref, data);
}
