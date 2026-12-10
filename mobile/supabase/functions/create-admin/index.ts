import { createClient } from 'npm:@supabase/supabase-js@2';

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return json({ error: 'Método não permitido.' }, 405);
  const url = Deno.env.get('SUPABASE_URL');
  const anonKey = Deno.env.get('SUPABASE_ANON_KEY');
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  const authorization = req.headers.get('Authorization');
  if (!url || !anonKey || !serviceKey || !authorization) return json({ error: 'Configuração ou sessão ausente.' }, 401);

  const sessionClient = createClient(url, anonKey, { global: { headers: { Authorization: authorization } } });
  const { data: { user: caller }, error: authError } = await sessionClient.auth.getUser();
  if (authError || !caller) return json({ error: 'Sessão inválida.' }, 401);

  const admin = createClient(url, serviceKey, { auth: { autoRefreshToken: false, persistSession: false } });
  const { data: profile, error: profileError } = await admin.from('ponto_cego_profiles').select('role,organization_id').eq('id', caller.id).maybeSingle();
  if (profileError || profile?.role !== 'admin') return json({ error: 'Somente administradores podem criar administradores.' }, 403);

  let body: { name?: string; email?: string; password?: string };
  try { body = await req.json(); } catch { return json({ error: 'Dados inválidos.' }, 400); }
  const name = body.name?.trim() ?? '';
  const email = body.email?.trim().toLowerCase() ?? '';
  const password = body.password ?? '';
  if (name.length < 2 || name.length > 80 || !/^\S+@\S+\.\S+$/.test(email) || password.length < 8 || !/[A-Za-z]/.test(password) || !/[0-9]/.test(password)) return json({ error: 'Informe nome, e-mail e senha válidos.' }, 400);

  const { data: created, error: createError } = await admin.auth.admin.createUser({ email, password, email_confirm: true, user_metadata: { name } });
  if (createError || !created.user) return json({ error: createError?.message ?? 'Não foi possível criar a conta.' }, 400);
  const { error: roleError } = await admin.from('ponto_cego_profiles').update({ name, role: 'admin', organization_id: profile.organization_id }).eq('id', created.user.id);
  if (roleError) {
    await admin.auth.admin.deleteUser(created.user.id);
    return json({ error: 'A conta não pôde receber o perfil administrativo.' }, 500);
  }
  return json({ id: created.user.id, email }, 201);
});

const corsHeaders = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type', 'Access-Control-Allow-Methods': 'POST, OPTIONS' };
function json(body: unknown, status = 200) { return new Response(JSON.stringify(body), { status, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }); }
