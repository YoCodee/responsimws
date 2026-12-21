// Run only on a trusted machine with a server-side Supabase key.
const { SUPABASE_URL, SUPABASE_SECRET_KEY, DEMO_USER_EMAIL, DEMO_USER_PASSWORD,
  DEMO_ADMIN_EMAIL, DEMO_ADMIN_PASSWORD } = process.env;
const accounts = [
  { role: 'user', email: DEMO_USER_EMAIL, password: DEMO_USER_PASSWORD, name: 'Pemain Demo' },
  { role: 'admin', email: DEMO_ADMIN_EMAIL, password: DEMO_ADMIN_PASSWORD, name: 'Admin Demo' },
];

async function request(path, method, body) {
  const response = await fetch(new URL(path, SUPABASE_URL), {
    method,
    headers: {
      apikey: SUPABASE_SECRET_KEY,
      ...(SUPABASE_SECRET_KEY.startsWith('sb_secret_')
        ? {} : { Authorization: `Bearer ${SUPABASE_SECRET_KEY}` }),
      'Content-Type': 'application/json',
      Prefer: 'return=representation',
    },
    body: JSON.stringify(body),
  });
  const data = await response.json();
  return { response, data };
}

async function main() {
  if (!SUPABASE_URL || !SUPABASE_SECRET_KEY || accounts.some(a => !a.email || !a.password)) {
    throw new Error('Set SUPABASE_URL, SUPABASE_SECRET_KEY, and both DEMO_* email/password pairs.');
  }
  const url = new URL(SUPABASE_URL);
  if (url.protocol !== 'https:' && !['localhost', '127.0.0.1'].includes(url.hostname)) {
    throw new Error('Use HTTPS for hosted Supabase.');
  }
  if (DEMO_USER_EMAIL.trim().toLowerCase() === DEMO_ADMIN_EMAIL.trim().toLowerCase()) {
    throw new Error('Use distinct emails for the two roles.');
  }
  for (const account of accounts) {
    const { response, data } = await request('/auth/v1/admin/users', 'POST', {
      email: account.email,
      password: account.password,
      email_confirm: true,
      user_metadata: { full_name: account.name },
    });
    if (!response.ok || !data.id) {
      throw new Error(`Auth creation for ${account.role} failed (HTTP ${response.status}).`);
    }
    if (account.role === 'admin') {
      const { response: update, data: rows } = await request(
        `/rest/v1/profiles?id=eq.${encodeURIComponent(data.id)}&select=id,role`,
        'PATCH', { role: 'admin' },
      );
      if (!update.ok || rows.length !== 1 || rows[0].role !== 'admin') {
        throw new Error(`Admin Auth account ${data.id} exists, but promotion failed (HTTP ${update.status}).`);
      }
    }
    console.log(`Created demo ${account.role} (${data.id}).`);
  }
}

main().catch(error => {
  console.error(error.message);
  process.exitCode = 1;
});
