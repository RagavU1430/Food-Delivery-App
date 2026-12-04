import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import nodemailer from 'npm:nodemailer@6.9.14';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

function escapeHtml(value: string): string {
  return value
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const body = await req.json();
    const ticketId = String(body.ticket_id ?? '').trim();

    if (!ticketId) {
      return new Response(
        JSON.stringify({ error: 'ticket_id is required' }),
        { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
      );
    }

    const serviceClient = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    );

    const { data: ticket, error: ticketErr } = await serviceClient
      .from('support_tickets')
      .select('id, ticket_code, user_id, category, message, status, created_at')
      .eq('id', ticketId)
      .maybeSingle();

    if (ticketErr || !ticket) {
      return new Response(
        JSON.stringify({ error: 'Support ticket not found' }),
        { status: 404, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
      );
    }

    const { data: profile } = await serviceClient
      .from('profiles')
      .select('id, name, email')
      .eq('id', ticket.user_id)
      .maybeSingle();

    const userEmail = String(profile?.email ?? '').trim().toLowerCase();
    if (!userEmail || !userEmail.includes('@')) {
      return new Response(
        JSON.stringify({ sent: false, reason: 'no_email' }),
        { status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
      );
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

    const customerName = profile?.name && profile.name !== 'New Student'
      ? String(profile.name)
      : 'Customer';
    const ticketCode = String(ticket.ticket_code);
    const category = String(ticket.category);
    const message = String(ticket.message);

    await transporter.sendMail({
      from: `"PG Food Support" <${gmailUser}>`,
      to: userEmail,
      subject: `PG Food Support Ticket ${ticketCode} (${category})`,
      text:
        `Hi ${customerName},\n\n` +
        `We have received your support request and notified Admin & Staff immediately.\n\n` +
        `Ticket ID: ${ticketCode}\n` +
        `Category: ${category}\n` +
        `Status: Open\n\n` +
        `Your Message:\n${message}\n\n` +
        `You will see our reply in the PG Food app under Profile > My Support Tickets.\n`,
      html: `
        <div style="font-family: 'Segoe UI', Arial, sans-serif; max-width: 560px; margin: 0 auto; background: #FFFDF9; border: 1px solid #E9E3D5; border-radius: 16px; padding: 28px; color: #1E1B16;">
          <div style="display: inline-block; background: #F2B933; color: #1E1B16; font-weight: 700; padding: 8px 14px; border-radius: 10px; font-size: 14px;">PG Food Support</div>
          <h2 style="margin: 18px 0 8px; font-size: 20px;">Support Request Received (${escapeHtml(ticketCode)})</h2>
          <p style="margin: 0 0 16px; color: #6B665D; font-size: 14px; line-height: 1.5;">
            Hi ${escapeHtml(customerName)}, your support request has been logged and Admin &amp; Staff have been notified immediately.
          </p>
          <div style="background: #FAF4E6; border: 1px solid #E9E3D5; border-radius: 12px; padding: 14px 16px; margin-bottom: 16px; font-size: 13px;">
            <div><strong>Ticket ID:</strong> ${escapeHtml(ticketCode)}</div>
            <div style="margin-top: 4px;"><strong>Category:</strong> ${escapeHtml(category)}</div>
            <div style="margin-top: 4px;"><strong>Status:</strong> Open</div>
          </div>
          <div style="background: #FFFFFF; border: 1px solid #E9E3D5; border-radius: 12px; padding: 14px 16px; font-size: 14px; line-height: 1.55; white-space: pre-wrap;">${escapeHtml(message)}</div>
          <p style="margin: 18px 0 0; color: #6B665D; font-size: 12px;">
            You can track updates and staff replies anytime in the PG Food app under Profile &rarr; My Support Tickets.
          </p>
        </div>
      `,
    });

    return new Response(
      JSON.stringify({ sent: true, to: userEmail, ticket_code: ticketCode }),
      { status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
    );
  } catch (err) {
    return new Response(
      JSON.stringify({ error: String(err) }),
      { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
    );
  }
});
