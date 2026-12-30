/**
 * Tchat entre le restaurant et le client qui a passé une commande.
 */
export type ChatSide = 'customer' | 'staff';

/** Durée pendant laquelle on peut écrire après la commande. */
export const CHAT_OPEN_DAYS = 7;

export function chatOpen(createdAtMs: number | null, nowMs: number, status: string): boolean {
  if (createdAtMs === null) return true;
  const limit = CHAT_OPEN_DAYS * 86_400_000;
  // Une commande annulée garde 1 jour de tchat (explications, remboursement).
  const max = status === 'cancelled' ? Math.min(limit, 86_400_000) : limit;
  return nowMs - createdAtMs <= max;
}
