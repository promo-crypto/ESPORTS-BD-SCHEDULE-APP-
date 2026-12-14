import type { RpcContracts, RpcName } from '@esports-bd/shared';
import { supabase } from './supabase';

/** Typed wrapper around supabase.rpc(); throws on error so TanStack Query surfaces it. */
export async function callRpc<N extends RpcName>(name: N, args: RpcContracts[N]['args']): Promise<RpcContracts[N]['returns']> {
  const { data, error } = await supabase.rpc(name, args as never);
  if (error) throw error;
  return data as RpcContracts[N]['returns'];
}
