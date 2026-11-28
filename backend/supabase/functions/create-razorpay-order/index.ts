import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get('Authorization');
    if (!authHeader) {
      return new Response(JSON.stringify({ error: 'Missing Authorization header' }), {
        status: 401,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const supabaseUrl = Deno.env.get('SUPABASE_URL')!;
    const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
    const anonKey = Deno.env.get('SUPABASE_ANON_KEY')!;
    const razorpayKeyId = Deno.env.get('RAZORPAY_KEY_ID') ?? '';
    const razorpayKeySecret = Deno.env.get('RAZORPAY_KEY_SECRET') ?? '';

    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
    });
    const { data: { user }, error: userErr } = await userClient.auth.getUser();
    if (userErr || !user) {
      return new Response(JSON.stringify({ error: 'Unauthorized' }), {
        status: 401,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const { amount, payment_method = 'upi' } = await req.json();
    const parsedAmount = Number(amount);

    const adminClient = createClient(supabaseUrl, serviceKey);
    const { data: limitRow } = await adminClient
      .from('settings')
      .select('value')
      .eq('key', 'topup_limits')
      .maybeSingle();

    const minAmount = Number(limitRow?.value?.min ?? 50);
    const maxAmount = Number(limitRow?.value?.max ?? 10000);

    if (!Number.isInteger(parsedAmount) || parsedAmount < minAmount || parsedAmount > maxAmount) {
      return new Response(
        JSON.stringify({ error: `Recharge amount must be between ₹${minAmount} and ₹${maxAmount}` }),
        { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
      );
    }

    let razorpayOrderId = `order_${crypto.randomUUID().replace(/-/g, '').slice(0, 14)}`;

    if (razorpayKeyId && razorpayKeySecret) {
      const auth = btoa(`${razorpayKeyId}:${razorpayKeySecret}`);
      const rzpRes = await fetch('https://api.razorpay.com/v1/orders', {
        method: 'POST',
        headers: {
          Authorization: `Basic ${auth}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          amount: parsedAmount * 100,
          currency: 'INR',
          receipt: `pgfood_${user.id.slice(0, 8)}_${Date.now()}`,
        }),
      });
      if (!rzpRes.ok) {
        const text = await rzpRes.text();
        return new Response(JSON.stringify({ error: `Razorpay order creation failed: ${text}` }), {
          status: 502,
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        });
      }
      const rzpOrder = await rzpRes.json();
      razorpayOrderId = rzpOrder.id;
    }

    const { data: payment, error: insertErr } = await adminClient
      .from('payments')
      .insert({
        user_id: user.id,
        razorpay_order_id: razorpayOrderId,
        amount: parsedAmount,
        payment_method,
        status: 'created',
      })
      .select()
      .single();

    if (insertErr) throw insertErr;

    return new Response(JSON.stringify({ payment, razorpay_key_id: razorpayKeyId }), {
      status: 200,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  } catch (err) {
    return new Response(JSON.stringify({ error: String(err) }), {
      status: 500,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }
});
