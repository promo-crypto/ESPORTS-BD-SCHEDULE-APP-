/** Maps Postgres/RPC exception messages (raised by our SQL functions) to friendly text. */
const KNOWN: [RegExp, string][] = [
  [/Already claimed today/i, 'You already claimed today’s reward.'],
  [/Tournament is full/i, 'This tournament has no free slots left.'],
  [/Registration deadline has passed/i, 'Registration for this tournament is closed.'],
  [/Team is already registered/i, 'Your team is already registered.'],
  [/Select 1 to 5 main players/i, 'Select between 1 and 5 main players.'],
  [/Every selected player must belong to the team/i, 'Every selected player must be on your team.'],
  [/Team roster is full/i, 'Your team already has five main players.'],
  [/Invitation expired/i, 'This invitation has expired.'],
  [/Account suspended/i, 'Your account is suspended.'],
  [/duplicate key value.*username/i, 'That username is taken.'],
  [/duplicate key value.*free_fire_uid/i, 'That Free Fire UID is already registered.'],
];
export function friendlyError(err: unknown): string {
  const msg = err instanceof Error ? err.message : typeof err === 'object' && err && 'message' in err ? String((err as { message: unknown }).message) : String(err);
  return KNOWN.find(([re]) => re.test(msg))?.[1] ?? 'Something went wrong. Please try again.';
}
