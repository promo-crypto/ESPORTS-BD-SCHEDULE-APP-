/** Typed contracts for the SQL functions exposed through supabase.rpc(). */
export interface RpcContracts {
  accept_team_invitation: { args: { p_invitation: string }; returns: void };
  decline_team_invitation: { args: { p_invitation: string }; returns: void };
  register_team_for_tournament: { args: { p_tournament: string; p_team: string; p_main: string[]; p_substitute?: string | null }; returns: string };
  update_lineup: { args: { p_reg: string; p_main: string[]; p_substitute?: string | null }; returns: void };
  cancel_registration: { args: { p_reg: string }; returns: void };
  reject_registration: { args: { p_reg: string; p_reason?: string | null }; returns: void };
  get_or_create_private_conversation: { args: { p_other: string }; returns: string };
  mark_chat_read: { args: { p_kind: 'private' | 'team' | 'tournament'; p_conv: string }; returns: void };
  unread_count: { args: { p_kind: 'private' | 'team' | 'tournament'; p_conv: string }; returns: number };
  report_message: { args: { p_kind: 'private' | 'team' | 'tournament'; p_message: string; p_reason: string }; returns: string };
  claim_daily_reward: { args: Record<string, never>; returns: { day: number; streak: number; coins: number; points: number; gift: string | null } };
  admin_adjust_wallet: { args: { p_user: string; p_coins: number; p_points: number; p_note: string }; returns: void };
}
export type RpcName = keyof RpcContracts;
