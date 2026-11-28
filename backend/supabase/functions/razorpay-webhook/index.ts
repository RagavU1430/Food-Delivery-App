import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

async function verifySignature(payload: string, signature: string, secret: string): Promise<boolean> {
  const key = await crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const sigBuf = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(payload));
  const expected = Array.from(new Uint8Array(sigBuf))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
  return expected === signature;
}

Deno.serve(async (req) => {
  try {
    const rawBody = await req.text();
    const signature = req.headers.get('x-razorpay-signature') ?? '';
    const webhookSecret = Deno.env.get('RAZORPAY_WEBHOOK_SECRET') ?? '';

    if (!webhookSecret) {
      return new Response(JSON.stringify({ error: 'Webhook secret not configured' }), { status: 500 });
    }

    const valid = await verifySignature(rawBody, signature, webhookSecret);
    if (!valid) {
      return new Response(JSON.stringify({ error: 'Invalid webhook signature' }), { status: 401 });
    }

    const event = JSON.parse(rawBody);
    const entity = event?.payload?.payment?.entity;
    const razorpayOrderId = entity?.order_id as string | undefined;
    const razorpayPaymentId = entity?.id as string | undefined;

    if (!razorpayOrderId) {
      return new Response(JSON.stringify({ ignored: true }), { status: 200 });
    }

    const adminClient = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    );

    const { data: payment } = await adminClient
      .from('payments')
      .select('*')
      .eq('razorpay_order_id', razorpayOrderId)
      .maybeSingle();

    if (!payment) {
      return new Response(JSON.stringify({ error: 'Payment order not found' }), { status: 404 });
    }

    if (event.event === 'payment.captured' || event.event === 'order.paid') {
      const { data, error } = await adminClient.rpc('credit_wallet_from_payment', {
        p_payment_id: payment.id,
        p_razorpay_payment_id: razorpayPaymentId ?? `pay_${Date.now()}`,
      });
      if (error) throw error;
      return new Response(JSON.stringify({ ok: true, result: data }), { status: 200 });
    }

    if (event.event === 'payment.failed') {
      await adminClient
        .from('payments')
        .update({
          status: 'failed',
          razorpay_payment_id: razorpayPaymentId ?? null,
          failure_reason: entity?.error_description ?? 'Payment failed at gateway',
        })
        .eq('id', payment.id)
        .eq('status', 'created');

      await adminClient.from('notifications').insert({
        user_id: payment.user_id,
        type: 'payment_failed',
        title: 'Recharge Failed',
        body: `Your ₹${payment.amount} wallet recharge failed. No money was credited.`,
      });
    }

    return new Response(JSON.stringify({ ok: true }), { status: 200 });
  } catch (err) {
    return new Response(JSON.stringify({ error: String(err) }), { status: 500 });
  }
});
