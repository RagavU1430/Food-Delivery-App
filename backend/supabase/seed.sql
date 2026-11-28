insert into public.menu_items (name, meal_type, is_veg, serving_qty, calories, protein_g, price, is_available, sort_order)
values
  ('Podi Idli', 'breakfast', true, '3 mini idlis + chutney', 180, 6, 45, true, 1),
  ('Masala Dosa', 'breakfast', true, '1 crisp dosa + sambar', 320, 8, 60, true, 2),
  ('Egg Bhurji & 2 Pav', 'breakfast', false, '2 eggs + 2 toasted pav', 390, 18, 75, true, 3),
  ('Aloo Paratha Combo', 'breakfast', true, '2 parathas + curd & pickle', 440, 11, 70, false, 4),
  ('Homestyle Veg Thali', 'lunch', true, '2 rotis, rice, dal, sabzi, curd', 620, 19, 95, true, 5),
  ('Rajma Chawal Bowl', 'lunch', true, '400 g bowl + salad', 510, 17, 85, true, 6),
  ('Chicken Curry Rice Box', 'lunch', false, '200 g curry + steamed rice', 640, 34, 130, true, 7),
  ('Paneer Bhurji & 3 Phulkas', 'dinner', true, '150 g paneer + 3 phulkas', 540, 24, 110, true, 8),
  ('Dal Tadka & Jeera Rice', 'dinner', true, '380 g combo + onion salad', 470, 15, 80, true, 9),
  ('Grilled Chicken & Herb Rice', 'dinner', false, '180 g breast + 200 g rice', 560, 38, 145, false, 10)
on conflict do nothing;

insert into public.settings (key, value)
values
  ('cutoff_hours', '2'::jsonb),
  ('topup_limits', '{"min": 100, "max": 5000}'::jsonb),
  ('support_phone', '"+919000000000"'::jsonb)
on conflict (key) do nothing;

