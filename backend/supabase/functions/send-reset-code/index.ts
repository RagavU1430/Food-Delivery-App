import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import nodemailer from 'npm:nodemailer@6.9.14';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

function normalizeIndianPhone(raw: string): string {
  const digits = raw.replace(/\D/g, '');
  if (digits.length === 10) return `+91${digits}`;
  if (digits.length === 12 && digits.startsWith('91')) return `+${digits}`;
  if (raw.startsWith('+91') && digits.length === 12) return `+${digits}`;
  throw new Error('Enter a valid 10-digit Indian mobile number');
}

async function sha256Hex(value: string): Promise<string> {
  const data = new TextEncoder().encode(value);
  const digest = await crypto.subtle.digest('SHA-256', data);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

function generateSixDigitCode(): string {
  const arr = new Uint32Array(1);
  crypto.getRandomValues(arr);
  return String(100000 + (arr[0] % 900000));
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const body = await req.json();
    const rawPhone = String(body.phone ?? '').trim();
    const email = String(body.email ?? '').trim().toLowerCase();

    if (!rawPhone || !email || !email.includes('@')) {
      return new Response(
        JSON.stringify({ error: 'Valid mobile number and email are required' }),
        { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
      );
    }

    const phone = normalizeIndianPhone(rawPhone);
    const serviceClient = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    );

    const { data: cred, error: credErr } = await serviceClient
      .from('app_credentials')
      .select('user_id, phone')
      .eq('phone', phone)
      .maybeSingle();

    if (credErr || !cred) {
      return new Response(
        JSON.stringify({ error: 'Mobile number is not registered' }),
        { status: 404, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
      );
    }

    const { data: profile } = await serviceClient
      .from('profiles')
      .select('id, name, email')
      .eq('id', cred.user_id)
      .maybeSingle();

    const savedEmail = String(profile?.email ?? '').trim().toLowerCase();
    if (savedEmail && savedEmail !== email) {
      return new Response(
        JSON.stringify({ error: 'Email does not match the registered account email' }),
        { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
      );
    }

    if (!savedEmail) {
      await serviceClient
        .from('profiles')
        .update({ email })
        .eq('id', cred.user_id);
    }

    const code = generateSixDigitCode();
    const codeHash = await sha256Hex(code);
    const expiresAt = new Date(Date.now() + 10 * 60 * 1000).toISOString();

    // Invalidate previous unused codes for this phone before inserting a fresh one.
    await serviceClient
      .from('password_reset_codes')
      .update({ used_at: new Date().toISOString() })
      .eq('phone', phone)
      .is('used_at', null);

    const { error: insertErr } = await serviceClient
      .from('password_reset_codes')
      .insert({
        phone,
        email,
        code_hash: codeHash,
        expires_at: expiresAt,
      });

    if (insertErr) {
      throw new Error(insertErr.message);
    }

    const gmailUser = Deno.env.get('GMAIL_USER') || 'ragavkrr14@gmail.com';
    const gmailAppPassword = (Deno.env.get('GMAIL_APP_PASSWORD') ?? '').replace(/\s+/g, '');

    if (!gmailAppPassword) {
      return new Response(
        JSON.stringify({
          error: 'GMAIL_APP_PASSWORD secret is not configured in Supabase Edge Function secrets',
        }),
        { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
      );
    }

    const transporter = nodemailer.createTransport({
      host: 'smtp.gmail.com',
      port: 465,
      secure: true,
      auth: {
        user: gmailUser,
        pass: gmailAppPassword,
      },
    });

    const studentName = profile?.name && profile.name !== 'New Student'
      ? profile.name
      : 'Student';

    await transporter.sendMail({
      from: `"PG Food" <${gmailUser}>`,
      to: email,
      subject: 'Your PG Food Password Reset Code',
      text: `Hi ${studentName},\n\nYour PG Food password reset code is: ${code}\n\nThis code expires in 10 minutes. Only enter it in the PG Food app to reset your password.\n`,
      html: `
        <div style="font-family: 'Segoe UI', Arial, sans-serif; max-width: 480px; margin: 0 auto; background: #FFFDF9; border: 1px solid #E9E3D5; border-radius: 16px; padding: 28px; color: #1E1B16;">
          <div style="display: inline-block; background: #F2B933; color: #1E1B16; font-weight: 700; padding: 8px 14px; border-radius: 10px; font-size: 14px;">PG Food</div>
          <h2 style="margin: 18px 0 8px; font-size: 20px;">Password Reset Verification</h2>
          <p style="margin: 0 0 18px; color: #6B665D; font-size: 14px; line-height: 1.5;">
            Hi ${studentName}, use the 6-digit verification code below to reset your PG Food password. This code expires in <strong>10 minutes</strong>.
          </p>
          <div style="background: #FAF4E6; border: 1px solid #E9E3D5; border-radius: 12px; padding: 18px; text-align: center; letter-spacing: 8px; font-size: 28px; font-weight: 700; color: #B46F09;">
            ${code}
          </div>
          <p style="margin: 18px 0 0; color: #6B665D; font-size: 12px;">
            If you did not request a password reset, you can safely ignore this email.
          </p>
        </div>
      `,
    });

    return new Response(
      JSON.stringify({ sent: true, from: gmailUser, expires_in_seconds: 600 }),
      { status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
    );
  } catch (err) {
    return new Response(
      JSON.stringify({ error: String(err) }),
      { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
    );
  }
});
