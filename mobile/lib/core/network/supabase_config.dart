const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabasePublishableKey = String.fromEnvironment(
  'SUPABASE_PUBLISHABLE_KEY',
);

const supabaseConfigured = supabaseUrl != '' && supabasePublishableKey != '';
